unit ProRock.Calcite.Xlsx.Objects;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses ProRock.Calcite.Utility, ProRock.Calcite.Places, ProRock.Calcite.Xlsx, ProRock.Calcite.Xlsx.Sheet, ProRock.Calcite.Xlsx.Walk;

type
  // the addresses of one of a worksheet's elements
  TXlsxPlaces = class(TPlaces)
  protected
    fBook: TXlsxBook;
    fStore: TXlsxSheet;
    fName: string; // the sheet's
  public
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet); virtual;
  end;

  TXlsxPlacesClass = class of TXlsxPlaces;

  // a worksheet's element or a relationship's type as the walk knows it; Handler nil: none there, or refused with Why
  TKnownKind = record
    Name: string;
    Handler: TXlsxHandlerClass;
    Why: string;
    Places: TXlsxPlacesClass; // TPlacesHandler's: whose addresses it moves
  end;

  // the walk with its handlers: the orders they plan and apply in
  TXlsxRun = class(TXlsxWalk)
  private
    function Handler<T: TXlsxHandler>: T;
    // a run's handlers for aSheet and what it does; they live as long as it
    procedure Open(aSheet: TXlsxWalkSheet; const aMap: TReferenceMap; const aKinds: array of TXlsxHandlerClass);
    function Shift: string;
    function SheetGone: string;
    function TablesGone: string;
  public
    // rows or columns of aSheet inserted or deleted: why when refused, nothing changed then
    function Run(aSheet: TXlsxWalkSheet; const aChange: TSheetChange): string;
    // aSheet deleted; aSheets: the worksheets' names in order, its own among them. Why when refused, nothing changed then
    function DeleteSheet(aSheet: TXlsxWalkSheet; const aSheets: TArray<string>): string;
    // tables of aSheet deleted, nothing moved: a formula naming them gets #REF!; why when refused
    function DropTables(aSheet: TXlsxWalkSheet; const aTables: TArray<string>): string;
    // for the coverage test: the handlers in plan order, every element of CT_Worksheet, the relationship types
    class function ShiftOrder: TArray<TXlsxHandlerClass>;
    class function Elements: TArray<TKnownKind>;
    class function Parts: TArray<TKnownKind>;
  end;

implementation

uses System.SysUtils, System.Classes, System.Generics.Collections, System.StrUtils, System.Math, System.TypInfo,
  System.Generics.Defaults, ProRock.Xmlite, ProRock.Office.Ooxml, ProRock.Xmlite.Schema.Ooxml.Sml,
  ProRock.Calcite.Aspects, ProRock.Calcite.Formulas,
  ProRock.Xmlite.Schema.Ooxml.DmlSheet, ProRock.Xmlite.Schema.Ooxml.DmlChart, ProRock.Xmlite.Schema.Ooxml.Vml,
  ProRock.Xmlite.Schema.Ooxml.VmlExcel;

type
  {$REGION 'ProRock.Xmlite.Schema.Ooxml types aliases'}
  // DrawingML and its charts have ones of these names too
  TMarkerCT = ProRock.Xmlite.Schema.Ooxml.DmlSheet.TMarkerCT;
  TExtensionCT = ProRock.Xmlite.Schema.Ooxml.DmlChart.TExtensionCT;
  {$ENDREGION}

  // the sheet's rows or columns as drawings place objects on them, in EMUs, from 0
  TAxis = class
  private
    fDefault: Int64;
    fSizes: TList<TPair<integer, Int64>>; // the rows or columns (from 1) of another size, in order
  public
    constructor Create(aStore: TXlsxSheet; aByRows: boolean);
    destructor Destroy; override;
    function Start(aIndex: integer): Int64;
    procedure Find(aPosition: Int64; out aIndex: integer; out aOffset: Int64);
  end;

  // the sheet's tables; before the plan they keep rows of the change and fill the map
  TTablesHandler = class(TXlsxHandler)
  private type
    // a formula of a table on another sheet, changed
    TKeptFormula = record
      Part: string;
      Formula: TTableFormulaCT;
      Text: string;
    end;
  private
    fCleared: TList<TArea>; // the data rows kept, emptied after the move
    fEmptied: TList<string>; // their tables' parts: the row is Excel's insert row from then on
    fKept: TList<TKeptFormula>;
    procedure ShiftTables;
    function MoveColumns(aTable: TTableE; const aOld: TArea; aGrown: boolean): TArray<integer>;
    procedure DropTotals(aTable: TTableE; const aOld: TArea);
    function QueryOf(const aPart: string; aEdit: boolean; out aQuery: TQueryTableE): boolean;
    procedure ShiftQueryFields(aTable: TTableE; const aPart: string);
    procedure ShiftColumnFormula(aFormula: TTableFormulaCT);
    function DataRows(aTable: TTableE; const aArea: TArea): TArea;
    procedure FillRows(aTable: TTableE; const aOld, aArea: TArea);
    procedure ShiftFilter(aTable: TTableE; const aOld, aArea: TArea);
    procedure ShiftSort(aTable: TTableE; aGrown, aAtTop: boolean);
    function PlanOthers(aOwn: boolean): string;
    function PlanFormula(const aPart: string; aFormula: TTableFormulaCT): string;
  public
    constructor Create(aWalk: TXlsxWalk); override;
    destructor Destroy; override;
    // a table with every data row deleted keeps the first: the change begins one row later
    procedure KeepRows(var aChange: TSheetChange);
    // the tables and columns gone, the tables' rows for the formulas that grow with them
    procedure Complete(const aChange: TSheetChange; var aMap: TReferenceMap);
    function Plan: string; override;
    procedure Apply; override;
    procedure Written(aTo: TStringBuilder); override;
  end;

  // a sheet deleted: the pivot caches only its pivot tables used
  TPivotCachesHandler = class(TXlsxHandler)
  private
    fCaches: TList<string>;
  public
    constructor Create(aWalk: TXlsxWalk); override;
    destructor Destroy; override;
    function Plan: string; override;
    procedure Apply; override;
  end;

  // every chart's references to cells, on every sheet's and chart sheet's drawings (but a deleted sheet's)
  TChartsHandler = class(TXlsxHandler)
  private type
    // a chart's reference through the change: its c:f (Index -1) or an extension's element kept as read (Index in XmlUnknown)
    TChartMove = record
      Part: string;
      Reference: TXmlite;
      Index: integer;
      Before, After: string;
    end;
  private
    fMoves: TList<TChartMove>;
    function ChartParts(aCharts: TList<string>): string;
    function PlanChart(const aPart: string; aFound: TList<TXmlite>; aSeen: TDictionary<TBasite, boolean>): string;
  public
    constructor Create(aWalk: TXlsxWalk); override;
    destructor Destroy; override;
    function Plan: string; override;
    procedure Apply; override;
    procedure Written(aTo: TStringBuilder); override;
  end;

  // the sheet's elements the walk refuses (cElements): a sheet with one is refused whole
  TRefusedElementsHandler = class(TXlsxHandler)
  public
    function Plan: string; override;
  end;

  // the parts the workbook reaches, by their relationships' types (cParts): an unknown or refused one refuses the run
  TPartsHandler = class(TXlsxHandler)
  public
    function Plan: string; override;
  end;

  // one left with a cell is unmerged
  TMergePlaces = class(TXlsxPlaces)
  protected
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  end;

  // grown by a row or column inserted right after them
  TFormattingPlaces = class(TXlsxPlaces)
  protected
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
  end;

  // grown by a row or column inserted right after them
  TValidationPlaces = class(TXlsxPlaces)
  protected
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  end;

  // hyperlinks
  TLinkPlaces = class(TXlsxPlaces)
  protected
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  end;

  // the green corners switched off
  TIgnoredErrorPlaces = class(TXlsxPlaces)
  protected
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  end;

  // the ranges a protected sheet lets edit
  TProtectedRangePlaces = class(TXlsxPlaces)
  protected
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  end;

  // page breaks: each a whole row
  TRowBreakPlaces = class(TXlsxPlaces)
  protected
    function ByRows: boolean; virtual;
    function Breaks(aEdit: boolean): TPageBreakCT;
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  end;

  // each a whole column
  TColumnBreakPlaces = class(TRowBreakPlaces)
  protected
    function ByRows: boolean; override;
  end;

  // the frozen rows and columns of each view, never fewer than one
  TPanePlaces = class(TXlsxPlaces)
  private
    procedure Split(aPlace: TPlace; aRows, aColumns: integer);
  protected
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
  end;

  // the sheet's used area, A1 when nothing of it is left
  TDimensionPlaces = class(TXlsxPlaces)
  protected
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
  end;

  // a sort's range and its conditions' ranges; gone with its range or its last condition
  TSortPlaces = class(TXlsxPlaces)
  protected
    function HasSort: boolean; virtual;
    function Sort(aEdit: boolean): TSortStateCT; virtual;
    procedure DropSort; virtual;
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  end;

  // the sheet's autofilter with its columns and its own sort; gone with its header row, and its hidden name with it
  TFilterPlaces = class(TSortPlaces)
  private
    procedure MoveColumns(aPlace: TPlace);
    procedure DropHiddenName;
  protected
    function HasSort: boolean; override;
    function Sort(aEdit: boolean): TSortStateCT; override;
    procedure DropSort; override;
    procedure List; override;
    function Refusal(aPlace: TPlace): string; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
  end;

  // the sheet's pivot tables, each with its page fields; the part goes with it
  TPivotPlaces = class(TXlsxPlaces)
  private type
    TPivotTable = record
      Part: string;
      PageRows: integer; // above its location
    end;
  private
    fPivots: TList<TPivotTable>;
  protected
    procedure List; override;
    function Refusal(aPlace: TPlace): string; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
  public
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet); override;
    destructor Destroy; override;
  end;

  // the pivot caches' sources on the sheet; one deleted whole keeps its address, as in Excel
  TPivotSourcePlaces = class(TXlsxPlaces)
  private
    fCaches: TList<string>; // their parts
  protected
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
  public
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet); override;
    destructor Destroy; override;
  end;

  // the drawings' objects (xdr:twoCellAnchor, xdr:oneCellAnchor), each by its anchor's kind
  TDrawingPlaces = class(TXlsxPlaces)
  private type
    // an object and, when it is measured, where it started and ended on the changed axis before the change
    TAnchored = record
      Part: string;
      Anchor: TXmlite;
      From, &To: Int64;
    end;
  private
    fObjects: TList<TAnchored>;
    // the changed axis before the change and after it, nil until something is measured
    fBefore, fAfter: TAxis;
    procedure AddObject(const aPart: string; aAnchor: TXmlite; aFrom, aTo: TMarkerCT);
    procedure WithCell(aMarker: TMarkerCT; aByRows, aCellGone: boolean; aLine: integer);
    procedure AtDistance(aMarker: TMarkerCT; aByRows: boolean; aDistance: Int64);
    procedure MoveObject(aPlace: TPlace; aAnchor: TTwoCellAnchorCT; const aObject: TAnchored);
  protected
    procedure List; override;
    function Refusal(aPlace: TPlace): string; override;
    procedure Before(aPlace: TPlace); override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
  public
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet); override;
    destructor Destroy; override;
  end;

  // the notes' cells; the part goes with the last one
  TCommentPlaces = class(TXlsxPlaces)
  private
    fPart: string;
    function Comments(aEdit: boolean): TCommentCTList;
  protected
    procedure List; override;
    function Refusal(aPlace: TPlace): string; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  end;

  // the notes' boxes in the sheet's VML drawing: each stands by its cell, its place and size are measured
  TNoteBoxPlaces = class(TXlsxPlaces)
  private
    fPart: string;
    fRemoved: boolean;
    fAxis: TAxis; // the changed one after the change, nil until a box moves
    procedure MoveBox(aShape: TShapeE; aByRows: boolean; aBy: integer);
  protected
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  public
    destructor Destroy; override;
  end;

  // the elements and parts whose addresses go through ProRock.Calcite.Places: the lines of cElements and cParts with its class
  TPlacesHandler = class(TXlsxHandler)
  private
    fRun: TPlacesRun;
  public
    destructor Destroy; override;
    function Plan: string; override;
    procedure Apply; override;
  end;

  // the pivot tables and their sources: they refuse before the tables, as in Excel
  TPivotPlacesHandler = class(TPlacesHandler)
  end;

