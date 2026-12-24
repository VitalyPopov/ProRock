unit ProRock.Calcite.Xlsx.Objects;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses ProRock.Calcite.Utility, ProRock.Calcite.Bands, ProRock.Calcite.Formulas, ProRock.Calcite.Places, ProRock.Calcite.Xlsx,
  ProRock.Calcite.Xlsx.Sheet, ProRock.Calcite.Xlsx.Walk;

type
  // whose formulas a feature lists: no sheet's, every sheet's (but a deleted one's), every other sheet's, the workbook's once
  TFormulaReach = (frNone, frSheets, frOthers, frBook);

  // the addresses of one of a worksheet's elements, and its formulas
  TXlsxPlaces = class(TPlaces)
  protected
    fBook: TXlsxBook;
    fStore: TXlsxSheet;
    fName: string; // the sheet's
    fTable: TXlsxTable; // whose addresses they are; Table nil: the sheet's own
    fSheetGone: boolean; // the change deletes the sheet
  public
    class function Reach: TFormulaReach; virtual;
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet); virtual;
    constructor CreateFor(aBook: TXlsxBook; aSheet: TXlsxWalkSheet; const aTable: TXlsxTable);
    // the features of its kind on the sheet: one, but for the tables
    class function All(aBook: TXlsxBook; aSheet: TXlsxWalkSheet): TArray<TXlsxPlaces>; virtual;
  end;

  TXlsxPlacesClass = class of TXlsxPlaces;

  // a worksheet's element or a relationship's type as the walk knows it; Handler nil: none there, or refused with Why
  TKnownKind = record
    Name: string;
    Handler: TXlsxHandlerClass;
    Why: string;
    Places: TXlsxPlacesClass; // whose addresses and formulas TPlacesHandler moves; the cells' formulas beside TCellsHandler
  end;

  // what a table's own operation says of its new column or row
  TTableInput = record
    ColumnName: string; // '': Excel's ColumnN
    TakesInsertRow: boolean; // the empty table's insert row is the first of the new ones
  end;

  // what Excel does with cells and what stands on them: moves their rows or columns, clears them, sorts their rows
  TCellsAct = (caMove, caClear, caSort);

  // the walk with its handlers: the orders they plan and apply in
  TXlsxRun = class(TXlsxWalk)
  private
    function Handler<T: TXlsxHandler>: T;
    // a run's handlers for aSheet and what it does; they live as long as it
    procedure Open(aSheet: TXlsxWalkSheet; const aKinds: array of TXlsxHandlerClass);
    function Shift(const aInput: TTableInput): string;
    function SheetGone(const aMap: TFormulaMap): string;
    function TablesGone(const aMap: TFormulaMap): string;
    // a run's end: every sheet but aGone finds its things anew, the workbook is told
    procedure Changed(aGone: TXlsxWalkSheet = nil);
    // of the features of aKind on aSheet: the topmost area over aArea, Top 0: none
    function Topmost(aSheet: TXlsxWalkSheet; aKind: TXlsxPlacesClass; const aArea: TArea): TArea;
  public
    // rows or columns of aSheet inserted or deleted: why when refused, nothing changed then
    function Run(aSheet: TXlsxWalkSheet; const aChange: TSheetChange): string; overload;
    // the same, aInput for the table that aChange joins
    function Run(aSheet: TXlsxWalkSheet; const aChange: TSheetChange; const aInput: TTableInput): string; overload;
    // the first thing in aArea that goes with its cells in aAct, as 'a note (B2)'; '' when nothing does
    function Standing(aSheet: TXlsxWalkSheet; const aArea: TArea; aAct: TCellsAct): string;
    // aSheet deleted; aSheets: the worksheets' names in order, its own among them. Why when refused, nothing changed then
    function DeleteSheet(aSheet: TXlsxWalkSheet; const aSheets: TArray<string>): string;
    // tables of aSheet deleted, nothing moved: a formula naming them gets #REF!; why when refused
    function DropTables(aSheet: TXlsxWalkSheet; const aTables: TArray<string>): string;
    // for the coverage test: the handlers in plan order, every element of CT_Worksheet, the relationship types
    class function ShiftOrder: TArray<TXlsxHandlerClass>;
    class function Elements: TArray<TKnownKind>;
    class function Parts: TArray<TKnownKind>;
  end;

// where a table's rows and columns stand
function TableParts(const aTable: TXlsxTable): TJoinedPart;

type
  // a formula in the text of an element kept as read: its characters from Start, and what they say
  TKeptFormula = record
    Start, Count: integer;
    Text: string;
    // aXml with aText in its place
    function Put(const aXml, aText: string): string;
  end;

// the f and sqref elements of an element kept as read, in their order; one whose text does not read as XML is left out
function KeptFormulas(const aXml: string): TArray<TKeptFormula>;

implementation