const
  cNotYet = ', which Calcite does not move yet';
  // what is filtered (list, table) and its address or name
  cRowsThroughFilter = 'a filtered %s (%s): Excel inserts and deletes rows through a filter only partly, which Calcite does ' +
    'not copy - clear the filter first';
  cFilterColumnGone = 'a filtered column of a %s (%s) deleted while other filters stay: Excel shows the rows only that ' +
    'filter hid, which Calcite does not work out - clear the filter first';

  {$REGION 'what the walk knows: the elements, the relationship types'}
  // CT_Worksheet's elements in the schema's order; the coverage test holds the list to the schema
  cElements: array[0 .. 38] of TKnownKind = (
    (Name: 'SheetPr'; Handler: nil; Why: ''),
    (Name: 'Dimension'; Handler: TPlacesHandler; Why: ''; Places: TDimensionPlaces),
    (Name: 'SheetViews'; Handler: TPlacesHandler; Why: ''; Places: TPanePlaces),
    (Name: 'SheetFormatPr'; Handler: nil; Why: ''),
    (Name: 'Cols'; Handler: TCellsHandler; Why: ''),
    (Name: 'SheetData'; Handler: TCellsHandler; Why: ''),
    (Name: 'SheetCalcPr'; Handler: nil; Why: ''),
    (Name: 'SheetProtection'; Handler: nil; Why: ''),
    (Name: 'ProtectedRanges'; Handler: TPlacesHandler; Why: ''; Places: TProtectedRangePlaces),
    (Name: 'Scenarios'; Handler: nil; Why: 'scenarios'),
    (Name: 'AutoFilter'; Handler: TPlacesHandler; Why: ''; Places: TFilterPlaces),
    (Name: 'SortState'; Handler: TPlacesHandler; Why: ''; Places: TSortPlaces),
    (Name: 'DataConsolidate'; Handler: nil; Why: 'a data consolidation'),
    (Name: 'CustomSheetViews'; Handler: nil; Why: 'custom views'),
    (Name: 'MergeCells'; Handler: TPlacesHandler; Why: ''; Places: TMergePlaces),
    (Name: 'PhoneticPr'; Handler: nil; Why: ''),
    (Name: 'ConditionalFormatting'; Handler: TPlacesHandler; Why: ''; Places: TFormattingPlaces),
    (Name: 'DataValidations'; Handler: TPlacesHandler; Why: ''; Places: TValidationPlaces),
    (Name: 'Hyperlinks'; Handler: TPlacesHandler; Why: ''; Places: TLinkPlaces),
    (Name: 'PrintOptions'; Handler: nil; Why: ''),
    (Name: 'PageMargins'; Handler: nil; Why: ''),
    (Name: 'PageSetup'; Handler: nil; Why: ''),
    (Name: 'HeaderFooter'; Handler: nil; Why: ''),
    (Name: 'RowBreaks'; Handler: TPlacesHandler; Why: ''; Places: TRowBreakPlaces),
    (Name: 'ColBreaks'; Handler: TPlacesHandler; Why: ''; Places: TColumnBreakPlaces),
    (Name: 'CustomProperties'; Handler: nil; Why: ''),
    (Name: 'CellWatches'; Handler: nil; Why: 'watched cells'),
    (Name: 'IgnoredErrors'; Handler: TPlacesHandler; Why: ''; Places: TIgnoredErrorPlaces),
    (Name: 'SmartTags'; Handler: nil; Why: 'smart tags'),
    (Name: 'Drawing'; Handler: TPlacesHandler; Why: ''; Places: TDrawingPlaces),
    (Name: 'LegacyDrawing'; Handler: TPlacesHandler; Why: ''; Places: TNoteBoxPlaces),
    (Name: 'LegacyDrawingHF'; Handler: nil; Why: ''),
    (Name: 'DrawingHF'; Handler: nil; Why: ''),
    (Name: 'Picture'; Handler: nil; Why: ''),
    (Name: 'OleObjects'; Handler: nil; Why: 'embedded objects'),
    (Name: 'Controls'; Handler: nil; Why: 'controls'),
    (Name: 'WebPublishItems'; Handler: nil; Why: 'items published to the web'),
    (Name: 'TableParts'; Handler: TTablesHandler; Why: ''),
    (Name: 'ExtLst'; Handler: TExtensionsHandler; Why: ''));

  // the relationship types from the workbook down; a type not here refuses
  cParts: array[0 .. 63] of TKnownKind = (
    (Name: 'worksheet'; Handler: TCellsHandler; Why: ''),
    (Name: 'chartsheet'; Handler: TChartsHandler; Why: ''),
    (Name: 'sharedStrings'; Handler: nil; Why: ''),
    (Name: 'styles'; Handler: nil; Why: ''),
    (Name: 'theme'; Handler: nil; Why: ''),
    (Name: 'themeOverride'; Handler: nil; Why: ''),
    (Name: 'calcChain'; Handler: nil; Why: ''), // the book drops it with any formula changed
    (Name: 'sheetMetadata'; Handler: nil; Why: ''),
    (Name: 'connections'; Handler: nil; Why: ''),
    (Name: 'queryTable'; Handler: TTablesHandler; Why: ''),
    (Name: 'customXml'; Handler: nil; Why: ''),
    (Name: 'customXmlProps'; Handler: nil; Why: ''),
    (Name: 'xmlMaps'; Handler: nil; Why: ''),
    (Name: 'tableSingleCells'; Handler: nil; Why: 'cells mapped to XML'),
    (Name: 'externalLink'; Handler: nil; Why: ''),
    (Name: 'externalLinkPath'; Handler: nil; Why: ''),
    (Name: 'xlPathMissing'; Handler: nil; Why: ''),
    (Name: 'volatileDependencies'; Handler: nil; Why: 'real-time data (volatile dependencies)'),
    (Name: 'revisionHeaders'; Handler: nil; Why: 'a shared workbook''s revisions'),
    (Name: 'usernames'; Handler: nil; Why: ''),
    (Name: 'person'; Handler: nil; Why: ''),
    (Name: 'vbaProject'; Handler: nil; Why: ''),
    (Name: 'attachedToolbars'; Handler: nil; Why: ''),
    (Name: 'customProperty'; Handler: nil; Why: ''),
    (Name: 'printerSettings'; Handler: nil; Why: ''),
    (Name: 'hyperlink'; Handler: nil; Why: ''),
    (Name: 'image'; Handler: nil; Why: ''),
    (Name: 'media'; Handler: nil; Why: ''),
    (Name: 'audio'; Handler: nil; Why: ''),
    (Name: 'video'; Handler: nil; Why: ''),
    (Name: 'oleObject'; Handler: nil; Why: ''),
    (Name: 'package'; Handler: nil; Why: ''),
    (Name: 'control'; Handler: nil; Why: ''),
    (Name: 'ctrlProp'; Handler: nil; Why: ''),
    (Name: 'activeXControlBinary'; Handler: nil; Why: ''),
    (Name: 'table'; Handler: TTablesHandler; Why: ''),
    (Name: 'pivotTable'; Handler: TPivotPlacesHandler; Why: ''; Places: TPivotPlaces),
    (Name: 'pivotCacheDefinition'; Handler: TPivotPlacesHandler; Why: ''; Places: TPivotSourcePlaces),
    (Name: 'pivotCacheRecords'; Handler: nil; Why: ''),
    (Name: 'slicer'; Handler: nil; Why: ''),
    (Name: 'slicerCache'; Handler: nil; Why: ''),
    (Name: 'timeline'; Handler: nil; Why: ''),
    (Name: 'timelineCache'; Handler: nil; Why: ''),
    (Name: 'comments'; Handler: TPlacesHandler; Why: ''; Places: TCommentPlaces),
    (Name: 'vmlDrawing'; Handler: TPlacesHandler; Why: ''; Places: TNoteBoxPlaces),
    (Name: 'threadedComment'; Handler: TPlacesHandler; Why: ''; Places: TCommentPlaces),
    (Name: 'namedSheetView'; Handler: nil; Why: 'named sheet views'),
    (Name: 'drawing'; Handler: TPlacesHandler; Why: ''; Places: TDrawingPlaces),
    (Name: 'chart'; Handler: TChartsHandler; Why: ''),
    (Name: 'chartEx'; Handler: TChartsHandler; Why: ''),
    (Name: 'chartUserShapes'; Handler: nil; Why: ''),
    (Name: 'chartStyle'; Handler: nil; Why: ''),
    (Name: 'chartColorStyle'; Handler: nil; Why: ''),
    (Name: 'diagramData'; Handler: nil; Why: ''),
    (Name: 'diagramLayout'; Handler: nil; Why: ''),
    (Name: 'diagramQuickStyle'; Handler: nil; Why: ''),
    (Name: 'diagramColors'; Handler: nil; Why: ''),
    (Name: 'diagramDrawing'; Handler: nil; Why: ''),
    (Name: 'webextension'; Handler: nil; Why: ''),
    (Name: 'rdRichValue'; Handler: nil; Why: ''),
    (Name: 'rdRichValueStructure'; Handler: nil; Why: ''),
    (Name: 'rdRichValueTypes'; Handler: nil; Why: ''),
    (Name: 'richStyles'; Handler: nil; Why: ''),
    (Name: 'rdRichValueWebImage'; Handler: nil; Why: ''));

  {$ENDREGION}

  // the plan orders: the first why is the refusal
  cShift: array[0 .. 9] of TXlsxHandlerClass = (TCellsHandler, TPivotPlacesHandler, TTablesHandler,
    TRefusedElementsHandler, TExtensionsHandler, TPartsHandler, TPlacesHandler, TChartsHandler, TFormulasHandler, TNamesHandler);
  // the local names last: they read what the others write
  cDeleteSheet: array[0 .. 8] of TXlsxHandlerClass = (TSheetHandler, TPartsHandler, TFormulasHandler, TChartsHandler,
    TNamesHandler, TExtensionsHandler, TTablesHandler, TPivotCachesHandler, TLocalNamesHandler);
  cDropTables: array[0 .. 2] of TXlsxHandlerClass = (TFormulasHandler, TNamesHandler, TTablesHandler);

// a table's autofilter's columns through columns inserted or deleted (its first one was aOldLeft, is aLeft); True: the last filter went
function ShiftFilterColumns(aFilter: TAutoFilterCT; aOldLeft, aLeft: integer; const aMap: TReferenceMap): boolean;
begin
  var filtered: boolean := aFilter.FilterColumn.Count > 0;
  for var i := aFilter.FilterColumn.Count - 1 downto 0 do
  begin
    var column: integer := aMap.MovedIndex(aOldLeft + integer(aFilter.FilterColumn[i].ColId));
    if column = 0 then
      aFilter.FilterColumn.Delete(i)
    else
    begin
      aFilter.FilterColumn[i].ColId := column - aLeft;
      aFilter.FilterColumn[i].SetPresent(@aFilter.FilterColumn[i].ColId);
    end;
  end;
  Result := filtered and (aFilter.FilterColumn.Count = 0);
end;

// why a table's autofilter over aArea does not move through aMap, '' when it does
function FilterRefusal(aFilter: TAutoFilterCT; const aArea: TArea; const aName: string; const aMap: TReferenceMap): string;
begin
  Result := '';
  if aFilter.FilterColumn.Count = 0 then
    Exit;
  if aMap.ByRows and ((aMap.Delta > 0) and (aMap.First > aArea.Top) and (aMap.First <= aArea.Bottom) or
    (aMap.Delta < 0) and (aMap.First <= aArea.Bottom) and (aMap.Last >= aArea.Top)) then
    Exit(Format(cRowsThroughFilter, ['table', aName]));
  if aMap.ByRows or (aMap.Delta >= 0) then
    Exit;
  var deleted: integer := 0;
  for var column: TFilterColumnCT in aFilter.FilterColumn do
    if (aArea.Left + integer(column.ColId) >= aMap.First) and (aArea.Left + integer(column.ColId) <= aMap.Last) then
      Inc(deleted);
  if (deleted > 0) and (deleted < aFilter.FilterColumn.Count) then
    Result := Format(cFilterColumnGone, ['table', aName]);
end;

// a DrawingML coordinate (ST_Coordinate) in EMUs: a number of them, or a measure with its unit (2.5cm, 1in, 12pt)
function CoordinateEmus(const aText: string; out aEmus: Int64): boolean;
const
  cUnits: array[0 .. 5] of string = ('mm', 'cm', 'in', 'pt', 'pc', 'pi');
  cEmus: array[0 .. 5] of integer = (36000, 360000, 914400, 12700, 152400, 152400);
begin
  if TryStrToInt64(aText, aEmus) then
    Exit(True);
  for var i := 0 to High(cUnits) do
    if aText.EndsWith(cUnits[i]) then
    begin
      var number: Double;
      Result := TUtility.TryFloatFromText(aText.Substring(0, aText.Length - 2), number);
      if Result then
        aEmus := Round(number * cEmus[i]);
      Exit;
    end;
  Result := False;
end;

// a marker's row (aByRows) or column, from 0, and its offset in EMUs; False when the offset does not read
function MarkerPlace(aMarker: TMarkerCT; aByRows: boolean; out aIndex: integer; out aOffset: Int64): boolean;
begin
  if aByRows then
  begin
    aIndex := aMarker.Row;
    Result := CoordinateEmus(aMarker.RowOff, aOffset);
  end
  else
  begin
    aIndex := aMarker.Col;
    Result := CoordinateEmus(aMarker.ColOff, aOffset);
  end;
end;

procedure PlaceMarker(aMarker: TMarkerCT; aByRows: boolean; aIndex: integer; aOffset: Int64);
begin
  if aByRows then
  begin
    aMarker.Row := aIndex;
    aMarker.RowOff := IntToStr(aOffset);
  end
  else
  begin
    aMarker.Col := aIndex;
    aMarker.ColOff := IntToStr(aOffset);
  end;
end;

{ TAxis }

constructor TAxis.Create(aStore: TXlsxSheet; aByRows: boolean);
const
  cPoint = 12700;
  cPixel = 9525;

  function Emus(const aAxis: TAxisFormat): Int64;
  begin
    if aAxis.Hidden then
      Result := 0
    else if aByRows then
      Result := Round(aAxis.Size * cPoint)
    else // pixels as Excel shows the widths in Calibri's or Aptos Narrow's digits (cDigitPixels), as ColumnWidth reads them
      Result := TUtility.WidthPixels(aAxis.Size) * cPixel;
  end;

begin
  fSizes := TList<TPair<integer, Int64>>.Create;
  fDefault := Emus(aStore.AxisDefault(aByRows));
  for var entry: TPair<integer, TAxisFormat> in aStore.AxisEntries(aByRows) do
    fSizes.Add(TPair<integer, Int64>.Create(entry.Key, Emus(entry.Value)));
end;

destructor TAxis.Destroy;
begin
  fSizes.Free;
  inherited;
end;

function TAxis.Start(aIndex: integer): Int64;
begin
  Result := fDefault * aIndex;
  for var size: TPair<integer, Int64> in fSizes do
    if size.Key <= aIndex then
      Inc(Result, size.Value - fDefault)
    else
      Break;
end;

procedure TAxis.Find(aPosition: Int64; out aIndex: integer; out aOffset: Int64);
begin
  var start: Int64 := 0;
  var next: integer := 1; // the first row or column not passed yet, from 1
  for var size: TPair<integer, Int64> in fSizes do
  begin
    var block: Int64 := fDefault * (size.Key - next);
    if aPosition < start + block then
      Break;
    Inc(start, block);
    if aPosition < start + size.Value then
    begin
      aIndex := size.Key - 1;
      aOffset := aPosition - start;
      Exit;
    end;
    Inc(start, size.Value);
    next := size.Key + 1;
  end;
  if fDefault = 0 then
  begin
    aIndex := next - 1;
    aOffset := 0;
    Exit;
  end;
  aIndex := next - 1 + integer((aPosition - start) div fDefault);
  aOffset := (aPosition - start) mod fDefault;
end;

// why Excel or Calcite does not move the sheet's tables so, '' when nothing stands in the way
function TTablesHandler.Plan: string;
begin
  if fMap.Change = TReferenceChange.rcSheetDelete then
    Exit(PlanOthers(False));
  if fMap.Count = 0 then // tables deleted alone
    Exit(PlanOthers(True));
  var last: integer := fMap.Last;
  for var item: TXlsxTable in fStore.Tables do
  begin
    if not item.Reads then
      Exit(Format('a table that does not read (%s)', [item.Part]));
    var table: TTableE := item.Table;
    var area: TArea := item.Area;
    if IfThen(fMap.ByRows, area.Bottom, area.Right) < fMap.First then
      Continue;
    if table.TableType = stttXml then
      Exit(Format('a table from an XML map (%s, %s), which Calcite does not move yet', [table.Name, area.CellsAddress]));
    var query: TQueryTableE;
    if (table.TableType = stttQueryTable) and not QueryOf(item.Part, False, query) then
      Exit(Format('a table''s query that does not read (%s)', [table.Name]));
    if fMap.ByRows and (fMap.Delta < 0) and (table.HeaderRowCount > 0) and (fMap.First < area.Top + integer(table.HeaderRowCount)) and
      (last >= area.Top) and ((fMap.First > area.Top) or (last < area.Bottom)) then
      Exit(Format('the header row of a table (%s, %s): Excel deletes it only with the whole table', [table.Name,
        area.CellsAddress]));
    if table.IsPresent('AutoFilter') then
    begin
      var why: string := FilterRefusal(table.AutoFilter, area, table.Name, fMap);
      if why <> '' then
        Exit(why);
    end;
  end;
  Result := PlanOthers(False);
end;

constructor TPivotCachesHandler.Create(aWalk: TXlsxWalk);
begin
  inherited;
  fCaches := TList<string>.Create;
end;

destructor TPivotCachesHandler.Destroy;
begin
  fCaches.Free;
  inherited;
end;

function TPivotCachesHandler.Plan: string;
begin
  Result := '';
  var package: TPackageOoxml := fBook.Package;
  var used: TList<string> := TList<string>.Create(TIStringComparer.Ordinal);
  try
    for var sheet: TXlsxWalkSheet in fWalk.Sheets do
      if sheet <> fSheet then
        for var pivot: TRelationshipOoxml in package.Relationships(sheet.Store.Part, cPivotTable) do
          for var cache: TRelationshipOoxml in package.Relationships(pivot.Part, cPivotCacheDefinition) do
            used.Add(cache.Part);
    for var pivot: TRelationshipOoxml in package.Relationships(fStore.Part, cPivotTable) do
      for var cache: TRelationshipOoxml in package.Relationships(pivot.Part, cPivotCacheDefinition) do
        if not used.Contains(cache.Part) and not fCaches.Contains(cache.Part) then
          fCaches.Add(cache.Part);
  finally
    used.Free;
  end;
end;

// out of the workbook's list, their parts to the walk's dropped ones
procedure TPivotCachesHandler.Apply;
begin
  var package: TPackageOoxml := fBook.Package;
  var workbook: TWorkbookE := package.EditPart<TWorkbookE>(fBook.WorkbookPart);
  if workbook.IsPresent('PivotCaches') then
  begin
    for var relationship: TRelationshipOoxml in package.Relationships(fBook.WorkbookPart, cPivotCacheDefinition) do
      if fCaches.Contains(relationship.Part) then
        for var i := workbook.PivotCaches.PivotCache.Count - 1 downto 0 do
          if workbook.PivotCaches.PivotCache[i].Id = relationship.Id then
            workbook.PivotCaches.PivotCache.Delete(i);
    if workbook.PivotCaches.PivotCache.Count = 0 then
      workbook.Clear('PivotCaches');
  end;
  fWalk.Dropped.AddRange(fCaches);
end;

constructor TTablesHandler.Create(aWalk: TXlsxWalk);
begin
  inherited;
  fCleared := TList<TArea>.Create;
  fEmptied := TList<string>.Create;
  fKept := TList<TKeptFormula>.Create;
end;

destructor TTablesHandler.Destroy;
begin
  fKept.Free;
  fEmptied.Free;
  fCleared.Free;
  inherited;
end;

// the other sheets' tables' formulas naming the sheet, in fKept; why one does not read, '' when all do
function TTablesHandler.PlanOthers(aOwn: boolean): string;
begin
  for var sheet: TXlsxWalkSheet in fWalk.Sheets do
    if aOwn or (sheet <> fSheet) then
      for var item: TXlsxTable in sheet.Store.Tables do
        if item.Table <> nil then
          for var column: TTableColumnCT in item.Table.TableColumns.TableColumn do
          begin
            Result := '';
            if column.IsPresent('CalculatedColumnFormula') then
              Result := PlanFormula(item.Part, column.CalculatedColumnFormula);
            if (Result = '') and column.IsPresent('TotalsRowFormula') then
              Result := PlanFormula(item.Part, column.TotalsRowFormula);
            if Result <> '' then
              Exit;
          end;
  Result := '';
end;

function TTablesHandler.PlanFormula(const aPart: string; aFormula: TTableFormulaCT): string;
begin
  Result := '';
  var text: string := DecodeText(aFormula.XmlValue);
  var kept: TKeptFormula := Default(TKeptFormula);
  var why: string;
  var map: TReferenceMap := fMap; // a reference without a sheet's name is the other sheet's own
  map.OnSheet := False;
  map.InName := False;
  if not ShiftFormula(text, map, kept.Text, why) then
  begin
    if TUtility.MayNameSheet(text, fName) then
      Result := Format('a formula of the table %s does not read: %s', [aPart, why]);
    Exit;
  end;
  if kept.Text = text then
    Exit;
  kept.Part := aPart;
  kept.Formula := aFormula;
  fKept.Add(kept);
end;