uses System.SysUtils, System.Classes, System.Generics.Collections, System.StrUtils, System.Math, System.TypInfo,
  System.Generics.Defaults, System.RegularExpressions, ProRock.Xmlite, ProRock.Office.Ooxml, ProRock.Xmlite.Schema.Ooxml.Sml,
  ProRock.Calcite.Aspects, ProRock.Calcite.Xlsx.Rows,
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

  // what the walk refuses a sheet for (cElements, cExtensions); an extension it does not know is kept or dropped
  TRefusedElementsHandler = class(TXlsxHandler)
  private
    fUnknown: TArray<integer>; // by index in ExtLst.Ext
    function PlanExtensions(aExtensions: ProRock.Xmlite.Schema.Ooxml.Sml.TExtensionCTList): string;
  public
    function Plan: string; override;
    procedure Apply; override;
  end;

  // the parts the workbook reaches, by their relationships' types (cParts): an unknown or refused one refuses the run
  TPartsHandler = class(TXlsxHandler)
  public
    function Plan: string; override;
  end;

  // the cells' formulas, plain, shared and arrays', each with its row's index in the sheet's list; a data table has no text
  TCellFormulaPlaces = class(TXlsxPlaces)
  private
    fPlain: TArray<boolean>; // by the row's index: every formula of it is listed and plain
    fShared: TObjectDictionary<cardinal, TList<TCellFormulaPlace>>; // the shared ones by their si
    procedure WriteOne(aFormula: TCellFormulaPlace);
    procedure WriteShared(aMembers: TList<TCellFormulaPlace>);
    procedure FoldSpill(aFormula: TCellFormulaPlace);
  protected
    procedure ListFormulas; override;
    procedure Looked; override;
    procedure TellFormulas; override;
    function Unread(aFormula: TFormulaPlace; const aWhy: string): string; override;
  public
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet); override;
    destructor Destroy; override;
    class function Reach: TFormulaReach; override;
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
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Unread(aFormula: TFormulaPlace; const aWhy: string): string; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
  public
    class function Reach: TFormulaReach; override;
  end;

  // grown by a row or column inserted right after them
  TValidationPlaces = class(TXlsxPlaces)
  protected
    procedure List; override;
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Unread(aFormula: TFormulaPlace; const aWhy: string): string; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  public
    class function Reach: TFormulaReach; override;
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

  // a sort's range and its conditions' ranges, the sheet's or a table's; gone with its range or its last condition
  TSortPlaces = class(TXlsxPlaces)
  private
    procedure AddRange(aItem: integer; const aAddress: string);
  protected
    // what holds it: the worksheet, the table
    function Owner(aEdit: boolean): TXmlite;
    function HasSort: boolean; virtual;
    function Sort(aEdit: boolean): TSortStateCT; virtual;
    procedure DropSort; virtual;
    procedure List; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  end;

  // the sheet's or a table's autofilter with its columns and its own sort; the sheet's goes with its header row, its hidden name too
  TFilterPlaces = class(TSortPlaces)
  private
    function Filter(aEdit: boolean): TAutoFilterCT;
    // aRows: those it filters, now
    procedure MoveColumns(aPlace: TPlace; const aRows: TArea);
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

  // one of the sheet's tables: its part, the cells it writes
  TTablePlaces = class(TXlsxPlaces)
  private
    fPlace: TTablePlace; // nil: gone
    fInput: TTableInput; // empty for a table the change does not join
    procedure MoveColumns;
    function QueryOf(aEdit: boolean; out aQuery: TQueryTableE): boolean;
    procedure MoveQueryFields;
    procedure DropTotals;
  protected
    procedure List; override;
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Unread(aFormula: TFormulaPlace; const aWhy: string): string; override;
    function GoneNames(aPlace: TPlace): TArray<string>; override;
    function Refusal(aPlace: TPlace): string; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  public
    class function Reach: TFormulaReach; override;
    class function All(aBook: TXlsxBook; aSheet: TXlsxWalkSheet): TArray<TXlsxPlaces>; override;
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

  // what holds formulas in elements kept as read (XmlUnknown), each by where it stands in the element's text; no addresses of its own
  TKeptPlaces = class(TXlsxPlaces)
  private type
    // where a formula is: in Owner's own property (Index -1) or in its XmlUnknown[Index]
    TSite = record
      Part: string;
      Owner: TXmlite;
      Index: integer;
      Kept: TKeptFormula;
    end;
  private
    fSites: TList<TSite>;
    procedure AddKept(const aPart: string; aOwner: TXmlite);
    procedure WriteKept(const aSite: TSite; const aText: string);
  public
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet); override;
    destructor Destroy; override;
  end;

  // the other sheets' extensions (extLst); the changed sheet's are refused or kept as they are: TRefusedElementsHandler
  TExtensionPlaces = class(TKeptPlaces)
  protected
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Unread(aFormula: TFormulaPlace; const aWhy: string): string; override;
  public
    class function Reach: TFormulaReach; override;
  end;

  // every chart's references to cells, on every sheet's and chart sheet's drawings (but a deleted sheet's), their cached points
  TChartPlaces = class(TKeptPlaces)
  private
    function ChartParts(aCharts: TList<string>): string;
    procedure ListChart(const aPart: string);
  protected
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Unread(aFormula: TFormulaPlace; const aWhy: string): string; override;
  public
    class function Reach: TFormulaReach; override;
  end;

  // the defined names, print areas and titles too; a sheet deleted: its local ones go, but one a formula names is the workbook's now
  TNamePlaces = class(TXlsxPlaces)
  private
    fKept: TArray<TDefinedNameCT>; // the sheet's local ones that become the workbook's
    function Names(aEdit: boolean): TDefinedNameCTList;
    procedure DropLocal;
  protected
    procedure ListFormulas; override;
    procedure AllLooked(const aBookNames: TArray<string>); override;
    procedure TellFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Unread(aFormula: TFormulaPlace; const aWhy: string): string; override;
  end;

  // what goes through ProRock.Calcite.Places: the lines of cElements and cParts with its class, the names
  TPlacesHandler = class(TXlsxHandler)
  private
    fRun: TPlacesRun;
    // the formulas alone of aSheet's features of the kind
    procedure AddFormulas(aKind: TXlsxPlacesClass; aSheet: TXlsxWalkSheet);
    // the workbook's own; TRAP: after every sheet's, a part a faulty file names as a chart too is read as the sheet it is
    procedure AddBooks(aSheetGone: boolean = False);
    procedure AddNames(aSheetGone: boolean = False);
  public
    destructor Destroy; override;
    // lists them, before the plan; the change as it will be made (a table keeps a row)
    function Start(const aChange: TSheetChange; const aInput: TTableInput): TSheetChange;
    // the same for the sheet or its tables gone: the formulas alone
    procedure StartGone(const aMap: TFormulaMap);
    function Plan: string; override;
    procedure Apply; override;
    // where the sheet's rows and columns stand, after Start
    function Lines: TSheetMap;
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
    (Name: 'SheetData'; Handler: TCellsHandler; Why: ''; Places: TCellFormulaPlaces),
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
    (Name: 'TableParts'; Handler: TPlacesHandler; Why: ''; Places: TTablePlaces),
    (Name: 'ExtLst'; Handler: TPlacesHandler; Why: ''; Places: TExtensionPlaces));

  // the relationship types from the workbook down; a type not here refuses
  cParts: array[0 .. 63] of TKnownKind = (
    (Name: 'worksheet'; Handler: TCellsHandler; Why: ''),
    (Name: 'chartsheet'; Handler: TPlacesHandler; Why: ''; Places: TChartPlaces),
    (Name: 'sharedStrings'; Handler: nil; Why: ''),
    (Name: 'styles'; Handler: nil; Why: ''),
    (Name: 'theme'; Handler: nil; Why: ''),
    (Name: 'themeOverride'; Handler: nil; Why: ''),
    (Name: 'calcChain'; Handler: nil; Why: ''), // the book drops it with any formula changed
    (Name: 'sheetMetadata'; Handler: nil; Why: ''),
    (Name: 'connections'; Handler: nil; Why: ''),
    (Name: 'queryTable'; Handler: TPlacesHandler; Why: ''),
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
    (Name: 'pivotTable'; Handler: TPlacesHandler; Why: ''; Places: TPivotPlaces),
    (Name: 'pivotCacheDefinition'; Handler: TPlacesHandler; Why: ''; Places: TPivotSourcePlaces),
    (Name: 'table'; Handler: TPlacesHandler; Why: ''; Places: TTablePlaces), // after the pivots: they refuse first, as in Excel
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
    (Name: 'chart'; Handler: TPlacesHandler; Why: ''; Places: TChartPlaces),
    (Name: 'chartEx'; Handler: TPlacesHandler; Why: ''; Places: TChartPlaces),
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
  cShift: array[0 .. 3] of TXlsxHandlerClass = (TCellsHandler, TPlacesHandler, TRefusedElementsHandler, TPartsHandler);
  cDeleteSheet: array[0 .. 2] of TXlsxHandlerClass = (TSheetHandler, TPartsHandler, TPlacesHandler);
  cDropTables: array[0 .. 0] of TXlsxHandlerClass = (TPlacesHandler);

type
  // an extension's URI as the walk knows it: Why - refused, '' - it names no cells
  TKnownExtension = record
    Uri, Why: string;
  end;

const
  cExtensions: array[0 .. 5] of TKnownExtension = (
    (Uri: '{78C0D931-6437-407d-A8EE-F0AAD7539E65}'; Why: 'Excel 2010''s conditional formats (data bars, icon sets)'),
    (Uri: '{CCE6A557-97BC-4b89-ADB6-D9C93CAAB3DF}'; Why: 'Excel 2010''s data validation (lists from other sheets)'),
    (Uri: '{05C60535-1F16-4fd2-B633-F4F36F0B64E0}'; Why: 'sparklines'),
    (Uri: '{A8765BA9-456A-4dab-B4F3-ACF838C121DE}'; Why: ''), // slicers
    (Uri: '{3A4CF648-6AED-40f4-86FF-DC5316D8AED3}'; Why: ''), // tables' slicers
    (Uri: '{7E03D99C-DC04-49d9-9315-930204A7B6E9}'; Why: '')); // timelines

type
  TThing = record
    Places: TXlsxPlacesClass;
    Name: string;
    Acts: set of TCellsAct;
  end;

const
  // the features that go with the cells they stand on, in the order they are named
  cThings: array[0 .. 6] of TThing = (
    (Places: TTablePlaces; Name: 'a table'; Acts: [TCellsAct.caMove]),
    (Places: TPivotPlaces; Name: 'a pivot table'; Acts: [TCellsAct.caMove]),
    (Places: TMergePlaces; Name: 'a merged area'; Acts: [TCellsAct.caMove]),
    (Places: TLinkPlaces; Name: 'a hyperlink'; Acts: [TCellsAct.caMove, TCellsAct.caClear, TCellsAct.caSort]),
    (Places: TFormattingPlaces; Name: 'a conditional format'; Acts: [TCellsAct.caMove, TCellsAct.caClear]),
    (Places: TCommentPlaces; Name: 'a note'; Acts: [TCellsAct.caMove, TCellsAct.caClear, TCellsAct.caSort]),
    (Places: TValidationPlaces; Name: 'a validation'; Acts: [TCellsAct.caMove]));

function TableParts(const aTable: TXlsxTable): TJoinedPart;
begin
  Result.Top := aTable.Area.Top;
  Result.DataTop := aTable.DataTop;
  Result.DataBottom := aTable.DataBottom;
  Result.Bottom := aTable.Area.Bottom;
  Result.Left := aTable.Area.Left;
  Result.Right := aTable.Area.Right;
end;

// the calculated columns' formulas into rows aFirst..aLast of the table's data rows aBody
procedure FillTableRows(aStore: TXlsxSheet; const aTable: TXlsxTable; const aBody: TArea; aFirst, aLast: integer);
begin
  var columns: TTableColumnCTList := aTable.Table.TableColumns.TableColumn;
  for var index: integer := 0 to columns.Count - 1 do
    if columns[index].IsPresent('CalculatedColumnFormula') and not columns[index].CalculatedColumnFormula.&Array then
    begin
      var text: string := DecodeText(columns[index].CalculatedColumnFormula.XmlValue);
      for var row: integer := aFirst to aLast do
      begin
        var filled, why: string;
        if FillFormula(text, row - aBody.Top, 0, filled, why) then
          aStore.PutFormula(row, aBody.Left + index, filled);
      end;
    end;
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

constructor TXlsxPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet);
begin
  inherited Create;
  fBook := aBook;
  fStore := aSheet.Store;
  fName := aSheet.Name;