procedure TTablesHandler.Written(aTo: TStringBuilder);
begin
  for var kept: TKeptFormula in fKept do
    aTo.Append(kept.Text).Append(#10);
end;

procedure TTablesHandler.KeepRows(var aChange: TSheetChange);
begin
  if not aChange.ByRows or aChange.Inserted then
    Exit;
  var last: integer := aChange.Last;
  for var item: TXlsxTable in fStore.Tables do
    if item.Reads and (item.DataTop > item.Area.Top) and (item.DataTop <= item.DataBottom) and (aChange.First = item.DataTop) and
      (last >= item.DataBottom) then
    begin
      var area: TArea := item.Area;
      area.Top := item.DataTop;
      area.Bottom := item.DataTop;
      fCleared.Add(area);
      fEmptied.Add(item.Part);
    end;
  if fCleared.Count = 0 then
    Exit;
  Inc(aChange.First);
  Dec(aChange.Count);
end;

procedure TTablesHandler.Complete(const aChange: TSheetChange; var aMap: TReferenceMap);
begin
  var tables: TArray<TXlsxTable> := fStore.Tables;
  if aMap.Change = TReferenceChange.rcSheetDelete then
  begin
    for var item: TXlsxTable in tables do
      if item.Table <> nil then
        aMap.GoneTables := aMap.GoneTables + [string(item.Table.Name)];
    Exit;
  end;
  var gone: TArray<string> := nil;
  var bodies: TArray<TTableBody> := nil;
  var last: integer := aMap.Last;
  for var item: TXlsxTable in tables do
  begin
    if not item.Reads then
      Continue; // the plan refuses it
    var table: TTableE := item.Table;
    var body: TTableBody := item.Body;
    body.Grows := aChange.PartOf(item.Area) = TTablePart.tpBody;
    bodies := bodies + [body];
    if aMap.Delta > 0 then
      Continue;
    var area: TArea := item.Area;
    if not aMap.MovedArea(area, False, TSheetEnd.seMoves) then
      gone := gone + [string(table.Name)]
    else if not aMap.ByRows then
      for var index := 0 to table.TableColumns.TableColumn.Count - 1 do
        if (item.Area.Left + index >= aMap.First) and (item.Area.Left + index <= last) then
          gone := gone + [table.Name + '[' + table.TableColumns.TableColumn[index].Name + ']'];
  end;
  aMap.GoneTables := gone;
  aMap.Bodies := bodies;
end;

// the sheet's tables moved, grown, shrunk or gone; the autofilter, its columns and sort follow
procedure TTablesHandler.ShiftTables;
begin
  fStore.Objects(True);
  for var item: TXlsxTable in fStore.Tables(True) do
  begin
    if not item.Reads then
      Continue;
    var table: TTableE := item.Table;
    var old: TArea := item.Area;
    var area: TArea := old;
    if not fMap.MovedArea(area, False, TSheetEnd.seMoves) then
    begin
      fStore.RemoveTable(item);
      Continue;
    end;
    var joined: TTablePart := fChange.PartOf(old);
    var atEdge: boolean := (fMap.First = old.Left) or (fMap.First = old.Right + 1);
    if fMap.ByRows then
      atEdge := fMap.First = old.Bottom + 1;
    var grown: boolean := (joined = TTablePart.tpBody) and atEdge; // else the area took them in as it moved
    var added: TArray<integer> := MoveColumns(table, old, grown);
    if not fMap.ByRows and (table.TableType = stttQueryTable) then
      ShiftQueryFields(table, item.Part);
    if grown and fMap.ByRows then
      Inc(area.Bottom, fMap.Delta)
    else if grown and (fMap.First = old.Left) then
      area.Left := old.Left
    else if grown then
      Inc(area.Right, fMap.Delta);
    var rows: boolean := fMap.ByRows and (fMap.Delta > 0) and (area.Bottom - area.Top > old.Bottom - old.Top);
    if rows then
      table.Clear(@table.InsertRow);
    if joined = TTablePart.tpTotals then
    begin
      if fMap.Delta > 0 then
      begin
        Inc(area.Bottom);
        table.TotalsRowCount := 1;
        table.SetPresent(@table.TotalsRowCount);
      end
      else
        table.Clear(@table.TotalsRowCount);
      table.Clear(@table.TotalsRowShown);
    end
    else
      DropTotals(table, old);
    for var column: TTableColumnCT in table.TableColumns.TableColumn do
    begin
      if column.IsPresent('CalculatedColumnFormula') then
        ShiftColumnFormula(column.CalculatedColumnFormula);
      if column.IsPresent('TotalsRowFormula') then
        ShiftColumnFormula(column.TotalsRowFormula);
    end;
    table.Ref := area.CellsAddress;
    if table.HeaderRowCount > 0 then
      for var column: integer in added do
        fStore.PutText(area.Top, column, table.TableColumns.TableColumn[column - area.Left].Name, True);
    FillRows(table, old, area);
    ShiftFilter(table, old, area);
    ShiftSort(table, rows, rows and (joined = TTablePart.tpBody) and fChange.LeadsBody);
    var sorted: TArea;
    if grown and not fMap.ByRows and table.IsPresent('SortState') and TArea.TryParse(table.SortState.Ref, sorted) then
    begin
      sorted.Left := area.Left;
      sorted.Right := area.Right;
      table.SortState.Ref := sorted.CellsAddress;
    end;
  end;
end;

// the table's columns deleted or inserted inside it (aGrown: at its side too); the new columns' numbers on the sheet
function TTablesHandler.MoveColumns(aTable: TTableE; const aOld: TArea; aGrown: boolean): TArray<integer>;
begin
  Result := nil;
  var columns: TTableColumnCTList := aTable.TableColumns.TableColumn;
  if not fMap.ByRows and (fMap.Delta < 0) then
  begin
    var last: integer := fMap.Last;
    for var index := columns.Count - 1 downto 0 do
      if (aOld.Left + index >= fMap.First) and (aOld.Left + index <= last) then
        columns.Delete(index);
  end
  else if not fMap.ByRows and (aGrown or (fMap.First > aOld.Left) and (fMap.First <= aOld.Right)) then
  begin // Excel's names: the first ColumnN the table does not have
    var id: cardinal := 0;
    var names: TStringList := TStringList.Create;
    try
      names.CaseSensitive := False;
      for var column: TTableColumnCT in columns do
      begin
        id := Max(id, column.Id);
        names.Add(column.Name);
      end;
      var number: integer := 1;
      for var index := 0 to fMap.Delta - 1 do
      begin
        while names.IndexOf('Column' + IntToStr(number)) >= 0 do
          Inc(number);
        var column: TTableColumnCT := TTableColumnCT.Create;
        Inc(id);
        column.Id := id;
        column.Name := 'Column' + IntToStr(number);
        names.Add(column.Name);
        columns.Insert(fMap.First - aOld.Left + index, column);
        Result := Result + [fMap.First + index];
      end;
    finally
      names.Free;
    end;
  end;
  aTable.TableColumns.Count := columns.Count;
end;

// the query part of a table from a query, nil when it has none; False when one is linked but does not read
function TTablesHandler.QueryOf(const aPart: string; aEdit: boolean; out aQuery: TQueryTableE): boolean;
begin
  aQuery := nil;
  var package: TPackageOoxml := fBook.Package;
  for var relationship: TRelationshipOoxml in package.Relationships(aPart, cQueryTable) do
  begin
    if aEdit then
      aQuery := package.EditPart<TQueryTableE>(relationship.Part)
    else
      aQuery := package.Part<TQueryTableE>(relationship.Part);
    Exit(aQuery <> nil);
  end;
  Result := True;
end;

// the query's fields after the table's columns moved
procedure TTablesHandler.ShiftQueryFields(aTable: TTableE; const aPart: string);
begin
  var query: TQueryTableE;
  if not QueryOf(aPart, True, query) or (query = nil) or not query.IsPresent('QueryTableRefresh') then
    Exit;
  var refresh: TQueryTableRefreshCT := query.QueryTableRefresh;
  var fields: TQueryTableFieldCTList := refresh.QueryTableFields.QueryTableField;
  var columns: TTableColumnCTList := aTable.TableColumns.TableColumn;
  var ids: TList<cardinal> := TList<cardinal>.Create;
  try
    for var column: TTableColumnCT in columns do
      ids.Add(column.Id);
    var index: integer := 0;
    while index < fields.Count do
      if fields[index].Present[@fields[index].TableColumnId] and not ids.Contains(fields[index].TableColumnId) then
      begin
        if fields[index].Present[@fields[index].Name] then
        begin
          var deleted: TDeletedFieldCT := TDeletedFieldCT.Create;
          deleted.Name := fields[index].Name;
          refresh.QueryTableDeletedFields.DeletedField.Add(deleted);
          refresh.QueryTableDeletedFields.Count := refresh.QueryTableDeletedFields.DeletedField.Count;
          refresh.QueryTableDeletedFields.SetPresent(@refresh.QueryTableDeletedFields.Count);
        end;
        fields.Delete(index);
      end
      else
        Inc(index);
  finally
    ids.Free;
  end;
  var at: integer := 0; // where the next column's field goes: after the field of the column before it
  for var column: TTableColumnCT in columns do
  begin
    if column.Present[@column.QueryTableFieldId] then
    begin
      for var i := 0 to fields.Count - 1 do
        if fields[i].Present[@fields[i].TableColumnId] and (fields[i].TableColumnId = column.Id) then
          at := i + 1;
      Continue;
    end;
    var field: TQueryTableFieldCT := TQueryTableFieldCT.Create;
    field.Id := refresh.NextId;
    field.DataBound := False;
    field.SetPresent(@field.DataBound);
    field.TableColumnId := column.Id;
    field.SetPresent(@field.TableColumnId);
    fields.Insert(at, field);
    Inc(at);
    column.QueryTableFieldId := field.Id;
    column.SetPresent(@column.QueryTableFieldId);
    refresh.NextId := refresh.NextId + 1;
    refresh.SetPresent(@refresh.NextId);
  end;
  refresh.QueryTableFields.Count := fields.Count;
  refresh.QueryTableFields.SetPresent(@refresh.QueryTableFields.Count);
end;

// the totals row deleted: the table keeps none
procedure TTablesHandler.DropTotals(aTable: TTableE; const aOld: TArea);
begin
  var last: integer := fMap.Last;
  if not fMap.ByRows or (fMap.Delta >= 0) or (aTable.TotalsRowCount = 0) or (aOld.Bottom < fMap.First) or (aOld.Bottom > last) then
    Exit;
  aTable.Clear(@aTable.TotalsRowCount);
  aTable.TotalsRowShown := False;
  aTable.SetPresent(@aTable.TotalsRowShown);
  for var column: TTableColumnCT in aTable.TableColumns.TableColumn do
  begin
    column.Clear(@column.TotalsRowFunction);
    column.Clear(@column.TotalsRowLabel);
    column.Clear('TotalsRowFormula');
  end;
end;

// a calculated column's or totals row's formula: on the sheet, kept as written when it does not parse
procedure TTablesHandler.ShiftColumnFormula(aFormula: TTableFormulaCT);
begin
  var text: string := DecodeText(aFormula.XmlValue);
  var map: TReferenceMap := fMap;
  map.OnSheet := True;
  map.InName := False;
  var shifted, why: string;
  if ShiftFormula(text, map, shifted, why) and (shifted <> text) then
    aFormula.XmlValue := EncodeText(shifted);
end;

// the table's data rows, without its header and totals rows
function TTablesHandler.DataRows(aTable: TTableE; const aArea: TArea): TArea;
begin
  Result := aArea;
  Result.Top := aArea.Top + integer(aTable.HeaderRowCount);
  Result.Bottom := aArea.Bottom - integer(aTable.TotalsRowCount);
end;

// rows inserted inside the table or grown under it take the calculated columns' formulas
procedure TTablesHandler.FillRows(aTable: TTableE; const aOld, aArea: TArea);
begin
  if not fMap.ByRows or (fMap.Delta <= 0) or (fMap.First <= aOld.Top) or (fMap.First > aArea.Bottom) then
    Exit;
  var data: TArea := DataRows(aTable, aArea);
  var columns: TTableColumnCTList := aTable.TableColumns.TableColumn;
  for var index := 0 to columns.Count - 1 do
    if columns[index].IsPresent('CalculatedColumnFormula') and not columns[index].CalculatedColumnFormula.&Array then
    begin
      var text: string := DecodeText(columns[index].CalculatedColumnFormula.XmlValue);
      for var row := Max(fMap.First, data.Top) to Min(fMap.First + fMap.Delta - 1, data.Bottom) do
      begin
        var filled, why: string;
        if ShiftFormula(text, TReferenceMap.Fill(row - data.Top, 0), filled, why) then
          fStore.PutFormula(row, aArea.Left + index, filled);
      end;
    end;
end;

// the autofilter over the header and data rows, its columns following; rows its gone columns hid shown
procedure TTablesHandler.ShiftFilter(aTable: TTableE; const aOld, aArea: TArea);
begin
  if not aTable.IsPresent('AutoFilter') then
    Exit;
  var filter: TAutoFilterCT := aTable.AutoFilter;
  var data: TArea := DataRows(aTable, aArea);
  var shown: TArea := aArea;
  shown.Bottom := data.Bottom;
  filter.Ref := shown.CellsAddress;
  if not fMap.ByRows and ShiftFilterColumns(filter, aOld.Left, aArea.Left, fMap) then
    fStore.ShowRows(data.Top, data.Bottom);
end;

// gone with its range or its last condition; aGrown: rows at the end of its areas are theirs, aAtTop: those at their top
procedure TTablesHandler.ShiftSort(aTable: TTableE; aGrown, aAtTop: boolean);

  function Moved(const aAddress: string): string;
  begin
    Result := fMap.MovedSqref(aAddress, aGrown and not aAtTop, TSheetEnd.seMoves);
    var area: TArea;
    if not aAtTop or not TArea.TryParse(aAddress, area) or (area.Top <> fMap.First) then
      Exit;
    Inc(area.Bottom, fMap.Count);
    Result := area.CellsAddress;
  end;

begin
  if not aTable.IsPresent('SortState') then
    Exit;
  var sort: TSortStateCT := aTable.SortState;
  var ref: string := Moved(sort.Ref);
  if ref <> '' then
  begin
    sort.Ref := ref;
    for var i := sort.SortCondition.Count - 1 downto 0 do
    begin
      var condition: string := Moved(sort.SortCondition[i].Ref);
      if condition = '' then
        sort.SortCondition.Delete(i)
      else
        sort.SortCondition[i].Ref := condition;
    end;
  end;
  if (ref = '') or (sort.SortCondition.Count = 0) then
    aTable.Clear('SortState');
end;

// the tables moved, then the data rows a delete kept emptied: each Excel's insert row of its table
procedure TTablesHandler.Apply;
begin
  for var kept: TKeptFormula in fKept do
  begin
    fBook.Package.EditPart<TTableE>(kept.Part);
    kept.Formula.XmlValue := EncodeText(kept.Text);
  end;
  if fMap.Count <> 0 then
    ShiftTables;
  for var area: TArea in fCleared do
    for var row: TRowCT in fStore.RowEntries(area.Top, area.Bottom) do
      for var cell: TCellCT in row.C do
        if (TUtility.ColumnOf(cell.R) >= area.Left) and (TUtility.ColumnOf(cell.R) <= area.Right) then
          fStore.RemoveValue(cell);
  for var part: string in fEmptied do
  begin
    var table: TTableE := fBook.Package.EditPart<TTableE>(part);
    table.InsertRow := True;
    table.SetPresent(@table.InsertRow);
  end;
end;

type
  // a cell a chart's reference names: its cached points are its cells in order
  TChartCell = record
    Sheet: string;
    Row, Column: integer;
  end;

// the cells of a chart's reference in order; False for what is not single rows or columns of cells
function ChartCells(const aText: string; out aCells: TArray<TChartCell>): boolean;
const
  cMostCells = 65536;
begin
  aCells := nil;
  var text: string := aText.Trim;
  if text.StartsWith('(') and text.EndsWith(')') then
    text := text.Substring(1, text.Length - 2);
  var parts: TArray<string> := [];
  var quoted: boolean := False;
  var start: integer := 0;
  for var i := 0 to text.Length - 1 do
    if text.Chars[i] = '''' then
      quoted := not quoted
    else if (text.Chars[i] = ',') and not quoted then
    begin
      parts := parts + [text.Substring(start, i - start)];
      start := i + 1;
    end;
  parts := parts + [text.Substring(start)];
  var cells: TList<TChartCell> := TList<TChartCell>.Create;
  try
    for var part: string in parts do
    begin
      var bang: integer := part.LastIndexOf('!');
      if bang < 0 then
        Exit(False);
      var cell: TChartCell := Default(TChartCell);
      cell.Sheet := part.Substring(0, bang).Trim;
      if (cell.Sheet.Length >= 2) and cell.Sheet.StartsWith('''') and cell.Sheet.EndsWith('''') then
        cell.Sheet := cell.Sheet.Substring(1, cell.Sheet.Length - 2).Replace('''''', '''');
      var at: TArea;
      if not TArea.TryParse(part.Substring(bang + 1), at) or (at.Top <> at.Bottom) and (at.Left <> at.Right) or
        (cells.Count + (at.Bottom - at.Top + 1) * (at.Right - at.Left + 1) > cMostCells) then
        Exit(False);
      for var row := at.Top to at.Bottom do
        for var column := at.Left to at.Right do
        begin
          cell.Row := row;
          cell.Column := column;
          cells.Add(cell);
        end;
    end;
    aCells := cells.ToArray;
    Result := True;
  finally
    cells.Free;
  end;
end;

// each cached point's index after the reference changed (-1: its cell deleted), aTotal the new count; False: not single rows or columns
function ChartPoints(const aBefore, aAfter, aSheet: string; const aMap: TReferenceMap;
  out aIndexes: TArray<integer>; out aTotal: integer): boolean;

  function Key(const aCell: TChartCell): string;
  begin
    Result := Format('%s!%d,%d', [aCell.Sheet, aCell.Row, aCell.Column]);
  end;

begin
  aIndexes := nil;
  aTotal := 0;
  var before, after: TArray<TChartCell>;
  Result := ChartCells(aBefore, before) and ChartCells(aAfter, after);
  if not Result then
    Exit;
  var places: TDictionary<string, integer> := TDictionary<string, integer>.Create(TIStringComparer.Ordinal);
  try
    for var i := 0 to High(after) do
      places.AddOrSetValue(Key(after[i]), i);
    SetLength(aIndexes, Length(before));
    for var i := 0 to High(before) do
    begin
      var cell: TChartCell := before[i];
      if AnsiSameText(cell.Sheet, aSheet) then
        if aMap.ByRows then
          cell.Row := aMap.MovedIndex(cell.Row)
        else
          cell.Column := aMap.MovedIndex(cell.Column);
      if (cell.Row = 0) or (cell.Column = 0) or not places.TryGetValue(Key(cell), aIndexes[i]) then
        aIndexes[i] := -1;
    end;
    aTotal := Length(after);
  finally
    places.Free;
  end;
end;

procedure MoveNumPoints(aData: TNumDataCT; const aIndexes: TArray<integer>; aTotal: integer);
begin
  for var i := aData.Pt.Count - 1 downto 0 do
  begin
    var point: TNumValCT := aData.Pt[i];
    if (point.Idx < cardinal(Length(aIndexes))) and (aIndexes[point.Idx] >= 0) then
      point.Idx := aIndexes[point.Idx]
    else
      aData.Pt.Remove(point);
  end;
  aData.PtCount.Val := aTotal;
end;

procedure MoveStrPoints(aData: TStrDataCT; const aIndexes: TArray<integer>; aTotal: integer);
begin
  for var i := aData.Pt.Count - 1 downto 0 do
  begin
    var point: TStrValCT := aData.Pt[i];
    if (point.Idx < cardinal(Length(aIndexes))) and (aIndexes[point.Idx] >= 0) then
      point.Idx := aIndexes[point.Idx]
    else
      aData.Pt.Remove(point);
  end;
  aData.PtCount.Val := aTotal;
end;

// a chart's objects that name cells: the references' c:f and extensions' elements kept as read
procedure ChartReferences(aObject: TBasite; aFound: TList<TXmlite>; aSeen: TDictionary<TBasite, boolean>);
begin
  if aSeen.ContainsKey(aObject) then
    Exit;
  aSeen.Add(aObject, True);
  if (aObject is TNumRefCT) or (aObject is TStrRefCT) or (aObject is TMultiLvlStrRefCT) or (aObject is TExtensionCT) then
    aFound.Add(TXmlite(aObject));
  for var element: TProperty in aObject.Meta.Xmlite.Elements.Values do
    case element.PropertyType of
      TPropertyType.ptBasite:
        begin
          var child: TBasite := TPropertyBasite(element).ObjectPointer(aObject)^;
          if child <> nil then
            ChartReferences(child, aFound, aSeen);
        end;
      TPropertyType.ptBasiteList:
        begin
          var list: TBasiteList := TPropertyBasiteList(element).ObjectPointer(aObject)^;
          if list <> nil then
            for var child: TBasite in list do
              ChartReferences(child, aFound, aSeen);
        end;
    end;
  if aObject.Meta.Xmlite.IsTXmlite then
    for var child: TBasite in TXmlite(aObject).XmlAny do
      ChartReferences(child, aFound, aSeen);
end;

function ChartFormula(aReference: TXmlite): string;
begin
  if aReference is TNumRefCT then
    Result := TNumRefCT(aReference).F
  else if aReference is TStrRefCT then
    Result := TStrRefCT(aReference).F
  else
    Result := TMultiLvlStrRefCT(aReference).F;
end;

// the charts of every sheet's and chart sheet's drawings (but a deleted sheet's), in aCharts: why one cannot move, '' else
function TChartsHandler.ChartParts(aCharts: TList<string>): string;
begin
  Result := '';
  var package: TPackageOoxml := fBook.Package;
  var owners: TList<string> := TList<string>.Create;
  var drawings: TList<string> := TList<string>.Create;
  try
    for var sheet: TXlsxWalkSheet in fWalk.Sheets do
      if (sheet <> fSheet) or (fMap.Change <> TReferenceChange.rcSheetDelete) then
        owners.Add(sheet.Store.Part);
    for var relationship: TRelationshipOoxml in package.Relationships(fBook.WorkbookPart) do
      if relationship.&Type.EndsWith(cChartsheet) and (relationship.Part <> '') then
        owners.Add(relationship.Part);
    for var owner: string in owners do
      for var relationship: TRelationshipOoxml in package.Relationships(owner) do
        if relationship.&Type.EndsWith(cDrawing) and (relationship.Part <> '') and not drawings.Contains(relationship.Part) then
          drawings.Add(relationship.Part);
    for var drawing: string in drawings do
      for var relationship: TRelationshipOoxml in package.Relationships(drawing) do
        if relationship.&Type.EndsWith(cChartEx) then
          Exit('charts of Excel 2016''s kinds (chartEx), which Calcite does not move yet')
        else if relationship.&Type.EndsWith(cChart) and (relationship.Part <> '') and not aCharts.Contains(relationship.Part) then
          aCharts.Add(relationship.Part);
  finally
    drawings.Free;
    owners.Free;
  end;
end;

// one chart's references through the map, the changed ones in fMoves: why it, or one naming the sheet, does not read
function TChartsHandler.PlanChart(const aPart: string; aFound: TList<TXmlite>; aSeen: TDictionary<TBasite, boolean>): string;
begin
  var chart: TChartSpaceE := fBook.Package.Part<TChartSpaceE>(aPart);
  if chart = nil then
    Exit(Format('a chart that does not read (%s)', [aPart]));
  aFound.Clear;
  aSeen.Clear;
  ChartReferences(chart, aFound, aSeen);
  for var reference: TXmlite in aFound do
  begin
    var move: TChartMove := Default(TChartMove);
    move.Part := aPart;
    move.Reference := reference;
    move.Index := -1;
    var why: string := '';
    if reference is TExtensionCT then
    begin
      for var index := 0 to reference.XmlUnknown.Count - 1 do
      begin
        move.Before := reference.XmlUnknown[index].Xml;
        move.Index := index;
        if not MappedKeptXml(move.Before, fName, fMap, move.After, why) then
          Exit(Format('a formula of the chart %s does not read: %s', [aPart, why]));
        if move.After <> move.Before then
          fMoves.Add(move);
      end;
      Continue;
    end;
    move.Before := ChartFormula(reference);
    if not ShiftFormula(move.Before, fMap, move.After, why) then
    begin
      if TUtility.MayNameSheet(move.Before, fName) then
        Exit(Format('the formula %s of the chart %s does not read: %s', [move.Before, aPart, why]));
      Continue;
    end;
    if move.After <> move.Before then
      fMoves.Add(move);
  end;
  Result := '';
end;

function TChartsHandler.Plan: string;
begin
  var charts: TList<string> := TList<string>.Create;
  var found: TList<TXmlite> := TList<TXmlite>.Create;
  var seen: TDictionary<TBasite, boolean> := TDictionary<TBasite, boolean>.Create;
  try
    Result := ChartParts(charts);
    for var part: string in charts do
      if Result = '' then
        Result := PlanChart(part, found, seen);
  finally
    seen.Free;
    found.Free;
    charts.Free;
  end;
end;

// the planned chart references written; their cached points follow their cells
procedure TChartsHandler.Apply;
begin
  var package: TPackageOoxml := fBook.Package;
  for var move: TChartMove in fMoves do
  begin
    package.EditPart<TChartSpaceE>(move.Part);
    if move.Index >= 0 then
    begin
      var kept: TXmliteUnknown := move.Reference.XmlUnknown[move.Index];
      kept.Xml := move.After;
      move.Reference.XmlUnknown[move.Index] := kept;
      Continue;
    end;
    var indexes: TArray<integer>;
    var total: integer;
    var points: boolean := ChartPoints(move.Before, move.After, fName, fMap, indexes, total);
    if move.Reference is TNumRefCT then
    begin
      var reference: TNumRefCT := TNumRefCT(move.Reference);
      reference.F := move.After;
      if points and reference.IsPresent('NumCache') then
        MoveNumPoints(reference.NumCache, indexes, total);
    end
    else if move.Reference is TStrRefCT then
    begin
      var reference: TStrRefCT := TStrRefCT(move.Reference);
      reference.F := move.After;
      if points and reference.IsPresent('StrCache') then
        MoveStrPoints(reference.StrCache, indexes, total);
    end
    else // a multi-level cache's levels are its columns or rows: Excel reads it again
      TMultiLvlStrRefCT(move.Reference).F := move.After;
  end;
end;

procedure TChartsHandler.Written(aTo: TStringBuilder);
begin
  for var move: TChartMove in fMoves do
    aTo.Append(move.After).Append(#10);
end;

const
  // a VML note box's x:Anchor: LeftColumn, LeftOffset, TopRow, TopOffset, RightColumn, RightOffset, BottomRow, BottomOffset (pixels)
  cBoxLeft = 0;
  cBoxTop = 2;
  cBoxRight = 4;
  cBoxBottom = 6;

// a VML note's cells: from its own one to its box's last row and column; False for a shape that is no note
function NoteCells(aItem: TBasite; out aCells: TArea): boolean;
begin
  Result := False;
  if not (aItem is TShapeE) or (TShapeE(aItem).ClientData.Count <> 1) then
    Exit;
  var data: TClientDataE := TShapeE(aItem).ClientData[0];
  if (data.ObjectType <> stotNote) or (data.Row.Count <> 1) or (data.Column.Count <> 1) or (data.Anchor.Count <> 1) then
    Exit;
  var box: TArray<string> := string(data.Anchor[0]).Split([',']);
  if Length(box) <> 8 then
    Exit;
  aCells.Top := data.Row[0] + 1;
  aCells.Left := data.Column[0] + 1;
  aCells.Bottom := Max(aCells.Top, StrToIntDef(box[cBoxBottom].Trim, 0) + 1);
  aCells.Right := Max(aCells.Left, StrToIntDef(box[cBoxRight].Trim, 0) + 1);
  Result := True;
end;

// a CSS length as Excel writes a VML box's: whole inches in in, else points
function VmlLength(aEmus: Int64): string;
const
  cInch = 914400;
  cPoint = 12700;
begin
  if (aEmus <> 0) and (aEmus mod cInch = 0) then
    Result := IntToStr(aEmus div cInch) + 'in'
  else
    Result := TUtility.FloatText(aEmus / cPoint, ftDouble) + 'pt';
end;

// a VML style with one property's value replaced, its spacing kept; one not there stays out
function StyleWith(const aStyle, aName, aValue: string): string;
begin
  var items: TArray<string> := aStyle.Split([';']);
  for var k := 0 to High(items) do
    if items[k].Split([':'])[0].Trim = aName then
      items[k] := items[k].Substring(0, items[k].Length - items[k].TrimLeft.Length) + aName + ':' + aValue;
  Result := string.Join(';', items);
end;

// a note box's edge on the axis: its row's or column's start and its offset in pixels, never past that row or column
function BoxEdge(aAxis: TAxis; aIndex, aPixels: integer): Int64;
const
  cPixel = 9525;
begin
  Result := aAxis.Start(aIndex) + Min(Int64(aPixels) * cPixel, aAxis.Start(aIndex + 1) - aAxis.Start(aIndex));
end;

// Excel numbers the boxes left from 1
procedure NumberBoxes(aDrawing: TVmlDrawing);
begin
  var z: integer := 0;
  for var item: TBasite in aDrawing.XmlAny do
    if item is TShapeE then
    begin
      Inc(z);
      TShapeE(item).Style := StyleWith(TShapeE(item).Style, 'z-index', IntToStr(z));
    end;
end;

constructor TChartsHandler.Create(aWalk: TXlsxWalk);
begin
  inherited;
  fMoves := TList<TChartMove>.Create;
end;

destructor TChartsHandler.Destroy;
begin
  fMoves.Free;
  inherited;
end;

constructor TXlsxPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet);
begin
  inherited Create;
  fBook := aBook;
  fStore := aSheet.Store;
  fName := aSheet.Name;
end;

procedure TMergePlaces.List;
begin
  var merged: TMergeCellCTList := fStore.Objects(False).MergeCells.MergeCell;
  for var index: integer := 0 to merged.Count - 1 do
    Add(index, merged[index].Ref, TAreaRule.arMerged);
end;

procedure TMergePlaces.Moved(aPlace: TPlace);
begin
  if (aPlace.Now.Top = aPlace.Now.Bottom) and (aPlace.Now.Left = aPlace.Now.Right) then
    Gone(aPlace)
  else
    fStore.Objects(True).MergeCells.MergeCell[aPlace.Item].Ref := aPlace.Address;
end;

procedure TMergePlaces.Gone(aPlace: TPlace);
begin
  fStore.Objects(True).MergeCells.MergeCell.Delete(aPlace.Item);
end;

procedure TMergePlaces.Written;
begin
  var sheet: TWorksheetE := fStore.Objects(True);
  if sheet.MergeCells.MergeCell.Count = 0 then // the schema wants one at least
    sheet.Clear('MergeCells')
  else if sheet.MergeCells.Present[@sheet.MergeCells.Count] then
    sheet.MergeCells.Count := sheet.MergeCells.MergeCell.Count;
end;

procedure TFormattingPlaces.List;
begin
  var formats: TConditionalFormattingCTList := fStore.Objects(False).ConditionalFormatting;
  for var index: integer := 0 to formats.Count - 1 do
    Add(index, formats[index].Sqref, TAreaRule.arFormat);
end;

procedure TFormattingPlaces.Moved(aPlace: TPlace);
begin
  fStore.Objects(True).ConditionalFormatting[aPlace.Item].Sqref := aPlace.Address;
end;

procedure TFormattingPlaces.Gone(aPlace: TPlace);
begin
  fStore.Objects(True).ConditionalFormatting.Delete(aPlace.Item);
end;

procedure TValidationPlaces.List;
begin
  var validations: TDataValidationCTList := fStore.Objects(False).DataValidations.DataValidation;
  for var index: integer := 0 to validations.Count - 1 do
    Add(index, validations[index].Sqref, TAreaRule.arFormat);
end;

procedure TValidationPlaces.Moved(aPlace: TPlace);
begin
  fStore.Objects(True).DataValidations.DataValidation[aPlace.Item].Sqref := aPlace.Address;
end;

procedure TValidationPlaces.Gone(aPlace: TPlace);
begin
  fStore.Objects(True).DataValidations.DataValidation.Delete(aPlace.Item);
end;

procedure TValidationPlaces.Written;
begin
  var sheet: TWorksheetE := fStore.Objects(True);
  if sheet.DataValidations.DataValidation.Count = 0 then
    sheet.Clear('DataValidations')
  else if sheet.DataValidations.Present[@sheet.DataValidations.Count] then
    sheet.DataValidations.Count := sheet.DataValidations.DataValidation.Count;
end;

procedure TLinkPlaces.List;
begin
  var links: THyperlinkCTList := fStore.Objects(False).Hyperlinks.Hyperlink;
  for var index: integer := 0 to links.Count - 1 do
  begin
    var rule: TAreaRule := TAreaRule.arPlain;
    if Pos(':', links[index].Ref) = 0 then // on the sheet's last row it moves up, a longer one stretches
      rule := TAreaRule.arMerged;
    Add(index, links[index].Ref, rule);
  end;
end;

procedure TLinkPlaces.Moved(aPlace: TPlace);
begin
  fStore.Objects(True).Hyperlinks.Hyperlink[aPlace.Item].Ref := aPlace.Address;
end;

procedure TLinkPlaces.Gone(aPlace: TPlace);
begin
  fStore.Objects(True).Hyperlinks.Hyperlink.Delete(aPlace.Item);
end;

procedure TLinkPlaces.Written;
begin
  var sheet: TWorksheetE := fStore.Objects(True);
  if sheet.Hyperlinks.Hyperlink.Count = 0 then
    sheet.Clear('Hyperlinks');
end;

procedure TIgnoredErrorPlaces.List;
begin
  var errors: TIgnoredErrorCTList := fStore.Objects(False).IgnoredErrors.IgnoredError;
  for var index: integer := 0 to errors.Count - 1 do
    Add(index, errors[index].Sqref, TAreaRule.arPlain);
end;

procedure TIgnoredErrorPlaces.Moved(aPlace: TPlace);
begin
  fStore.Objects(True).IgnoredErrors.IgnoredError[aPlace.Item].Sqref := aPlace.Address;
end;

procedure TIgnoredErrorPlaces.Gone(aPlace: TPlace);
begin
  fStore.Objects(True).IgnoredErrors.IgnoredError.Delete(aPlace.Item);
end;

procedure TIgnoredErrorPlaces.Written;
begin
  var sheet: TWorksheetE := fStore.Objects(True);
  if sheet.IgnoredErrors.IgnoredError.Count = 0 then
    sheet.Clear('IgnoredErrors');
end;

procedure TProtectedRangePlaces.List;
begin
  var ranges: TProtectedRangeCTList := fStore.Objects(False).ProtectedRanges.ProtectedRange;
  for var index: integer := 0 to ranges.Count - 1 do
    Add(index, ranges[index].Sqref, TAreaRule.arPlain);
end;

procedure TProtectedRangePlaces.Moved(aPlace: TPlace);
begin
  fStore.Objects(True).ProtectedRanges.ProtectedRange[aPlace.Item].Sqref := aPlace.Address;
end;

procedure TProtectedRangePlaces.Gone(aPlace: TPlace);
begin
  fStore.Objects(True).ProtectedRanges.ProtectedRange.Delete(aPlace.Item);
end;

procedure TProtectedRangePlaces.Written;
begin
  var sheet: TWorksheetE := fStore.Objects(True);
  if sheet.ProtectedRanges.ProtectedRange.Count = 0 then
    sheet.Clear('ProtectedRanges');
end;

function TRowBreakPlaces.ByRows: boolean;
begin
  Result := True;
end;

function TColumnBreakPlaces.ByRows: boolean;
begin
  Result := False;
end;

function TRowBreakPlaces.Breaks(aEdit: boolean): TPageBreakCT;
begin
  if ByRows then
    Result := fStore.Objects(aEdit).RowBreaks
  else
    Result := fStore.Objects(aEdit).ColBreaks;
end;

// its first line is the break: exact at the sheet's end too
procedure TRowBreakPlaces.List;
begin
  var items: TBreakCTList := Breaks(False).Brk;
  for var index: integer := 0 to items.Count - 1 do
  begin
    var line: integer := items[index].Id;
    if ByRows and (line >= 1) and (line <= TUtility.cMaxRow) then
      Add(index, TArea.Make(line, 1, line, TUtility.cMaxColumn), TAreaRule.arPlain)
    else if not ByRows and (line >= 1) and (line <= TUtility.cMaxColumn) then
      Add(index, TArea.Make(1, line, TUtility.cMaxRow, line), TAreaRule.arPlain);
  end;
end;

procedure TRowBreakPlaces.Moved(aPlace: TPlace);
begin
  var item: TBreakCT := Breaks(True).Brk[aPlace.Item];
  if ByRows then
    item.Id := aPlace.Now.Top
  else
    item.Id := aPlace.Now.Left;
end;

procedure TRowBreakPlaces.Gone(aPlace: TPlace);
begin
  Breaks(True).Brk.Delete(aPlace.Item);
end;

procedure TRowBreakPlaces.Written;
begin
  var page: TPageBreakCT := Breaks(True);
  if page.Brk.Count = 0 then
  begin
    if ByRows then
      fStore.Objects(True).Clear('RowBreaks')
    else
      fStore.Objects(True).Clear('ColBreaks');
    Exit;
  end;
  if page.Present[@page.Count] then
    page.Count := page.Brk.Count;
  if not page.Present[@page.ManualBreakCount] then
    Exit;
  var manual: integer := 0;
  for var item: TBreakCT in page.Brk do
    if item.Man then
      Inc(manual);
  page.ManualBreakCount := manual;
end;

// two numbers a view: its rows, its columns
procedure TPanePlaces.List;
begin
  var views: TSheetViewCTList := fStore.Objects(False).SheetViews.SheetView;
  for var index: integer := 0 to views.Count - 1 do
  begin
    if not views[index].IsPresent('Pane') or not (views[index].Pane.State in [stpsFrozen, stpsFrozenSplit]) then
      Continue;
    var rows: integer := Trunc(views[index].Pane.YSplit);
    var columns: integer := Trunc(views[index].Pane.XSplit);
    if rows > 0 then
      Add(index * 2, TArea.Make(1, 1, rows, TUtility.cMaxColumn), TAreaRule.arPlain);
    if columns > 0 then
      Add(index * 2 + 1, TArea.Make(1, 1, TUtility.cMaxRow, columns), TAreaRule.arPlain);
  end;
end;

// the first cell shown under them goes along by as much
procedure TPanePlaces.Split(aPlace: TPlace; aRows, aColumns: integer);
begin
  var pane: TPaneCT := fStore.Objects(True).SheetViews.SheetView[aPlace.Item div 2].Pane;
  var at: TArea;
  var shown: boolean := TArea.TryParse(pane.TopLeftCell, at);
  if Odd(aPlace.Item) then
  begin
    pane.XSplit := aColumns;
    at.Left := Max(1, at.Left + aColumns - aPlace.Was.Right);
  end
  else
  begin
    pane.YSplit := aRows;
    at.Top := Max(1, at.Top + aRows - aPlace.Was.Bottom);
  end;
  if shown then
    pane.TopLeftCell := TUtility.CellName(at.Top, at.Left);
end;

procedure TPanePlaces.Moved(aPlace: TPlace);
begin
  Split(aPlace, aPlace.Now.Bottom, aPlace.Now.Right);
end;

procedure TPanePlaces.Gone(aPlace: TPlace);
begin
  Split(aPlace, 1, 1);
end;

procedure TDimensionPlaces.List;
begin
  Add(0, fStore.Objects(False).Dimension.Ref, TAreaRule.arMerged);
end;

procedure TDimensionPlaces.Moved(aPlace: TPlace);
begin
  fStore.Objects(True).Dimension.Ref := aPlace.Address;
end;

procedure TDimensionPlaces.Gone(aPlace: TPlace);
begin
  fStore.Objects(True).Dimension.Ref := 'A1';
end;

const
  // the places' items: the sort's range (its conditions from 1), the filter's area
  cSortRange = 0;
  cFilterArea = -1;

function TSortPlaces.HasSort: boolean;
begin
  Result := fStore.Objects(False).IsPresent('SortState');
end;

function TSortPlaces.Sort(aEdit: boolean): TSortStateCT;
begin
  Result := fStore.Objects(aEdit).SortState;
end;

procedure TSortPlaces.DropSort;
begin
  fStore.Objects(True).Clear('SortState');
end;

procedure TSortPlaces.List;
begin
  var state: TSortStateCT := Sort(False);
  Add(cSortRange, state.Ref, TAreaRule.arMerged);
  for var index: integer := 0 to state.SortCondition.Count - 1 do
    Add(cSortRange + 1 + index, state.SortCondition[index].Ref, TAreaRule.arMerged);
end;

procedure TSortPlaces.Moved(aPlace: TPlace);
begin
  if aPlace.Item = cSortRange then
    Sort(True).Ref := aPlace.Address
  else
    Sort(True).SortCondition[aPlace.Item - cSortRange - 1].Ref := aPlace.Address;
end;

procedure TSortPlaces.Gone(aPlace: TPlace);
begin
  if aPlace.Item = cSortRange then
    DropSort
  else
    Sort(True).SortCondition.Delete(aPlace.Item - cSortRange - 1);
end;

procedure TSortPlaces.Written;
begin
  if HasSort and (Sort(False).SortCondition.Count = 0) then
    DropSort;
end;

function TFilterPlaces.HasSort: boolean;
begin
  var sheet: TWorksheetE := fStore.Objects(False);
  Result := sheet.IsPresent('AutoFilter') and sheet.AutoFilter.IsPresent('SortState');
end;

function TFilterPlaces.Sort(aEdit: boolean): TSortStateCT;
begin
  Result := fStore.Objects(aEdit).AutoFilter.SortState;
end;

procedure TFilterPlaces.DropSort;
begin
  fStore.Objects(True).AutoFilter.Clear('SortState');
end;

procedure TFilterPlaces.List;
begin
  var filter: TAutoFilterCT := fStore.Objects(False).AutoFilter;
  var area: TArea;
  if not TArea.TryParse(filter.Ref, area) then
    Exit;
  AddWithLines(cFilterArea, filter.Ref, TAreaRule.arMerged); // TRAP: listed first, so told after its sort
  if HasSort then
    inherited;
end;

function TFilterPlaces.Refusal(aPlace: TPlace): string;
begin
  Result := '';
  var columns: TFilterColumnCTList := fStore.Objects(False).AutoFilter.FilterColumn;
  if (aPlace.Item <> cFilterArea) or (columns.Count = 0) then
    Exit;
  if aPlace.RowsCut then
    Exit(Format(cRowsThroughFilter, ['list', aPlace.Was.CellsAddress]));
  var left: integer := 0;
  for var column: TFilterColumnCT in columns do
    if aPlace.ColumnNow(column.ColId) >= 0 then
      Inc(left);
  if (left > 0) and (left < columns.Count) then
    Result := Format(cFilterColumnGone, ['list', aPlace.Was.CellsAddress]);
end;

// the rows the filter hid are shown when its last filtered column goes
procedure TFilterPlaces.MoveColumns(aPlace: TPlace);
begin
  var columns: TFilterColumnCTList := fStore.Objects(True).AutoFilter.FilterColumn;
  if columns.Count = 0 then
    Exit;
  for var index: integer := columns.Count - 1 downto 0 do
  begin
    var column: integer := aPlace.ColumnNow(columns[index].ColId);
    if column < 0 then
      columns.Delete(index)
    else
      columns[index].ColId := column;
  end;
  if columns.Count = 0 then
    fStore.ShowRows(aPlace.Now.Top + 1, aPlace.Now.Bottom);
end;

procedure TFilterPlaces.Moved(aPlace: TPlace);
begin
  if aPlace.Item <> cFilterArea then
    inherited
  else if aPlace.RowNow(0) < 0 then
    Gone(aPlace)
  else
  begin
    fStore.Objects(True).AutoFilter.Ref := aPlace.Address;
    MoveColumns(aPlace);
  end;
end;

procedure TFilterPlaces.Gone(aPlace: TPlace);
begin
  if aPlace.Item <> cFilterArea then
    inherited
  else
  begin
    fStore.Objects(True).Clear('AutoFilter');
    DropHiddenName;
  end;
end;

procedure TFilterPlaces.DropHiddenName;
begin
  var workbook: TWorkbookE := fBook.Package.EditPart<TWorkbookE>(fBook.WorkbookPart);
  if not workbook.IsPresent('DefinedNames') then
    Exit;
  var index: integer := fBook.SheetIndex(fName);
  var names: TDefinedNameCTList := workbook.DefinedNames.DefinedName;
  for var i := names.Count - 1 downto 0 do
    if (names[i].Name = '_xlnm._FilterDatabase') and names[i].Present[@names[i].LocalSheetId] and
      (integer(names[i].LocalSheetId) = index) then
      names.Delete(i);
  if names.Count = 0 then
    workbook.Clear('DefinedNames');
end;

constructor TPivotPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet);
begin
  inherited;
  fPivots := TList<TPivotTable>.Create;
end;

destructor TPivotPlaces.Destroy;
begin
  fPivots.Free;
  inherited;
end;

procedure TPivotPlaces.List;
begin
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fStore.Part, cPivotTable) do
  begin
    var pivot: TPivotTableDefinitionE := fBook.Package.Part<TPivotTableDefinitionE>(relationship.Part);
    var area: TArea;
    if (pivot = nil) or not TArea.TryParse(pivot.Location.Ref, area) then
    begin
      Refuse(Format('a pivot table that does not read (%s)', [relationship.Part]));
      Exit;
    end;
    var item: TPivotTable;
    item.Part := relationship.Part;
    item.PageRows := 0;
    if pivot.Location.RowPageCount > 0 then // the page fields and a blank row
      item.PageRows := Min(area.Top - 1, integer(pivot.Location.RowPageCount) + 1);
    Dec(area.Top, item.PageRows);
    Add(fPivots.Add(item), area, TAreaRule.arMerged);
  end;
end;

function TPivotPlaces.Refusal(aPlace: TPlace): string;
begin
  Result := '';
  if (aPlace.RowsCut or aPlace.ColumnsCut) and not (aPlace.StartGone and aPlace.EndGone) then
    Result := 'We can''t make this change for the selected cells because it will affect a PivotTable. Use the field list to ' +
      'change the report. If you are trying to insert or delete cells, move the PivotTable and try again.'
  else if aPlace.PushedOff or (aPlace.Now.Bottom - aPlace.Now.Top <> aPlace.Was.Bottom - aPlace.Was.Top) or
    (aPlace.Now.Right - aPlace.Now.Left <> aPlace.Was.Right - aPlace.Was.Left) then // its last lines too
    Result := cPushedOff;