end;

constructor TXlsxPlaces.CreateFor(aBook: TXlsxBook; aSheet: TXlsxWalkSheet; const aTable: TXlsxTable);
begin
  Create(aBook, aSheet);
  fTable := aTable;
end;

class function TXlsxPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frNone;
end;

class function TXlsxPlaces.All(aBook: TXlsxBook; aSheet: TXlsxWalkSheet): TArray<TXlsxPlaces>;
begin
  Result := [Create(aBook, aSheet)];
end;

// aWhere: the cell, or the address of what it is a rule of
function UnreadAt(const aSheet, aWhere, aWhy: string): string;
begin
  Result := Format('the formula of %s!%s does not read: %s', [aSheet, aWhere, aWhy]);
end;

constructor TCellFormulaPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet);
begin
  inherited;
  fShared := TObjectDictionary<cardinal, TList<TCellFormulaPlace>>.Create([doOwnsValues]);
end;

destructor TCellFormulaPlaces.Destroy;
begin
  fShared.Free;
  inherited;
end;

class function TCellFormulaPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frSheets;
end;

procedure TCellFormulaPlaces.ListFormulas;
begin
  var rows: TXlsxRows := fStore.RowList(False);
  SetLength(fPlain, rows.Count);
  for var index: integer := 0 to rows.Count - 1 do
  begin
    if not rows.MayHoldFormula(index) or TablesStay and rows.NoCell(index) then
      Continue;
    var plain: boolean := True;
    for var cell: TCellCT in rows.Row(index).C do
      if cell.IsPresent('F') then
      begin
        var row: integer := rows.Number(index);
        var column: integer := TUtility.ColumnOf(cell.R);
        var text: string := '';
        if (cell.F.T <> stcftDataTable) and fStore.FormulaText(row, column, text) then
          AddCellFormula(cell, index, text, row, column, cell.F.Ref);
        plain := plain and (cell.F.T = stcftNormal);
      end;
    fPlain[index] := plain;
  end;
end;

// a row found to name no cell is passed by from then on
procedure TCellFormulaPlaces.Looked;
begin
  for var formula: TFormulaPlace in Formulas do
  begin
    if formula.NamesCell then
      fPlain[formula.Item] := False;
    var cell: TCellCT := TCellCT(formula.Owner);
    if cell.F.T <> stcftShared then
      Continue;
    var members: TList<TCellFormulaPlace>;
    if not fShared.TryGetValue(cell.F.Si, members) then
    begin
      members := TList<TCellFormulaPlace>.Create;
      fShared.Add(cell.F.Si, members);
    end;
    members.Add(TCellFormulaPlace(formula));
  end;
  var rows: TXlsxRows := fStore.RowList(False);
  for var index: integer := 0 to High(fPlain) do
    if fPlain[index] then
      rows.FoundNoCell(index);
end;

function TCellFormulaPlaces.Unread(aFormula: TFormulaPlace; const aWhy: string): string;
begin
  Result := UnreadAt(fName, TCellFormulaPlace(aFormula).Cell, aWhy);
end;

// a formula of its own; a dynamic array is spilled again from its cell, as large as before
procedure TCellFormulaPlaces.WriteOne(aFormula: TCellFormulaPlace);
begin
  if aFormula.IsGone or not aFormula.Changed then
    Exit;
  var cell: TCellCT := TCellCT(aFormula.Owner);
  if cell.F.T = stcftShared then
    Exit;
  fStore.Objects(True);
  if aFormula.Now <> aFormula.Was then
    cell.F.XmlValue := EncodeText(aFormula.Now);
  var before, area: TArea;
  if (cell.F.T <> stcftArray) or not TArea.TryParse(aFormula.Ref, before) then
    Exit;
  if (cell.Cm > 0) and fBook.IsDynamicArray(cell.Cm) then
    area := TArea.Make(aFormula.Row, aFormula.Column, aFormula.Row + before.Bottom - before.Top,
      aFormula.Column + before.Right - before.Left)
  else if not aFormula.AreaNow(area) then
    Exit;
  cell.F.Ref := area.CellsAddress;
end;

// a shared formula's cells: as one while it can stay shared, else a formula each
procedure TCellFormulaPlaces.WriteShared(aMembers: TList<TCellFormulaPlace>);
begin
  var changed: boolean := False;
  var first: TCellFormulaPlace := nil;
  var area: TArea := Default(TArea);
  for var member: TCellFormulaPlace in aMembers do
  begin
    changed := changed or member.Changed;
    if member.Ref <> '' then // the area is told by a cell gone too
      member.AreaNow(area);
    if (first = nil) and not member.IsGone then
      first := member;
  end;
  if not changed or (first = nil) then
    Exit;
  fStore.Objects(True);
  var shared: boolean := (area.Top > 0) and not first.Now.Contains('#REF!');
  for var member: TCellFormulaPlace in aMembers do
  begin
    var filled, why: string;
    shared := shared and (member.IsGone or FillFormula(first.Now, member.Row - first.Row, member.Column - first.Column, filled, why) and
      (filled = member.Now));
  end;
  for var member: TCellFormulaPlace in aMembers do
  begin
    if member.IsGone then
      Continue;
    var formula: TCellFormulaCT := TCellCT(member.Owner).F;
    formula.Clear('Ref');
    formula.XmlValue := '';
    if shared and (member <> first) then
      Continue;
    formula.XmlValue := EncodeText(member.Now);
    if shared then
    begin
      var rows: TXlsxRows := fStore.RowList(False);
      var at: integer;
      if rows.Find(first.Row, at) then
        rows.FormulaAdded(at, True); // the group's first cell may be another row's now
      formula.Ref := area.CellsAddress;
      Continue;
    end;
    formula.Clear('T');
    formula.Clear('Si');
  end;
end;