end;

procedure TPivotPlaces.Moved(aPlace: TPlace);
begin
  var item: TPivotTable := fPivots[aPlace.Item];
  var area: TArea := aPlace.Now;
  Inc(area.Top, item.PageRows);
  fBook.Package.EditPart<TPivotTableDefinitionE>(item.Part).Location.Ref := area.CellsAddress;
end;

procedure TPivotPlaces.Gone(aPlace: TPlace);
begin
  var part: string := fPivots[aPlace.Item].Part;
  var folder: integer := part.LastIndexOf('/') + 1;
  fBook.Package.RemovePart(part, part.Substring(0, folder) + '_rels/' + part.Substring(folder) + '.rels');
  fBook.Package.RemovePart(fStore.Part, part);
end;

constructor TPivotSourcePlaces.Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet);
begin
  inherited;
  fCaches := TList<string>.Create;
end;

destructor TPivotSourcePlaces.Destroy;
begin
  fCaches.Free;
  inherited;
end;

procedure TPivotSourcePlaces.List;
begin
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fBook.WorkbookPart, cPivotCacheDefinition) do
  begin
    var cache: TPivotCacheDefinitionE := fBook.Package.Part<TPivotCacheDefinitionE>(relationship.Part);
    if cache = nil then
      Refuse(Format('a pivot cache that does not read (%s)', [relationship.Part]))
    else if cache.CacheSource.IsPresent('Consolidation') then // it names its ranges by sheet
      Refuse('a pivot table consolidating ranges, which Calcite does not move yet')
    else if cache.CacheSource.IsPresent('WorksheetSource') then
    begin
      var source: TWorksheetSourceCT := cache.CacheSource.WorksheetSource;
      if (source.Name = '') and AnsiSameText(source.Sheet, fName) and not source.Present[@source.Id] then
        Add(fCaches.Add(relationship.Part), source.Ref, TAreaRule.arPlain);
    end;
  end;
end;

procedure TPivotSourcePlaces.Moved(aPlace: TPlace);
begin
  fBook.Package.EditPart<TPivotCacheDefinitionE>(fCaches[aPlace.Item]).CacheSource.WorksheetSource.Ref := aPlace.Address;
end;

procedure TPivotSourcePlaces.Gone(aPlace: TPlace);
begin
end;

constructor TDrawingPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet);
begin
  inherited;
  fObjects := TList<TAnchored>.Create;
end;

destructor TDrawingPlaces.Destroy;
begin
  fBefore.Free;
  fAfter.Free;
  fObjects.Free;
  inherited;
end;

procedure TDrawingPlaces.AddObject(const aPart: string; aAnchor: TXmlite; aFrom, aTo: TMarkerCT);
begin
  var item: TAnchored := Default(TAnchored);
  item.Part := aPart;
  item.Anchor := aAnchor;
  var cells: TArea;
  cells.Top := aFrom.Row + 1;
  cells.Left := aFrom.Col + 1;
  cells.Bottom := aTo.Row + 1;
  cells.Right := aTo.Col + 1;
  Add(fObjects.Add(item), cells, TAreaRule.arAnchor);
end;

procedure TDrawingPlaces.List;
begin
  var package: TPackageOoxml := fBook.Package;
  for var relationship: TRelationshipOoxml in package.Relationships(fStore.Part) do
    if relationship.&Type.EndsWith(cDrawing) then
    begin
      var drawing: TWsDrE := package.Part<TWsDrE>(relationship.Part);
      if drawing = nil then
      begin
        Refuse(Format('a drawing that does not read (%s)', [relationship.Part]));
        Exit;
      end;
      for var anchor: TTwoCellAnchorCT in drawing.TwoCellAnchor do
        AddObject(relationship.Part, anchor, anchor.From, anchor.&To);
      for var anchor: TOneCellAnchorCT in drawing.OneCellAnchor do
        AddObject(relationship.Part, anchor, anchor.From, anchor.From);
    end;
end;

function TDrawingPlaces.Refusal(aPlace: TPlace): string;
begin
  Result := '';
  var item: TAnchored := fObjects[aPlace.Item];
  var index: integer;
  var offset: Int64;
  var reads: boolean;
  if item.Anchor is TOneCellAnchorCT then
    reads := MarkerPlace(TOneCellAnchorCT(item.Anchor).From, aPlace.ByRows, index, offset)
  else
    reads := MarkerPlace(TTwoCellAnchorCT(item.Anchor).From, aPlace.ByRows, index, offset) and
      MarkerPlace(TTwoCellAnchorCT(item.Anchor).&To, aPlace.ByRows, index, offset);
  if not reads then
    Result := Format('a drawing''s object whose place does not read (%s)', [item.Part]);
end;

// an object that keeps its size, or its place on the sheet, is measured
procedure TDrawingPlaces.Before(aPlace: TPlace);
begin
  var item: TAnchored := fObjects[aPlace.Item];
  if (item.Anchor is TOneCellAnchorCT) or (TTwoCellAnchorCT(item.Anchor).EditAs = steaTwoCell) then
    Exit;
  if fBefore = nil then
    fBefore := TAxis.Create(fStore, aPlace.ByRows);
  var index: integer;
  var offset: Int64;
  MarkerPlace(TTwoCellAnchorCT(item.Anchor).From, aPlace.ByRows, index, offset);
  item.From := fBefore.Start(index) + offset;
  MarkerPlace(TTwoCellAnchorCT(item.Anchor).&To, aPlace.ByRows, index, offset);
  item.&To := fBefore.Start(index) + offset;
  fObjects[aPlace.Item] := item;
end;

// its offset stays as written; a deleted cell's marker is at the start of what follows
procedure TDrawingPlaces.WithCell(aMarker: TMarkerCT; aByRows, aCellGone: boolean; aLine: integer);
begin
  if aCellGone then
    PlaceMarker(aMarker, aByRows, aLine - 1, 0)
  else if aByRows then
    aMarker.Row := aLine - 1
  else
    aMarker.Col := aLine - 1;
end;

// aDistance: from the sheet's top or left
procedure TDrawingPlaces.AtDistance(aMarker: TMarkerCT; aByRows: boolean; aDistance: Int64);
begin
  var index: integer;
  var offset: Int64;
  fAfter.Find(aDistance, index, offset);
  PlaceMarker(aMarker, aByRows, index, offset);
end;

procedure TDrawingPlaces.Moved(aPlace: TPlace);
begin
  var item: TAnchored := fObjects[aPlace.Item];
  fBook.Package.EditPart<TWsDrE>(item.Part);
  if item.Anchor is TOneCellAnchorCT then
    WithCell(TOneCellAnchorCT(item.Anchor).From, aPlace.ByRows, aPlace.StartGone,
      IfThen(aPlace.ByRows, aPlace.Now.Top, aPlace.Now.Left))
  else
    MoveObject(aPlace, TTwoCellAnchorCT(item.Anchor), item);
end;

procedure TDrawingPlaces.MoveObject(aPlace: TPlace; aAnchor: TTwoCellAnchorCT; const aObject: TAnchored);
begin
  var byRows: boolean := aPlace.ByRows;
  if (aAnchor.EditAs <> steaTwoCell) and (fAfter = nil) then
    fAfter := TAxis.Create(fStore, byRows);
  if aAnchor.EditAs = steaAbsolute then
  begin
    AtDistance(aAnchor.From, byRows, aObject.From);
    AtDistance(aAnchor.&To, byRows, aObject.&To);
    Exit;
  end;
  var first: integer := IfThen(byRows, aPlace.Now.Top, aPlace.Now.Left);
  var last: integer := IfThen(byRows, aPlace.Now.Bottom, aPlace.Now.Right);
  WithCell(aAnchor.From, byRows, aPlace.StartGone, first);
  var index: integer;
  var offset: Int64;
  if aAnchor.EditAs = steaOneCell then
  begin
    MarkerPlace(aAnchor.From, byRows, index, offset);
    AtDistance(aAnchor.&To, byRows, fAfter.Start(index) + offset + aObject.&To - aObject.From);
    Exit;
  end;
  WithCell(aAnchor.&To, byRows, aPlace.EndGone, last);
  MarkerPlace(aAnchor.&To, byRows, index, offset);
  if aPlace.StartGone and (first = last) and (offset = 0) then
    Gone(aPlace);
end;

procedure TDrawingPlaces.Gone(aPlace: TPlace);
begin
  var item: TAnchored := fObjects[aPlace.Item];
  fBook.Package.EditPart<TWsDrE>(item.Part).TwoCellAnchor.Remove(TTwoCellAnchorCT(item.Anchor));
end;

function TCommentPlaces.Comments(aEdit: boolean): TCommentCTList;
begin
  if aEdit then
    Result := fBook.Package.EditPart<TCommentsE>(fPart).CommentList.Comment
  else
    Result := fBook.Package.Part<TCommentsE>(fPart).CommentList.Comment;
end;

procedure TCommentPlaces.List;
begin
  var package: TPackageOoxml := fBook.Package;
  for var relationship: TRelationshipOoxml in package.Relationships(fStore.Part) do
    if relationship.&Type.EndsWith(cThreadedComment) then
      Refuse('threaded comments' + cNotYet)
    else if relationship.&Type.EndsWith(cComments) then
      fPart := relationship.Part;
  if fPart = '' then
    Exit;
  if package.Part<TCommentsE>(fPart) = nil then
  begin
    Refuse(Format('notes that do not read (%s)', [fPart]));
    Exit;
  end;
  var notes: TCommentCTList := Comments(False);
  for var index: integer := 0 to notes.Count - 1 do
    Add(index, notes[index].Ref, TAreaRule.arMerged); // TRAP: a cell: arPlain keeps one on the last row reaching it
end;

function TCommentPlaces.Refusal(aPlace: TPlace): string;
begin
  Result := '';
  if aPlace.PushedOff then
    Result := cPushedOff;
end;

procedure TCommentPlaces.Moved(aPlace: TPlace);
begin
  Comments(True)[aPlace.Item].Ref := aPlace.Address;
end;

procedure TCommentPlaces.Gone(aPlace: TPlace);
begin
  Comments(True).Delete(aPlace.Item);
end;

procedure TCommentPlaces.Written;
begin
  if Comments(False).Count = 0 then
    fBook.Package.RemovePart(fStore.Part, fPart);
end;