// a dynamic array whose formula now names #REF!: its spill folded into its cell
procedure TCellFormulaPlaces.FoldSpill(aFormula: TCellFormulaPlace);
begin
  if aFormula.IsGone or (aFormula.Now = aFormula.Was) or not aFormula.Now.Contains('#REF!') then
    Exit;
  var cell: TCellCT := TCellCT(aFormula.Owner);
  var area: TArea;
  if (cell.F.T <> stcftArray) or (cell.Cm = 0) or not fBook.IsDynamicArray(cell.Cm) or not TArea.TryParse(cell.F.Ref, area) then
    Exit;
  for var row: TRowCT in fStore.RowEntries(area.Top, area.Bottom) do
    for var index: integer := row.C.Count - 1 downto 0 do
    begin
      var spilled: TCellCT := row.C[index];
      var column: integer := TUtility.ColumnOf(spilled.R);
      if (spilled = cell) or (column < area.Left) or (column > area.Right) then
        Continue;
      fStore.RemoveValue(spilled);
      if IsBare(spilled, ['S', 'Ph', 'ExtLst']) then
        row.Remove(spilled);
    end;
  cell.F.Ref := TUtility.CellName(aFormula.Row, aFormula.Column);
  if not TRegEx.IsMatch(aFormula.Now, '^(?:(?:''(?:[^'']|'''')*''|[^''!]+)!)?#REF!$') then
    Exit;
  cell.T := stctE;
  cell.V := '#REF!';
end;

procedure TCellFormulaPlaces.TellFormulas;
begin
  if Formulas.Count = 0 then
    Exit;
  for var formula: TFormulaPlace in Formulas do
    WriteOne(TCellFormulaPlace(formula));
  for var members: TList<TCellFormulaPlace> in fShared.Values do
    WriteShared(members);
  for var formula: TFormulaPlace in Formulas do // after every area is written
    FoldSpill(TCellFormulaPlace(formula));
  fStore.Forget;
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

procedure TFormattingPlaces.ListFormulas;
begin
  for var formatting: TConditionalFormattingCT in fStore.Objects(False).ConditionalFormatting do
    for var rule: TCfRuleCT in formatting.CfRule do
      for var number: integer := 0 to rule.Formula.Count - 1 do
        AddFormula(rule, number, DecodeText(rule.Formula[number]));
end;

class function TFormattingPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frSheets;
end;

procedure TFormattingPlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  fStore.Objects(True);
  TCfRuleCT(aFormula.Owner).Formula[aFormula.Item] := EncodeText(aFormula.Now);
end;

function TFormattingPlaces.Unread(aFormula: TFormulaPlace; const aWhy: string): string;
begin
  Result := '';
  for var formatting: TConditionalFormattingCT in fStore.Objects(False).ConditionalFormatting do
    if formatting.CfRule.Contains(TCfRuleCT(aFormula.Owner)) then
      Result := UnreadAt(fName, formatting.Sqref, aWhy);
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

procedure TValidationPlaces.ListFormulas;
begin
  for var validation: TDataValidationCT in fStore.Objects(False).DataValidations.DataValidation do
  begin
    AddFormula(validation, 1, DecodeText(validation.Formula1));
    AddFormula(validation, 2, DecodeText(validation.Formula2));
  end;
end;

class function TValidationPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frSheets;
end;

procedure TValidationPlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  fStore.Objects(True);
  if aFormula.Item = 1 then
    TDataValidationCT(aFormula.Owner).Formula1 := EncodeText(aFormula.Now)
  else
    TDataValidationCT(aFormula.Owner).Formula2 := EncodeText(aFormula.Now);
end;

function TValidationPlaces.Unread(aFormula: TFormulaPlace; const aWhy: string): string;
begin
  Result := UnreadAt(fName, TDataValidationCT(aFormula.Owner).Sqref, aWhy);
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

function TSortPlaces.Owner(aEdit: boolean): TXmlite;
begin
  Result := fTable.Table;
  if Result = nil then
    Result := fStore.Objects(aEdit)
  else if aEdit then
    fBook.Package.EditPart<TTableE>(fTable.Part);
end;

function TSortPlaces.HasSort: boolean;
begin
  Result := Owner(False).IsPresent('SortState');
end;

function TSortPlaces.Sort(aEdit: boolean): TSortStateCT;
begin
  var holder: TXmlite := Owner(aEdit);
  if holder is TTableE then
    Result := TTableE(holder).SortState
  else
    Result := TWorksheetE(holder).SortState;
end;

procedure TSortPlaces.DropSort;
begin
  Owner(True).Clear('SortState');
end;

procedure TSortPlaces.AddRange(aItem: integer; const aAddress: string);
begin
  if fTable.Table = nil then
    Add(aItem, aAddress, TAreaRule.arMerged)
  else
    AddInTable(aItem, aAddress, TableParts(fTable), aItem = cSortRange);
end;

procedure TSortPlaces.List;
begin
  var state: TSortStateCT := Sort(False);
  AddRange(cSortRange, state.Ref);
  for var index: integer := 0 to state.SortCondition.Count - 1 do
    AddRange(cSortRange + 1 + index, state.SortCondition[index].Ref);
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

function TFilterPlaces.Filter(aEdit: boolean): TAutoFilterCT;
begin
  var holder: TXmlite := Owner(aEdit);
  if holder is TTableE then
    Result := TTableE(holder).AutoFilter
  else
    Result := TWorksheetE(holder).AutoFilter;
end;

function TFilterPlaces.HasSort: boolean;
begin
  Result := Owner(False).IsPresent('AutoFilter') and Filter(False).IsPresent('SortState');
end;

function TFilterPlaces.Sort(aEdit: boolean): TSortStateCT;
begin
  Result := Filter(aEdit).SortState;
end;

procedure TFilterPlaces.DropSort;
begin
  Filter(True).Clear('SortState');
end;

procedure TFilterPlaces.List;
begin
  // TRAP: listed first, so told after its sort
  var area: TArea;
  if fTable.Table <> nil then
    AddTable(cFilterArea, TableParts(fTable))
  else if TArea.TryParse(Filter(False).Ref, area) then
    AddWithLines(cFilterArea, area, TAreaRule.arMerged)
  else
    Exit;
  if HasSort then
    inherited;
end;

function TFilterPlaces.Refusal(aPlace: TPlace): string;
begin
  Result := '';
  var columns: TFilterColumnCTList := Filter(False).FilterColumn;
  if (aPlace.Item <> cFilterArea) or (columns.Count = 0) then
    Exit;
  var kind: string := 'list';
  var name: string := aPlace.Was.CellsAddress;
  if fTable.Table <> nil then
  begin
    kind := 'table';
    name := fTable.Table.Name;
  end;
  if aPlace.RowsCut then
    Exit(Format(cRowsThroughFilter, [kind, name]));
  var left: integer := 0;
  for var column: TFilterColumnCT in columns do
    if aPlace.ColumnNow(column.ColId) >= 0 then
      Inc(left);
  if (left > 0) and (left < columns.Count) then
    Result := Format(cFilterColumnGone, [kind, name]);
end;

// the rows the filter hid are shown when its last filtered column goes
procedure TFilterPlaces.MoveColumns(aPlace: TPlace; const aRows: TArea);
begin
  var columns: TFilterColumnCTList := Filter(True).FilterColumn;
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
    fStore.ShowRows(aRows.Top, aRows.Bottom);
end;

procedure TFilterPlaces.Moved(aPlace: TPlace);
begin
  if aPlace.Item <> cFilterArea then
    inherited
  else if aPlace.RowNow(0) < 0 then
    Gone(aPlace)
  else
  begin
    var area: TArea := aPlace.Now;
    var rows: TArea := area;
    Inc(rows.Top);
    if aPlace is TTablePlace then
    begin
      rows := TTablePlace(aPlace).Body;
      area.Bottom := rows.Bottom; // not over the totals row
    end;
    Filter(True).Ref := area.CellsAddress;
    MoveColumns(aPlace, rows);
  end;
end;

procedure TFilterPlaces.Gone(aPlace: TPlace);
begin
  if aPlace.Item <> cFilterArea then
    inherited
  else if fTable.Table = nil then // a table's goes with it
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

class function TTablePlaces.All(aBook: TXlsxBook; aSheet: TXlsxWalkSheet): TArray<TXlsxPlaces>;
begin
  Result := nil;
  for var table: TXlsxTable in aSheet.Store.Tables do
  begin
    Result := Result + [CreateFor(aBook, aSheet, table)]; // TRAP: before its filter and sort: it refuses first, is written last
    if table.Reads and table.Table.IsPresent('AutoFilter') then
      Result := Result + [TFilterPlaces.CreateFor(aBook, aSheet, table)];
    if table.Reads and table.Table.IsPresent('SortState') then
      Result := Result + [TSortPlaces.CreateFor(aBook, aSheet, table)];
  end;
end;

procedure TTablePlaces.List;
begin
  if fTable.Reads then
    AddTable(0, TableParts(fTable))
  else
    Refuse(Format('a table that does not read (%s)', [fTable.Part]));
end;

procedure TTablePlaces.ListFormulas;
begin
  if fTable.Table <> nil then
    for var column: TTableColumnCT in fTable.Table.TableColumns.TableColumn do
    begin
      if column.IsPresent('CalculatedColumnFormula') then
        AddFormula(column.CalculatedColumnFormula, 0, DecodeText(column.CalculatedColumnFormula.XmlValue));
      if column.IsPresent('TotalsRowFormula') then
        AddFormula(column.TotalsRowFormula, 0, DecodeText(column.TotalsRowFormula.XmlValue));
    end;
end;

class function TTablePlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frSheets;
end;

procedure TTablePlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  fBook.Package.EditPart<TTableE>(fTable.Part);
  TTableFormulaCT(aFormula.Owner).XmlValue := EncodeText(aFormula.Now);
end;

function TTablePlaces.Unread(aFormula: TFormulaPlace; const aWhy: string): string;
begin
  Result := Format('a formula of the table %s does not read: %s', [fTable.Part, aWhy]);
end;

// the table, or its columns that go: Sales, Sales[Q1]
function TTablePlaces.GoneNames(aPlace: TPlace): TArray<string>;
begin
  Result := nil;
  if aPlace.IsGone then
    Result := [fTable.Name]
  else
    for var index: integer := 0 to fTable.ColumnCount - 1 do
      if aPlace.ColumnNow(index) < 0 then
        Result := Result + [fTable.Name + '[' + fTable.ColumnName(index) + ']'];
end;

function TTablePlaces.Refusal(aPlace: TPlace): string;
begin
  Result := '';
  if aPlace.Stays then
    Exit;
  var table: TTableE := fTable.Table;
  var query: TQueryTableE;
  if table.TableType = stttXml then
    Result := Format('a table from an XML map (%s, %s), which Calcite does not move yet', [table.Name, aPlace.Was.CellsAddress])
  else if (table.TableType = stttQueryTable) and not QueryOf(False, query) then
    Result := Format('a table''s query that does not read (%s)', [table.Name])
  else if TTablePlace(aPlace).HeaderGone then
    Result := Format('the header row of a table (%s, %s): Excel deletes it only with the whole table', [table.Name,
      aPlace.Was.CellsAddress]);
end;

// the part alone; the cells wait for Written
procedure TTablePlaces.Moved(aPlace: TPlace);
begin
  fPlace := TTablePlace(aPlace);
  var table: TTableE := fBook.Package.EditPart<TTableE>(fTable.Part);
  table.Ref := fPlace.Address;
  if not fPlace.ByRows then
  begin
    MoveColumns;
    if table.TableType = stttQueryTable then
      MoveQueryFields;
    Exit;
  end;
  if fPlace.Joined = TTablePart.tpTotals then
  begin
    if fPlace.TotalsGone then
      table.Clear(@table.TotalsRowCount)
    else
    begin
      table.TotalsRowCount := 1;
      table.SetPresent(@table.TotalsRowCount);
    end;
    table.Clear(@table.TotalsRowShown);
  end
  else if fPlace.TotalsGone then
    DropTotals
  else if fPlace.Grown or fInput.TakesInsertRow then
    table.Clear(@table.InsertRow);
  if fPlace.Emptied then
  begin
    table.InsertRow := True;
    table.SetPresent(@table.InsertRow);
  end;
end;

procedure TTablePlaces.Gone(aPlace: TPlace);
begin
  fPlace := nil;
end;

// the columns deleted, or the new ones by the operation's name or Excel's: the first ColumnN the table does not have
procedure TTablePlaces.MoveColumns;
begin
  var columns: TTableColumnCTList := fTable.Table.TableColumns.TableColumn;
  for var index: integer := columns.Count - 1 downto 0 do
    if fPlace.ColumnNow(index) < 0 then
      columns.Delete(index);
  if fPlace.Grown then
  begin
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
      for var index: integer := fPlace.Added.Left to fPlace.Added.Right do
      begin
        while names.IndexOf('Column' + IntToStr(number)) >= 0 do
          Inc(number);
        var column: TTableColumnCT := TTableColumnCT.Create;
        Inc(id);
        column.Id := id;
        column.Name := 'Column' + IntToStr(number);
        if fInput.ColumnName <> '' then
          column.Name := EncodeText(fInput.ColumnName);
        names.Add(column.Name);
        columns.Insert(index - fPlace.Now.Left, column);
      end;
    finally
      names.Free;
    end;
  end;
  fTable.Table.TableColumns.Count := columns.Count;
end;

// the query part of a table from a query, nil when it has none; False when one is linked but does not read
function TTablePlaces.QueryOf(aEdit: boolean; out aQuery: TQueryTableE): boolean;
begin
  aQuery := nil;
  var package: TPackageOoxml := fBook.Package;
  for var relationship: TRelationshipOoxml in package.Relationships(fTable.Part, cQueryTable) do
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
procedure TTablePlaces.MoveQueryFields;
begin
  var query: TQueryTableE;
  if not QueryOf(True, query) or (query = nil) or not query.IsPresent('QueryTableRefresh') then
    Exit;
  var refresh: TQueryTableRefreshCT := query.QueryTableRefresh;
  var fields: TQueryTableFieldCTList := refresh.QueryTableFields.QueryTableField;
  var columns: TTableColumnCTList := fTable.Table.TableColumns.TableColumn;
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
procedure TTablePlaces.DropTotals;
begin
  var table: TTableE := fTable.Table;
  table.Clear(@table.TotalsRowCount);
  table.TotalsRowShown := False;
  table.SetPresent(@table.TotalsRowShown);
  for var column: TTableColumnCT in table.TableColumns.TableColumn do
  begin
    column.Clear(@column.TotalsRowFunction);
    column.Clear(@column.TotalsRowLabel);
    column.Clear('TotalsRowFormula');
  end;
end;

// the new columns' headers, the new rows' formulas; the row a delete kept is emptied: Excel's insert row
procedure TTablePlaces.Written;
begin
  if fPlace = nil then
  begin
    fStore.RemoveTable(fTable);
    Exit;
  end;
  var table: TTableE := fTable.Table;
  var body: TArea := fPlace.Body;
  if fInput.TakesInsertRow then
    FillTableRows(fStore, fTable, body, body.Top, fPlace.Added.Bottom)
  else if fPlace.Grown and fPlace.ByRows then
    FillTableRows(fStore, fTable, body, Max(fPlace.Added.Top, body.Top), Min(fPlace.Added.Bottom, body.Bottom))
  else if fPlace.Grown and (table.HeaderRowCount > 0) then
    for var column: integer := fPlace.Added.Left to fPlace.Added.Right do
      fStore.PutText(fPlace.Now.Top, column, DecodeText(string(table.TableColumns.TableColumn[column - fPlace.Now.Left].Name)), True);
  if not fPlace.Emptied then
    Exit;
  for var row: TRowCT in fStore.RowEntries(body.Top, body.Top) do
    for var cell: TCellCT in row.C do
      if (TUtility.ColumnOf(cell.R) >= body.Left) and (TUtility.ColumnOf(cell.R) <= body.Right) then
        fStore.RemoveValue(cell);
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

// at '<': to the next start tag and past it; aName: an element with content, '' for an empty one; False: no more
function NextStartTag(var aCursor: PChar; aFinish: PChar; out aName: string): boolean;
begin
  Result := False;
  while TReaderXmlite.MoveToChar(aCursor, '<') do
    if (aCursor[1] = '!') or (aCursor[1] = '?') then
    begin
      if not TReaderXmlite.PassMarkup(aCursor) then
        Exit;
    end
    else if aCursor[1] = '/' then
      Inc(aCursor)
    else
    begin
      Inc(aCursor);
      var start: PChar := aCursor;
      while (aCursor^ > ' ') and (aCursor^ <> '/') and (aCursor^ <> '>') do
        Inc(aCursor);
      SetString(aName, start, aCursor - start);
      var attribute: TXmlAttribute;
      while TReaderXmlite.NextAttribute(aCursor, aFinish, attribute) do
        ;
      if aCursor = nil then
        Exit;
      if aCursor^ = '/' then
        aName := '';
      Inc(aCursor);
      Exit(True);
    end;
end;

function TKeptFormula.Put(const aXml, aText: string): string;
begin
  Result := aXml.Substring(0, Start) + TWriterXmlite.EscapeText(aText) + aXml.Substring(Start + Count);
end;

function KeptFormulas(const aXml: string): TArray<TKeptFormula>;
begin
  Result := nil;
  var cursor: PChar := PChar(aXml);
  var finish: PChar := cursor + aXml.Length;
  var name: string;
  while NextStartTag(cursor, finish, name) do
  begin
    if not MatchStr(name.Substring(name.IndexOf(':') + 1), ['f', 'sqref']) then
      Continue;
    var start: PChar := cursor;
    while TReaderXmlite.MoveToChar(cursor, '<') and ((cursor[1] = '!') or (cursor[1] = '?')) and
      TReaderXmlite.PassMarkup(cursor) do
      ;
    if (cursor^ <> '<') or (cursor[1] <> '/') then
      Continue; // not text alone
    var kept: TKeptFormula;
    kept.Start := start - PChar(aXml);
    kept.Count := cursor - start;
    if TReaderXmlite.UnescapeText(aXml.Substring(kept.Start, kept.Count), kept.Text) then
      Result := Result + [kept];
  end;
end;

constructor TKeptPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxWalkSheet);
begin
  inherited;
  fSites := TList<TSite>.Create;
end;

destructor TKeptPlaces.Destroy;
begin
  fSites.Free;
  inherited;
end;

procedure TKeptPlaces.AddKept(const aPart: string; aOwner: TXmlite);
begin
  var site: TSite;
  site.Part := aPart;
  site.Owner := aOwner;
  for var index: integer := 0 to aOwner.XmlUnknown.Count - 1 do
    for var kept: TKeptFormula in KeptFormulas(aOwner.XmlUnknown[index].Xml) do
    begin
      site.Index := index;
      site.Kept := kept;
      AddFormula(aOwner, fSites.Add(site), kept.Text);
    end;
end;

// TRAP: the later formulas of an element are written first, so where the others start still holds
procedure TKeptPlaces.WriteKept(const aSite: TSite; const aText: string);
begin
  var element: TXmliteUnknown := aSite.Owner.XmlUnknown[aSite.Index];
  element.Xml := aSite.Kept.Put(element.Xml, aText);
  aSite.Owner.XmlUnknown[aSite.Index] := element;
end;

class function TExtensionPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frOthers;
end;

procedure TExtensionPlaces.ListFormulas;
begin
  for var extension: ProRock.Xmlite.Schema.Ooxml.Sml.TExtensionCT in fStore.Objects(False).ExtLst.Ext do
    AddKept('', extension);
end;

procedure TExtensionPlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  fStore.Objects(True);
  WriteKept(fSites[aFormula.Item], aFormula.Now);
end;

function TExtensionPlaces.Unread(aFormula: TFormulaPlace; const aWhy: string): string;
begin
  Result := Format('a formula of %s''s extensions does not read: %s (%s)', [fName, aWhy, aFormula.Was]);
end;

class function TChartPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frBook;
end;

// the charts of every sheet's and chart sheet's drawings (but a deleted sheet's), in aCharts: why one cannot move, '' else
function TChartPlaces.ChartParts(aCharts: TList<string>): string;
begin
  Result := '';
  var package: TPackageOoxml := fBook.Package;
  var drawings: TList<string> := TList<string>.Create;
  try
    for var owner: TRelationshipOoxml in package.Relationships(fBook.WorkbookPart) do
      if (owner.&Type.EndsWith(cWorksheet) or owner.&Type.EndsWith(cChartsheet)) and (owner.Part <> '') and
        not (fSheetGone and (owner.Part = fStore.Part)) then
        for var relationship: TRelationshipOoxml in package.Relationships(owner.Part) do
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
  end;
end;

procedure TChartPlaces.ListChart(const aPart: string);
begin
  var chart: TChartSpaceE := fBook.Package.Part<TChartSpaceE>(aPart);
  if chart = nil then
  begin
    Refuse(Format('a chart that does not read (%s)', [aPart]));
    Exit;
  end;
  var found: TList<TXmlite> := TList<TXmlite>.Create;
  var seen: TDictionary<TBasite, boolean> := TDictionary<TBasite, boolean>.Create;
  try
    ChartReferences(chart, found, seen);
    for var reference: TXmlite in found do
      if reference is TExtensionCT then
        AddKept(aPart, reference)
      else
      begin
        var site: TSite := Default(TSite);
        site.Part := aPart;
        site.Owner := reference;
        site.Index := -1;
        AddFormula(reference, fSites.Add(site), ChartFormula(reference));
      end;
  finally
    seen.Free;
    found.Free;
  end;
end;

procedure TChartPlaces.ListFormulas;
begin
  var charts: TList<string> := TList<string>.Create;
  try
    var why: string := ChartParts(charts);
    if why <> '' then
      Refuse(why)
    else
      for var part: string in charts do
        ListChart(part);
  finally
    charts.Free;
  end;
end;

// its cached points follow their cells
procedure TChartPlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  var site: TSite := fSites[aFormula.Item];
  fBook.Package.EditPart<TChartSpaceE>(site.Part);
  if site.Index >= 0 then
  begin
    WriteKept(site, aFormula.Now);
    Exit;
  end;
  var indexes: TArray<integer>;
  var total: integer;
  var points: boolean := aFormula.CellsNow(indexes, total);
  if site.Owner is TNumRefCT then
  begin
    var reference: TNumRefCT := TNumRefCT(site.Owner);
    reference.F := aFormula.Now;
    if points and reference.IsPresent('NumCache') then
      MoveNumPoints(reference.NumCache, indexes, total);
  end
  else if site.Owner is TStrRefCT then
  begin
    var reference: TStrRefCT := TStrRefCT(site.Owner);
    reference.F := aFormula.Now;
    if points and reference.IsPresent('StrCache') then
      MoveStrPoints(reference.StrCache, indexes, total);
  end
  else // a multi-level cache's levels are its columns or rows: Excel reads it again
    TMultiLvlStrRefCT(site.Owner).F := aFormula.Now;
end;

function TChartPlaces.Unread(aFormula: TFormulaPlace; const aWhy: string): string;
begin
  var part: string := fSites[aFormula.Item].Part;
  if fSites[aFormula.Item].Index >= 0 then
    Result := Format('a formula of the chart %s does not read: %s (%s)', [part, aWhy, aFormula.Was])
  else
    Result := Format('the formula %s of the chart %s does not read: %s', [aFormula.Was, part, aWhy]);
end;

// nil: the workbook has none
function TNamePlaces.Names(aEdit: boolean): TDefinedNameCTList;
begin
  Result := nil;
  if fBook.WorkbookPart = '' then
    Exit;
  var workbook: TWorkbookE := fBook.Package.Part<TWorkbookE>(fBook.WorkbookPart);
  if (workbook = nil) or not workbook.IsPresent('DefinedNames') then
    Exit;
  if aEdit then
    workbook := fBook.Package.EditPart<TWorkbookE>(fBook.WorkbookPart);
  Result := workbook.DefinedNames.DefinedName;
end;

procedure TNamePlaces.ListFormulas;
begin
  var list: TDefinedNameCTList := Names(False);
  if list <> nil then
    for var name: TDefinedNameCT in list do
      AddFormula(name, 0, DecodeText(name.XmlValue));
end;

// Data!Total became [0]!Total: the name goes on as the workbook's, but one the workbook has already is read instead (Excel)
procedure TNamePlaces.AllLooked(const aBookNames: TArray<string>);
var
  locals: TDictionary<string, TFormulaPlace>; // the sheet's own that may go on
  index: integer;

  function OfSheet(aName: TDefinedNameCT): boolean;
  begin
    Result := aName.Present[@aName.LocalSheetId] and (integer(aName.LocalSheetId) = index);
  end;

  // those among aNames, and what they go through themselves
  procedure Keep(const aNames: TArray<string>);
  begin
    for var called: string in aNames do
    begin
      var found: TFormulaPlace;
      if not locals.TryGetValue(called, found) then
        Continue;
      locals.Remove(called);
      fKept := fKept + [TDefinedNameCT(found.Owner)];
      Keep(found.BookNames);
    end;
  end;

begin
  index := fBook.SheetIndex(fName);
  locals := TDictionary<string, TFormulaPlace>.Create(TIStringComparer.Ordinal);
  try
    for var formula: TFormulaPlace in Formulas do
      if OfSheet(TDefinedNameCT(formula.Owner)) and not string(TDefinedNameCT(formula.Owner).Name).StartsWith('_xlnm.', True) then
        locals.AddOrSetValue(string(TDefinedNameCT(formula.Owner).Name), formula);
    for var formula: TFormulaPlace in Formulas do
      if not TDefinedNameCT(formula.Owner).Present[@TDefinedNameCT(formula.Owner).LocalSheetId] then
        locals.Remove(string(TDefinedNameCT(formula.Owner).Name));
    Keep(aBookNames);
    for var formula: TFormulaPlace in Formulas do
      if not OfSheet(TDefinedNameCT(formula.Owner)) then
        Keep(formula.BookNames);
  finally
    locals.Free;
  end;
end;

// the deleted sheet's local names go, those of the sheets after it count one sheet less
procedure TNamePlaces.DropLocal;
begin
  var list: TDefinedNameCTList := Names(True);
  if list = nil then
    Exit;
  for var name: TDefinedNameCT in fKept do
    name.Clear(@name.LocalSheetId);
  var index: integer := fBook.SheetIndex(fName);
  for var i := list.Count - 1 downto 0 do
    if list[i].Present[@list[i].LocalSheetId] then
      if integer(list[i].LocalSheetId) = index then
        list.Delete(i)
      else if integer(list[i].LocalSheetId) > index then
        list[i].LocalSheetId := list[i].LocalSheetId - 1;
  if list.Count = 0 then
    fBook.Package.Part<TWorkbookE>(fBook.WorkbookPart).Clear('DefinedNames');
end;

procedure TNamePlaces.TellFormulas;
begin
  inherited;
  if fSheetGone then // after the texts: it frees names
    DropLocal;
end;

procedure TNamePlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  fBook.Package.EditPart<TWorkbookE>(fBook.WorkbookPart);
  TDefinedNameCT(aFormula.Owner).XmlValue := EncodeText(aFormula.Now);
end;

function TNamePlaces.Unread(aFormula: TFormulaPlace; const aWhy: string): string;
begin
  Result := Format('the defined name %s does not read: %s', [TDefinedNameCT(aFormula.Owner).Name, aWhy]);
end;

destructor TPlacesHandler.Destroy;
begin
  fRun.Free;
  inherited;
end;

// an element of the sheet's has addresses or formulas of aKind
function HasElement(aStore: TXlsxSheet; aKind: TXlsxPlacesClass): boolean;
begin
  var sheet: TWorksheetE := aStore.Objects(False);
  for var index: integer := Low(cElements) to High(cElements) do // asked at every change: no line of the registry is copied
    if (cElements[index].Places = aKind) and sheet.IsPresent(cElements[index].Name) then
      Exit(True);
  Result := False;
end;

// or a part of the sheet's or the workbook's: slower
function HasKind(aBook: TXlsxBook; aStore: TXlsxSheet; aKind: TXlsxPlacesClass): boolean;
begin
  Result := True;
  if HasElement(aStore, aKind) then
    Exit;
  var package: TPackageOoxml := aBook.Package;
  for var index: integer := Low(cParts) to High(cParts) do
    if (cParts[index].Places = aKind) and ((package.Relationships(aStore.Part, '/' + cParts[index].Name) <> nil) or
      (package.Relationships(aBook.WorkbookPart, '/' + cParts[index].Name) <> nil)) then
      Exit;
  Result := False;
end;

// the parts first, in the order of their refusals; a kind known by an element too is there once
function PlacesKinds: TArray<TXlsxPlacesClass>;
begin
  var kinds: TList<TXlsxPlacesClass> := TList<TXlsxPlacesClass>.Create;
  try
    for var known: TKnownKind in cParts do
      if (known.Places <> nil) and not kinds.Contains(known.Places) then
        kinds.Add(known.Places);
    for var known: TKnownKind in cElements do
      if (known.Places <> nil) and not kinds.Contains(known.Places) then
        kinds.Add(known.Places);
    Result := kinds.ToArray;
  finally
    kinds.Free;
  end;
end;

procedure TPlacesHandler.AddFormulas(aKind: TXlsxPlacesClass; aSheet: TXlsxWalkSheet);
begin
  if HasElement(aSheet.Store, aKind) then // what holds formulas has its element on the sheet
    for var places: TXlsxPlaces in aKind.All(fBook, aSheet) do
      fRun.AddFormulas(places, aSheet.Name);
end;

procedure TPlacesHandler.AddBooks(aSheetGone: boolean);
begin
  for var kind: TXlsxPlacesClass in PlacesKinds do
    if kind.Reach = TFormulaReach.frBook then
    begin
      var places: TXlsxPlaces := kind.Create(fBook, fSheet);
      places.fSheetGone := aSheetGone;
      fRun.AddFormulas(places, '');
    end;
end;

procedure TPlacesHandler.AddNames(aSheetGone: boolean);
begin
  var names: TNamePlaces := TNamePlaces.Create(fBook, fSheet);
  names.fSheetGone := aSheetGone;
  fRun.AddNames(names);
end;

function TPlacesHandler.Start(const aChange: TSheetChange; const aInput: TTableInput): TSheetChange;
begin
  fRun := TPlacesRun.Create(aChange, fName);
  for var kind: TXlsxPlacesClass in PlacesKinds do
  begin
    if (kind.Reach in [TFormulaReach.frNone, TFormulaReach.frSheets]) and HasKind(fBook, fStore, kind) then
      for var places: TXlsxPlaces in kind.All(fBook, fSheet) do
      begin
        if (places is TTablePlaces) and (aChange.PartOf(places.fTable.Area) <> TTablePart.tpNone) then
          TTablePlaces(places).fInput := aInput;
        fRun.Add(places);
      end;
    if (aChange.Count <> 0) and (kind.Reach in [TFormulaReach.frSheets, TFormulaReach.frOthers]) then
      for var sheet: TXlsxWalkSheet in fWalk.Sheets do
        if sheet <> fSheet then
          AddFormulas(kind, sheet);
  end;
  if aChange.Count <> 0 then // no line moves: no formula changes
    AddBooks;
  AddNames;
  Result := fRun.Start;
end;

// tables gone: of what lists its formulas on every sheet, the changed one too; charts and extensions name cells, no table
procedure TPlacesHandler.StartGone(const aMap: TFormulaMap);
begin
  fRun := TPlacesRun.CreateGone(aMap);
  for var kind: TXlsxPlacesClass in PlacesKinds do
    if (kind.Reach = TFormulaReach.frSheets) or (kind.Reach = TFormulaReach.frOthers) and aMap.SheetGone then
      for var sheet: TXlsxWalkSheet in fWalk.Sheets do
        if (sheet <> fSheet) or not aMap.SheetGone then
          AddFormulas(kind, sheet);
  if aMap.SheetGone then
    AddBooks(True);
  AddNames(aMap.SheetGone);
  fRun.Start;
end;

function TPlacesHandler.Lines: TSheetMap;
begin
  Result := fRun.Lines;
end;

function TPlacesHandler.Plan: string;
begin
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
  if sheet.IsPresent('ExtLst') then
    Result := PlanExtensions(sheet.ExtLst.Ext);
end;

// why one of the sheet's extensions naming cells refuses; those it does not know into fUnknown
function TRefusedElementsHandler.PlanExtensions(aExtensions: ProRock.Xmlite.Schema.Ooxml.Sml.TExtensionCTList): string;
begin
  Result := '';
  for var index: integer := 0 to aExtensions.Count - 1 do
  begin
    var known: integer := High(cExtensions);
    while (known >= 0) and not SameText(cExtensions[known].Uri, aExtensions[index].Uri) do
      Dec(known);
    if known < 0 then
      fUnknown := fUnknown + [index]
    else if cExtensions[known].Why <> '' then
      Exit(cExtensions[known].Why + cNotYet);
  end;
end;

// the extensions it does not know kept or dropped, the walk's notes telling which
procedure TRefusedElementsHandler.Apply;
begin
  if fUnknown = nil then
    Exit;
  var objects: TWorksheetE := fStore.Objects(fWalk.UnknownExtensions = TUnknownExtensions.ueDrop);
  var extensions: ProRock.Xmlite.Schema.Ooxml.Sml.TExtensionCTList := objects.ExtLst.Ext;
  var notes: TArray<string> := nil; // in the sheet's order, after what other sheets noted
  for var i := High(fUnknown) downto 0 do
    if fWalk.UnknownExtensions = TUnknownExtensions.ueDrop then
    begin
      notes := [Format('an extension Calcite does not know (%s) dropped', [extensions[fUnknown[i]].Uri])] + notes;
      extensions.Delete(fUnknown[i]);
    end
    else
      notes := [Format('an extension Calcite does not know (%s) kept as it was: its references may not have moved',
        [extensions[fUnknown[i]].Uri])] + notes;
  fWalk.Notes.AddRange(notes);
  if extensions.Count = 0 then
    objects.Clear('ExtLst');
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

procedure TXlsxRun.Open(aSheet: TXlsxWalkSheet; const aKinds: array of TXlsxHandlerClass);
begin
  fSheet := aSheet;
  fHandlers := TObjectList<TXlsxHandler>.Create;
  for var kind: TXlsxHandlerClass in aKinds do
    fHandlers.Add(kind.Create(Self));
end;

function TXlsxRun.Run(aSheet: TXlsxWalkSheet; const aChange: TSheetChange): string;
begin
  Result := Run(aSheet, aChange, Default(TTableInput));
end;

function TXlsxRun.Run(aSheet: TXlsxWalkSheet; const aChange: TSheetChange; const aInput: TTableInput): string;
begin
  fChange := aChange;
  Open(aSheet, cShift);
  try
    Result := Shift(aInput);
  finally
    FreeAndNil(fHandlers);
  end;
end;

function TXlsxRun.Topmost(aSheet: TXlsxWalkSheet; aKind: TXlsxPlacesClass; const aArea: TArea): TArea;
begin
  Result := Default(TArea);
  var features: TObjectList<TXlsxPlaces> := TObjectList<TXlsxPlaces>.Create;
  try
    features.AddRange(aKind.All(fBook, aSheet));
    for var places: TXlsxPlaces in features do
      if places is aKind then // TRAP: not a table's sort, a file's may be longer than its table
        places.Look(aArea, Result);
  finally
    features.Free;
  end;
end;

function TXlsxRun.Standing(aSheet: TXlsxWalkSheet; const aArea: TArea; aAct: TCellsAct): string;
begin
  var store: TXlsxSheet := aSheet.Store;
  if aAct = TCellsAct.caMove then // the cells themselves
  begin
    var row, column: integer;
    if store.FirstValue(aArea, row, column) <> nil then
      Exit(Format('a cell (%s)', [TUtility.CellName(row, column)]));
    for var kind: TAreaKind in [akArray, akSpill, akDataTable] do
      for var area: TArea in store.AreasOver(kind, aArea) do
        Exit(Format('%s (%s)', [IfThen(kind = akDataTable, 'a data table', 'an array formula'), area.CellsAddress]));
  end;
  Result := '';
  for var thing: TThing in cThings do
    if (Result = '') and (aAct in thing.Acts) and HasKind(fBook, store, thing.Places) then
    begin
      var found: TArea := Topmost(aSheet, thing.Places, aArea);
      if found.Top > 0 then
        Result := Format('%s (%s)', [thing.Name, found.CellsAddress]);
    end;
end;

function TableNames(aStore: TXlsxSheet): TArray<string>;
begin
  Result := nil;
  for var item: TXlsxTable in aStore.Tables do
    if item.Table <> nil then
      Result := Result + [item.Name];
end;

function TXlsxRun.DeleteSheet(aSheet: TXlsxWalkSheet; const aSheets: TArray<string>): string;
begin
  fChange := Default(TSheetChange);
  Open(aSheet, cDeleteSheet);
  try
    Result := SheetGone(TFormulaMap.SheetDeleted(aSheet.Name, aSheets, TableNames(aSheet.Store)));
  finally
    FreeAndNil(fHandlers);
  end;
end;

function TXlsxRun.DropTables(aSheet: TXlsxWalkSheet; const aTables: TArray<string>): string;
begin
  fChange := Default(TSheetChange);
  Open(aSheet, cDropTables);
  try
    Result := TablesGone(TFormulaMap.TablesDeleted(aSheet.Name, aTables));
  finally
    FreeAndNil(fHandlers);
  end;
end;

function TXlsxRun.TablesGone(const aMap: TFormulaMap): string;
begin
  Handler<TPlacesHandler>.StartGone(aMap);
  Result := Planned;
  if Result <> '' then
    Exit;
  Handler<TPlacesHandler>.Apply;
  Changed;
end;

// edited as objects; other sheets' shared formulas may be plain now
procedure TXlsxRun.Changed(aGone: TXlsxWalkSheet);
begin
  for var sheet: TXlsxWalkSheet in fSheets do
    if sheet <> aGone then
      sheet.Store.Forget;
  fBook.ValueChanged;
  fBook.FormulaChanged;
end;

// the places say the change as it will be and where it leaves the lines, every handler plans, then they apply: the order matters
function TXlsxRun.Shift(const aInput: TTableInput): string;
begin
  Result := '';
  var cells: TCellsHandler := Handler<TCellsHandler>;
  var places: TPlacesHandler := Handler<TPlacesHandler>;
  fChange := places.Start(fChange, aInput);
  Mapped(places.Lines);
  if fChange.Count <> 0 then
  begin
    Result := Planned;
    if Result <> '' then
      Exit;
    cells.Apply;
    fSheet.Store.Forget;
    Handler<TRefusedElementsHandler>.Apply;
  end;
  places.Apply; // when nothing moves too: a table's kept row, its totals row in place
  Changed;
end;

// the same for a sheet deleted; its parts go last, what the places write is still reached through them
function TXlsxRun.SheetGone(const aMap: TFormulaMap): string;
begin
  var deleted: TSheetHandler := Handler<TSheetHandler>;
  var places: TPlacesHandler := Handler<TPlacesHandler>;
  places.StartGone(aMap);
  Result := Planned;
  if Result <> '' then
    Exit;
  places.Apply;
  deleted.Apply;
  Changed(fSheet);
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