destructor TNoteBoxPlaces.Destroy;
begin
  fAxis.Free;
  inherited;
end;

// told when any row or column from the note's cell to its box's end changes
procedure TNoteBoxPlaces.List;
begin
  var package: TPackageOoxml := fBook.Package;
  var sheet: TWorksheetE := fStore.Objects(False);
  if not sheet.IsPresent('LegacyDrawing') then
    Exit;
  for var relationship: TRelationshipOoxml in package.Relationships(fStore.Part) do
    if (relationship.Id = sheet.LegacyDrawing.Id) and (relationship.Id <> '') then
      fPart := relationship.Part;
  if fPart = '' then
    Exit;
  var drawing: TVmlDrawing := package.Part<TVmlDrawing>(fPart);
  if (drawing = nil) or (drawing.XmlUnknown.Count > 0) then
  begin
    Refuse(Format('notes whose drawing does not read (%s)', [fPart]));
    Exit;
  end;
  for var index: integer := 0 to drawing.XmlAny.Count - 1 do
  begin
    var item: TBasite := drawing.XmlAny[index];
    var cells: TArea;
    if NoteCells(item, cells) then
      AddWithLines(index, cells, TAreaRule.arPlain)
    else if not (item is TShapelayoutE) and not (item is TShapetypeE) then
      Refuse('shapes other than notes in the sheet''s VML drawing (Forms controls)' + cNotYet);
  end;
end;

// a part is edited only when it changes: one that did not read back exactly still saves
procedure TNoteBoxPlaces.Moved(aPlace: TPlace);
begin
  if aPlace.StartGone then // the note's cell
    Gone(aPlace)
  else
  begin
    if fAxis = nil then
      fAxis := TAxis.Create(fStore, aPlace.ByRows);
    MoveBox(TShapeE(fBook.Package.EditPart<TVmlDrawing>(fPart).XmlAny[aPlace.Item]), aPlace.ByRows,
      IfThen(aPlace.ByRows, aPlace.Now.Top - aPlace.Was.Top, aPlace.Now.Left - aPlace.Was.Left));
  end;
end;

procedure TNoteBoxPlaces.Gone(aPlace: TPlace);
begin
  fBook.Package.EditPart<TVmlDrawing>(fPart).XmlAny.Delete(aPlace.Item);
  fRemoved := True;
end;

// a note's box with its cell, aBy rows or columns on, and measured again
procedure TNoteBoxPlaces.MoveBox(aShape: TShapeE; aByRows: boolean; aBy: integer);
var
  anchor: array[0 .. 7] of integer; // not an inline var: Delphi 10.3 takes no structured type there
begin
  var data: TClientDataE := aShape.ClientData[0];
  var text: string := string(data.Anchor[0]);
  var numbers: TArray<string> := text.Split([',']);
  for var k := 0 to High(anchor) do
    anchor[k] := StrToIntDef(numbers[k].Trim, 0);
  if aByRows then
    data.Row[0] := data.Row[0] + aBy
  else
    data.Column[0] := data.Column[0] + aBy;
  var first: integer := IfThen(aByRows, cBoxTop, cBoxLeft); // each edge's offset is next to it
  var last: integer := IfThen(aByRows, cBoxBottom, cBoxRight);
  var by: integer := Max(aBy, -anchor[first]); // never above the first row or column
  Inc(anchor[first], by);
  Inc(anchor[last], by);
  var spaces: string := text.Substring(0, text.Length - text.TrimLeft.Length);
  text := spaces + IntToStr(anchor[0]);
  for var k := 1 to High(anchor) do
    text := text + ', ' + IntToStr(anchor[k]);
  data.Anchor[0] := text;
  var boxStart: Int64 := BoxEdge(fAxis, anchor[first], anchor[first + 1]);
  var boxEnd: Int64 := BoxEdge(fAxis, anchor[last], anchor[last + 1]);
  var size: string := VmlLength(Max(boxEnd - boxStart, 0));
  if aByRows then
    aShape.Style := StyleWith(StyleWith(aShape.Style, 'margin-top', VmlLength(boxStart)), 'height', size)
  else
    aShape.Style := StyleWith(StyleWith(aShape.Style, 'margin-left', VmlLength(boxStart)), 'width', size);
end;

procedure TNoteBoxPlaces.Written;
begin
  if not fRemoved then
    Exit;
  var drawing: TVmlDrawing := fBook.Package.Part<TVmlDrawing>(fPart);
  NumberBoxes(drawing);
  for var item: TBasite in drawing.XmlAny do
    if item is TShapeE then
      Exit;
  fBook.Package.RemovePart(fStore.Part, fPart);
  fStore.Objects(True).Clear('LegacyDrawing');
end;

destructor TPlacesHandler.Destroy;
begin
  fRun.Free;
  inherited;
end;

// the parts first, the sheet's and the workbook's, in the order of their refusals; a kind known by an element too is listed once
function TPlacesHandler.Plan: string;
begin
  fRun := TPlacesRun.Create(fChange);
  var package: TPackageOoxml := fBook.Package;
  var sheet: TWorksheetE := fStore.Objects(False);
  var kinds: TList<TXlsxPlacesClass> := TList<TXlsxPlacesClass>.Create;
  try
    for var known: TKnownKind in cParts do
      if (known.Places <> nil) and (known.Handler = ClassType) and not kinds.Contains(known.Places) and
        ((package.Relationships(fStore.Part, '/' + known.Name) <> nil) or
        (package.Relationships(fBook.WorkbookPart, '/' + known.Name) <> nil)) then
        kinds.Add(known.Places);
    for var known: TKnownKind in cElements do
      if (known.Places <> nil) and (known.Handler = ClassType) and sheet.IsPresent(known.Name) and not kinds.Contains(known.Places) then
        kinds.Add(known.Places);
    for var kind: TXlsxPlacesClass in kinds do
      fRun.Add(kind.Create(fBook, fSheet));
  finally
    kinds.Free;
  end;
  Result := fRun.Refusal;
end;

procedure TPlacesHandler.Apply;
begin
  fRun.Apply;
end;

function TRefusedElementsHandler.Plan: string;
begin
  var sheet: TWorksheetE := fStore.Objects(False);
  for var known: TKnownKind in cElements do
    if (known.Why <> '') and sheet.IsPresent(known.Name) then
      Exit(known.Why + cNotYet);
  Result := '';
end;

function TPartsHandler.Plan: string;
begin
  Result := '';
  var package: TPackageOoxml := fBook.Package;
  var parts: TList<string> := TList<string>.Create;
  var seen: TDictionary<string, boolean> := TDictionary<string, boolean>.Create;
  try
    parts.Add(fBook.WorkbookPart);
    seen.Add(fBook.WorkbookPart, True);
    var next: integer := 0;
    while next < parts.Count do
    begin
      for var relationship: TRelationshipOoxml in package.Relationships(parts[next]) do
      begin
        var name: string := relationship.&Type.Substring(relationship.&Type.LastIndexOf('/') + 1);
        var known: integer := High(cParts);
        while (known >= 0) and (cParts[known].Name <> name) do
          Dec(known);
        if known < 0 then
          Exit(Format('a part of a kind Calcite does not know (%s)', [relationship.&Type]) + cNotYet);
        if cParts[known].Why <> '' then
          Exit(cParts[known].Why + cNotYet);
        if (relationship.Part <> '') and not seen.ContainsKey(relationship.Part) then
        begin
          seen.Add(relationship.Part, True);
          parts.Add(relationship.Part);
        end;
      end;
      Inc(next);
    end;
  finally
    seen.Free;
    parts.Free;
  end;
end;

function TXlsxRun.Handler<T>: T;
begin
  for var item: TXlsxHandler in fHandlers do
    if item is T then
      Exit(T(item));
  Result := nil;
end;

procedure TXlsxRun.Open(aSheet: TXlsxWalkSheet; const aMap: TReferenceMap; const aKinds: array of TXlsxHandlerClass);
begin
  fSheet := aSheet;
  fMap := aMap;
  fHandlers := TObjectList<TXlsxHandler>.Create;
  for var kind: TXlsxHandlerClass in aKinds do
    fHandlers.Add(kind.Create(Self));
end;

function TXlsxRun.Run(aSheet: TXlsxWalkSheet; const aChange: TSheetChange): string;
begin
  fChange := aChange;
  Open(aSheet, Default(TReferenceMap), cShift);
  try
    Result := Shift;
  finally
    FreeAndNil(fHandlers);
  end;
end;

function TXlsxRun.DeleteSheet(aSheet: TXlsxWalkSheet; const aSheets: TArray<string>): string;
begin
  fChange := Default(TSheetChange);
  Open(aSheet, TReferenceMap.SheetDeleted(aSheet.Name, aSheets), cDeleteSheet);
  try
    Result := SheetGone;
  finally
    FreeAndNil(fHandlers);
  end;
end;

function TXlsxRun.DropTables(aSheet: TXlsxWalkSheet; const aTables: TArray<string>): string;
begin
  fChange := Default(TSheetChange);
  Open(aSheet, TReferenceMap.TablesDeleted(aSheet.Name, aTables), cDropTables);
  try
    Result := TablesGone;
  finally
    FreeAndNil(fHandlers);
  end;
end;

function TXlsxRun.TablesGone: string;
begin
  Mapped;
  Result := Planned;
  if Result <> '' then
    Exit;
  Handler<TNamesHandler>.Apply;
  Handler<TFormulasHandler>.ApplyRules;
  Handler<TFormulasHandler>.Apply;
  Handler<TTablesHandler>.Apply;
  for var sheet: TXlsxWalkSheet in fSheets do
    sheet.Store.Forget;
  fBook.ValueChanged;
  fBook.FormulaChanged;
end;

// the tables keep their rows, the map is made from the change, every handler plans, then they apply: the order matters
function TXlsxRun.Shift: string;
begin
  Result := '';
  var cells: TCellsHandler := Handler<TCellsHandler>;
  var tables: TTablesHandler := Handler<TTablesHandler>;
  var charts: TChartsHandler := Handler<TChartsHandler>;
  var formulas: TFormulasHandler := Handler<TFormulasHandler>;
  var names: TNamesHandler := Handler<TNamesHandler>;
  tables.KeepRows(fChange);
  if fChange.Inserted then
    fMap := TReferenceMap.Inserted(fSheet.Name, fChange.ByRows, fChange.First, fChange.Count)
  else
    fMap := TReferenceMap.Deleted(fSheet.Name, fChange.ByRows, fChange.First, fChange.Count);
  tables.Complete(fChange, fMap);
  Mapped;
  if fMap.Count <> 0 then
  begin
    Result := Planned;
    if Result <> '' then
      Exit;
    names.Apply;
    formulas.ApplyRules;
    cells.Apply;
    for var item: TXlsxHandler in fHandlers do
      if item is TPlacesHandler then
        item.Apply;
    fSheet.Store.Forget;
    formulas.Apply;
    fSheet.Store.Forget;
    Handler<TExtensionsHandler>.Apply;
  end;
  tables.Apply;
  if fMap.Count <> 0 then
    charts.Apply;
  for var sheet: TXlsxWalkSheet in fSheets do // edited as objects; other sheets' shared formulas may be plain now
    sheet.Store.Forget;
  fBook.ValueChanged;
  fBook.FormulaChanged;
end;

// the same for a sheet deleted; the local names plan last
function TXlsxRun.SheetGone: string;
begin
  var deleted: TSheetHandler := Handler<TSheetHandler>;
  var formulas: TFormulasHandler := Handler<TFormulasHandler>;
  var charts: TChartsHandler := Handler<TChartsHandler>;
  var names: TNamesHandler := Handler<TNamesHandler>;
  var extensions: TExtensionsHandler := Handler<TExtensionsHandler>;
  var tables: TTablesHandler := Handler<TTablesHandler>;
  var caches: TPivotCachesHandler := Handler<TPivotCachesHandler>;
  var localNames: TLocalNamesHandler := Handler<TLocalNamesHandler>;
  tables.Complete(fChange, fMap);
  Mapped;
  Result := Planned;
  if Result <> '' then
    Exit;
  names.Apply;
  localNames.Apply;
  formulas.ApplyRules;
  formulas.Apply;
  charts.Apply;
  tables.Apply;
  extensions.Apply;
  caches.Apply;
  deleted.Apply;
  fBook.ValueChanged;
  fBook.FormulaChanged;
  for var sheet: TXlsxWalkSheet in fSheets do
    if sheet <> fSheet then
      sheet.Store.Forget;
end;

function KnownKinds(const aKinds: array of TKnownKind): TArray<TKnownKind>;
begin
  SetLength(Result, Length(aKinds));
  for var i := 0 to High(aKinds) do
    Result[i] := aKinds[i];
end;

class function TXlsxRun.ShiftOrder: TArray<TXlsxHandlerClass>;
begin
  SetLength(Result, Length(cShift));
  for var i := 0 to High(cShift) do
    Result[i] := cShift[i];
end;

class function TXlsxRun.Elements: TArray<TKnownKind>;
begin
  Result := KnownKinds(cElements);
end;

class function TXlsxRun.Parts: TArray<TKnownKind>;
begin
  Result := KnownKinds(cParts);
end;

end.
