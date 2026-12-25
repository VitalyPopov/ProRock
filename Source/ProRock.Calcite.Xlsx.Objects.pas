unit ProRock.Calcite.Xlsx.Objects;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses ProRock.Calcite.Utility, ProRock.Calcite.Bands, ProRock.Calcite.Formulas, ProRock.Calcite.Places, ProRock.Calcite.Xlsx,
  ProRock.Calcite.Xlsx.Sheet;

type
  // whose formulas a feature lists: no sheet's, every sheet's (but a deleted one's), every other sheet's, the workbook's once
  TFormulaReach = (frNone, frSheets, frOthers, frBook);

  // what a table's own operation says of its new column or row
  TTableInput = record
    ColumnName: string; // '': Excel's ColumnN
    TakesInsertRow: boolean; // the empty table's insert row is the first of the new ones
  end;

  // the addresses of one of a worksheet's elements, and its formulas
  TXlsxPlaces = class(TPlaces)
  protected
    fBook: TXlsxBook;
    fStore: TXlsxSheet;
    fName: string; // the sheet's
    fTable: TXlsxTable; // whose addresses they are; Table nil: the sheet's own
    fSheetGone: boolean;
  public
    class function Reach: TFormulaReach; virtual;
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet); virtual;
    constructor CreateFor(aBook: TXlsxBook; aSheet: TXlsxNamedSheet; const aTable: TXlsxTable);
    // the features of its kind on the sheet: one, but for the tables
    class function All(aBook: TXlsxBook; aSheet: TXlsxNamedSheet): TArray<TXlsxPlaces>; virtual;
    // what a table's own operation says, for the table its change joins; the others have no use for it
    procedure TakeInput(const aInput: TTableInput); virtual;
    property Table: TXlsxTable read fTable;
    // the change deletes the sheet
    property SheetGone: boolean read fSheetGone write fSheetGone;
  end;

  TXlsxPlacesClass = class of TXlsxPlaces;

  // a worksheet's element or a relationship's type as the run knows it: moved, refused with Why, or neither: nothing to move there
  TKnownKind = record
    Name: string;
    Why: string;
    Places: TXlsxPlacesClass; // whose addresses and formulas move
  end;

  // what Excel does with cells and what stands on them: moves their rows or columns, clears them, sorts their rows
  TCellsAct = (caMove, caClear, caSort);

  // what a feature is called when it goes with the cells it stands on in Acts
  TKnownThing = record
    Places: TXlsxPlacesClass;
    Name: string;
    Acts: set of TCellsAct;
  end;

  // the registry: what the run knows of a workbook
  TXlsxKinds = class abstract
  public
    // every element of CT_Worksheet, the relationship types
    class function Elements: TArray<TKnownKind>; static;
    class function Parts: TArray<TKnownKind>; static;
    // in the order they are named
    class function Things: TArray<TKnownThing>; static;
    // the features' classes: the parts' first, in the order of their refusals; a kind known by an element too is there once
    class function Places: TArray<TXlsxPlacesClass>; static;
    // the defined names', in neither list
    class function Names: TXlsxPlacesClass; static;
    // the pivot caches', whose sources are formulas for a table renamed
    class function PivotSources: TXlsxPlacesClass; static;
    // an element of the sheet's has addresses or formulas of aKind
    class function OnSheet(aStore: TXlsxSheet; aKind: TXlsxPlacesClass): boolean; static;
    // or a part of the sheet's or the workbook's: slower
    class function Has(aBook: TXlsxBook; aStore: TXlsxSheet; aKind: TXlsxPlacesClass): boolean; static;
  end;

const
  cNotYet = ', which Calcite does not move yet';

// where a table's rows and columns stand
function TableParts(const aTable: TXlsxTable): TJoinedPart;

type
  // a formula in the text of an element kept as read: its characters from Start, and what they say
  TKeptFormula = record
    Start, Count: integer;
    Text: string;
    InAttribute: boolean;
    // aXml with aText in its place
    function Put(const aXml, aText: string): string;
  end;

// the formulas of an element kept as read (f, sqref, cKeptAttributes) in their order; one whose text does not read as XML is left out
function KeptFormulas(const aXml: string): TArray<TKeptFormula>;

implementation

uses System.SysUtils, System.Classes, System.Generics.Collections, System.StrUtils, System.Math, System.TypInfo,
  System.Generics.Defaults, System.RegularExpressions, ProRock.Xmlite, ProRock.Office.Ooxml, ProRock.Xmlite.Schema.Ooxml.Sml,
  ProRock.Xmlite.Schema.Ooxml.DmlChartDraw,
  ProRock.Calcite.Aspects, ProRock.Calcite.Xlsx.Rows, ProRock.Calcite.Xlsx.Shared,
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

  // the cells' formulas, plain, shared and arrays', a data table has no text
  TCellFormulaPlaces = class(TXlsxPlaces)
  private
    // the rows looked at, by number; 0: a formula of it is no plain one, or names a cell. A formula's Item is its row's index here
    fPlain: TList<integer>;
    fShared: TObjectDictionary<cardinal, TList<TCellFormulaPlace>>; // the shared ones by their si
    procedure WriteBehind;
    procedure WriteOne(aFormula: TCellFormulaPlace);
    procedure WriteShared(aMembers: TList<TCellFormulaPlace>);
    procedure FoldSpill(aFormula: TCellFormulaPlace);
    function WaitingGone(const aText: string): boolean;
    function WaitingNowhere(const aText: string): boolean;
  protected
    procedure ListFormulas; override;
    procedure Looked; override;
    procedure TellFormulas; override;
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; override;
  public
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet); override;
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
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; override;
    function Goes(aFormula: TFormulaPlace): boolean; override;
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
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; override;
    function Goes(aFormula: TFormulaPlace): boolean; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  public
    class function Reach: TFormulaReach; override;
  end;

  // formulas in elements kept as read (XmlUnknown), by where each stands in the text, in a drawing's shapes; sheets' names in links
  TKeptPlaces = class(TXlsxPlaces)
  protected type
    // where a formula is: Owner's own property or attribute (cOwn), its XmlUnknown[Index], cPivotSheet, the part's relationship (cTarget)
    TSite = record
      Part: string; // '': the worksheet itself
      Owner: TXmlite;
      Index: integer;
      Kept: TKeptFormula;
      Name: string; // the attribute's, the VML element's, the relationship's id
    end;
  private
    procedure AddShapes(const aPart: string; aObject: TBasite);
  protected
    fSites: TList<TSite>;
    procedure AddKept(const aPart: string; aOwner: TXmlite);
    procedure WriteKept(const aSite: TSite; const aText: string);
    procedure AddOwn(const aPart: string; aOwner: TXmlite; const aName, aText: string; aIndex: integer = 0);
    // a sheet's name in a link into the workbook (Data!A1, #'My data'!A1), listed when a sheet is renamed
    procedure AddLink(const aPart: string; aOwner: TXmlite; const aName, aLink: string; aIndex: integer);
    function LinkNow(const aSite: TSite; const aLink, aSheet: string): string;
    // the links of a part's own relationships
    procedure AddTargets(const aPart: string);
    // the shapes of a sheet's drawing and of a chart's own: the cell each shows (textlink), a camera picture's cells, their links
    procedure AddDrawing(const aPart: string);
    procedure AddUserShapes(const aPart: string);
    // what AddTargets, AddDrawing and AddUserShapes listed
    procedure WriteShape(const aSite: TSite; aFormula: TFormulaPlace);
    // its part may be written: else it stays, noted
    function Edits(const aSite: TSite; aFormula: TFormulaPlace): boolean;
  public
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet); override;
    destructor Destroy; override;
  end;

  // hyperlinks; those into the workbook follow a sheet's rename, unlike Excel's
  TLinkPlaces = class(TKeptPlaces)
  protected
    procedure List; override;
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  public
    class function Reach: TFormulaReach; override;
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
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; override;
    function Goes(aFormula: TFormulaPlace): boolean; override;
    function GoneNames(aPlace: TPlace): TArray<string>; override;
    function Refusal(aPlace: TPlace): string; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  public
    procedure TakeInput(const aInput: TTableInput); override;
    class function Reach: TFormulaReach; override;
    class function All(aBook: TXlsxBook; aSheet: TXlsxNamedSheet): TArray<TXlsxPlaces>; override;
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
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet); override;
    destructor Destroy; override;
  end;

  // the sheets' names in a data consolidation's sources; its element refuses rows and columns moved
  TConsolidationPlaces = class(TXlsxPlaces)
  protected
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
  public
    class function Reach: TFormulaReach; override;
  end;

  // the pivot caches' sources on the sheet; one deleted whole keeps its address, as in Excel; as formulas: what is renamed
  TPivotSourcePlaces = class(TXlsxPlaces)
  private
    fCaches: TList<string>; // their parts
    procedure ListSheets(const aPart: string; aSource: TCacheSourceCT);
  protected
    procedure List; override;
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
  public
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet); override;
    destructor Destroy; override;
  end;

  // the drawings' objects (xdr:twoCellAnchor, xdr:oneCellAnchor), each by its anchor's kind; the cells its shapes show, on every sheet
  TDrawingPlaces = class(TKeptPlaces)
  private type
    // an object and, when it is measured, where it started and ended on the changed axis before the change
    TAnchored = record
      Part: string;
      Anchor: TXmlite;
      Covers: TArea; // the cells under it
      From, &To: Int64;
    end;
  private
    fObjects: TList<TAnchored>;
    // the changed axis before the change and after it, nil until something is measured
    fBefore, fAfter: TAxis;
    procedure AddObject(const aPart: string; aAnchor: TXmlite; aFrom, aTo: TMarkerCT);
    // it keeps its place on the sheet
    function Stays(aPlace: TPlace): boolean;
    procedure WithCell(aMarker: TMarkerCT; aByRows, aCellGone: boolean; aLine: integer);
    procedure AtDistance(aMarker: TMarkerCT; aByRows: boolean; aDistance: Int64);
    procedure MoveObject(aPlace: TPlace; aAnchor: TTwoCellAnchorCT; const aObject: TAnchored);
  protected
    procedure List; override;
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; override;
    function Refusal(aPlace: TPlace): string; override;
    procedure Before(aPlace: TPlace); override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
  public
    class function Reach: TFormulaReach; override;
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet); override;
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

  // the sheet's VML drawing: the notes' boxes, each by its cell; every sheet's controls' formulas, in their own parts and the sheet too
  TVmlPlaces = class(TKeptPlaces)
  private
    fPart: string;
    fRemoved: boolean;
    fAxis: TAxis; // the changed one after the change, nil until a box moves
    procedure MoveBox(aShape: TShapeE; aByRows: boolean; aBy: integer);
    procedure FindPart;
    procedure AddControls;
    procedure AddControlShapes;
  protected
    procedure List; override;
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  public
    class function Reach: TFormulaReach; override;
    destructor Destroy; override;
  end;

  // the other sheets' extensions (extLst), a renamed sheet's own too; a changed one's are refused or kept: ElementsRefusal
  TExtensionPlaces = class(TKeptPlaces)
  protected
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; override;
  public
    class function Reach: TFormulaReach; override;
  end;

  // every chart's references to cells (but a deleted sheet's), their cached points; the shapes in charts and on chart sheets
  TChartPlaces = class(TKeptPlaces)
  private
    fCharts: integer; // the first of fSites that is no chart's reference but a chartEx's, a shape's
    procedure ChartParts(aCharts, aExcel2016: TList<string>);
    procedure ListPivot(const aPart: string; aSource: TPivotSourceCT);
    procedure ListChart(const aPart: string);
    procedure ListChartEx(const aPart: string);
  protected
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; override;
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
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; override;
  end;

const
  // what is filtered (list, table) and its address or name
  cRowsThroughFilter = 'a filtered %s (%s): Excel inserts and deletes rows through a filter only partly, which Calcite does ' +
    'not copy - clear the filter first';
  cFilterColumnGone = 'a filtered column of a %s (%s) deleted while other filters stay: Excel shows the rows only that ' +
    'filter hid, which Calcite does not work out - clear the filter first';

  {$REGION 'what the run knows: the elements, the relationship types'}
  // CT_Worksheet's elements in the schema's order; the coverage test holds the list to the schema
  cElements: array[0 .. 38] of TKnownKind = (
    (Name: 'SheetPr'; Why: ''),
    (Name: 'Dimension'; Why: ''; Places: TDimensionPlaces),
    (Name: 'SheetViews'; Why: ''; Places: TPanePlaces),
    (Name: 'SheetFormatPr'; Why: ''),
    (Name: 'Cols'; Why: ''), // TXlsxSheet.MoveLines
    (Name: 'SheetData'; Why: ''; Places: TCellFormulaPlaces),
    (Name: 'SheetCalcPr'; Why: ''),
    (Name: 'SheetProtection'; Why: ''),
    (Name: 'ProtectedRanges'; Why: ''; Places: TProtectedRangePlaces),
    (Name: 'Scenarios'; Why: 'scenarios'),
    (Name: 'AutoFilter'; Why: ''; Places: TFilterPlaces),
    (Name: 'SortState'; Why: ''; Places: TSortPlaces),
    (Name: 'DataConsolidate'; Why: 'a data consolidation'; Places: TConsolidationPlaces), // a sheet's rename alone
    (Name: 'CustomSheetViews'; Why: 'custom views'),
    (Name: 'MergeCells'; Why: ''; Places: TMergePlaces),
    (Name: 'PhoneticPr'; Why: ''),
    (Name: 'ConditionalFormatting'; Why: ''; Places: TFormattingPlaces),
    (Name: 'DataValidations'; Why: ''; Places: TValidationPlaces),
    (Name: 'Hyperlinks'; Why: ''; Places: TLinkPlaces),
    (Name: 'PrintOptions'; Why: ''),
    (Name: 'PageMargins'; Why: ''),
    (Name: 'PageSetup'; Why: ''),
    (Name: 'HeaderFooter'; Why: ''),
    (Name: 'RowBreaks'; Why: ''; Places: TRowBreakPlaces),
    (Name: 'ColBreaks'; Why: ''; Places: TColumnBreakPlaces),
    (Name: 'CustomProperties'; Why: ''),
    (Name: 'CellWatches'; Why: 'watched cells'),
    (Name: 'IgnoredErrors'; Why: ''; Places: TIgnoredErrorPlaces),
    (Name: 'SmartTags'; Why: 'smart tags'),
    (Name: 'Drawing'; Why: ''; Places: TDrawingPlaces),
    (Name: 'LegacyDrawing'; Why: ''; Places: TVmlPlaces),
    (Name: 'LegacyDrawingHF'; Why: ''),
    (Name: 'DrawingHF'; Why: ''),
    (Name: 'Picture'; Why: ''),
    (Name: 'OleObjects'; Why: 'embedded objects'),
    (Name: 'Controls'; Why: 'controls'),
    (Name: 'WebPublishItems'; Why: 'items published to the web'),
    (Name: 'TableParts'; Why: ''; Places: TTablePlaces),
    (Name: 'ExtLst'; Why: ''; Places: TExtensionPlaces));

  // the relationship types from the workbook down; a type not here refuses
  cParts: array[0 .. 63] of TKnownKind = (
    (Name: 'worksheet'; Why: ''), // cElements
    (Name: 'chartsheet'; Why: ''; Places: TChartPlaces),
    (Name: 'sharedStrings'; Why: ''),
    (Name: 'styles'; Why: ''),
    (Name: 'theme'; Why: ''),
    (Name: 'themeOverride'; Why: ''),
    (Name: 'calcChain'; Why: ''), // the book drops it with any formula changed
    (Name: 'sheetMetadata'; Why: ''),
    (Name: 'connections'; Why: ''),
    (Name: 'queryTable'; Why: ''), // with its table
    (Name: 'customXml'; Why: ''),
    (Name: 'customXmlProps'; Why: ''),
    (Name: 'xmlMaps'; Why: ''),
    (Name: 'tableSingleCells'; Why: 'cells mapped to XML'),
    (Name: 'externalLink'; Why: ''),
    (Name: 'externalLinkPath'; Why: ''),
    (Name: 'xlPathMissing'; Why: ''),
    (Name: 'volatileDependencies'; Why: 'real-time data (volatile dependencies)'),
    (Name: 'revisionHeaders'; Why: 'a shared workbook''s revisions'),
    (Name: 'usernames'; Why: ''),
    (Name: 'person'; Why: ''),
    (Name: 'vbaProject'; Why: ''),
    (Name: 'attachedToolbars'; Why: ''),
    (Name: 'customProperty'; Why: ''),
    (Name: 'printerSettings'; Why: ''),
    (Name: 'hyperlink'; Why: ''),
    (Name: 'image'; Why: ''),
    (Name: 'media'; Why: ''),
    (Name: 'audio'; Why: ''),
    (Name: 'video'; Why: ''),
    (Name: 'oleObject'; Why: ''),
    (Name: 'package'; Why: ''),
    (Name: 'control'; Why: ''),
    (Name: 'ctrlProp'; Why: ''),
    (Name: 'activeXControlBinary'; Why: ''),
    (Name: 'pivotTable'; Why: ''; Places: TPivotPlaces),
    (Name: 'pivotCacheDefinition'; Why: ''; Places: TPivotSourcePlaces),
    (Name: 'table'; Why: ''; Places: TTablePlaces), // after the pivots: they refuse first, as in Excel
    (Name: 'pivotCacheRecords'; Why: ''),
    (Name: 'slicer'; Why: ''),
    (Name: 'slicerCache'; Why: ''),
    (Name: 'timeline'; Why: ''),
    (Name: 'timelineCache'; Why: ''),
    (Name: 'comments'; Why: ''; Places: TCommentPlaces),
    (Name: 'vmlDrawing'; Why: ''; Places: TVmlPlaces),
    (Name: 'threadedComment'; Why: ''; Places: TCommentPlaces),
    (Name: 'namedSheetView'; Why: 'named sheet views'),
    (Name: 'drawing'; Why: ''; Places: TDrawingPlaces),
    (Name: 'chart'; Why: ''; Places: TChartPlaces),
    (Name: 'chartEx'; Why: ''; Places: TChartPlaces),
    (Name: 'chartUserShapes'; Why: ''),
    (Name: 'chartStyle'; Why: ''),
    (Name: 'chartColorStyle'; Why: ''),
    (Name: 'diagramData'; Why: ''),
    (Name: 'diagramLayout'; Why: ''),
    (Name: 'diagramQuickStyle'; Why: ''),
    (Name: 'diagramColors'; Why: ''),
    (Name: 'diagramDrawing'; Why: ''),
    (Name: 'webextension'; Why: ''),
    (Name: 'rdRichValue'; Why: ''),
    (Name: 'rdRichValueStructure'; Why: ''),
    (Name: 'rdRichValueTypes'; Why: ''),
    (Name: 'richStyles'; Why: ''),
    (Name: 'rdRichValueWebImage'; Why: ''));

  {$ENDREGION}

const
  // a site's Index
  cOwn = -1;
  cPivotSheet = -2;
  cTarget = -3;

const
  // the features that go with the cells they stand on, in the order they are named
  cThings: array[0 .. 7] of TKnownThing = (
    (Places: TTablePlaces; Name: 'a table'; Acts: [TCellsAct.caMove]),
    (Places: TPivotPlaces; Name: 'a pivot table'; Acts: [TCellsAct.caMove]),
    (Places: TMergePlaces; Name: 'a merged area'; Acts: [TCellsAct.caMove]),
    (Places: TLinkPlaces; Name: 'a hyperlink'; Acts: [TCellsAct.caMove, TCellsAct.caClear, TCellsAct.caSort]),
    (Places: TFormattingPlaces; Name: 'a conditional format'; Acts: [TCellsAct.caMove, TCellsAct.caClear]),
    (Places: TCommentPlaces; Name: 'a note'; Acts: [TCellsAct.caMove, TCellsAct.caClear, TCellsAct.caSort]),
    (Places: TValidationPlaces; Name: 'a validation'; Acts: [TCellsAct.caMove]),
    // beside a table it stays when the table's lines move
    (Places: TDrawingPlaces; Name: 'a picture or chart'; Acts: [TCellsAct.caSort]));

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

// the objects of aClasses in aObject, itself too
procedure FindObjects(aObject: TBasite; const aClasses: array of TXmliteClass; aFound: TList<TXmlite>;
  aSeen: TDictionary<TBasite, boolean>);
begin
  if aSeen.ContainsKey(aObject) then
    Exit;
  aSeen.Add(aObject, True);
  for var kind: TXmliteClass in aClasses do
    if aObject is kind then
      aFound.Add(TXmlite(aObject));
  for var element: TProperty in aObject.Meta.Xmlite.Elements.Values do
    case element.PropertyType of
      TPropertyType.ptBasite:
        begin
          var child: TBasite := TPropertyBasite(element).ObjectPointer(aObject)^;
          if child <> nil then
            FindObjects(child, aClasses, aFound, aSeen);
        end;
      TPropertyType.ptBasiteList:
        begin
          var list: TBasiteList := TPropertyBasiteList(element).ObjectPointer(aObject)^;
          if list <> nil then
            for var child: TBasite in list do
              FindObjects(child, aClasses, aFound, aSeen);
        end;
    end;
  if aObject.Meta.Xmlite.IsTXmlite then
    for var child: TBasite in TXmlite(aObject).XmlAny do
      FindObjects(child, aClasses, aFound, aSeen);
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

constructor TXlsxPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet);
begin
  inherited Create;
  fBook := aBook;
  fStore := aSheet.Store;
  fName := aSheet.Name;
end;

constructor TXlsxPlaces.CreateFor(aBook: TXlsxBook; aSheet: TXlsxNamedSheet; const aTable: TXlsxTable);
begin
  Create(aBook, aSheet);
  fTable := aTable;
end;

class function TXlsxPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frNone;
end;

class function TXlsxPlaces.All(aBook: TXlsxBook; aSheet: TXlsxNamedSheet): TArray<TXlsxPlaces>;
begin
  Result := [Create(aBook, aSheet)];
end;

// aWhere: the cell, or the address of what it is a rule of
function SaidAt(const aSheet, aWhere, aWhat: string): string;
begin
  Result := Format('the formula of %s!%s %s', [aSheet, aWhere, aWhat]);
end;

procedure TXlsxPlaces.TakeInput(const aInput: TTableInput);
begin
end;

constructor TCellFormulaPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet);
begin
  inherited;
  fShared := TObjectDictionary<cardinal, TList<TCellFormulaPlace>>.Create([doOwnsValues]);
  fPlain := TList<integer>.Create;
end;

destructor TCellFormulaPlaces.Destroy;
begin
  fPlain.Free;
  fShared.Free;
  inherited;
end;

class function TCellFormulaPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frSheets;
end;

// a formula of the file names what is gone, by the tables' names now
function TCellFormulaPlaces.WaitingGone(const aText: string): boolean;
begin
  Result := NamesGone(fBook.Formulas.Named(aText));
end;

// a formula of the file names the sheet's new name, which none had: its moves so far are not that formula's
function TCellFormulaPlaces.WaitingNowhere(const aText: string): boolean;
begin
  var now: string;
  Result := aText.Contains('!') and Change.SheetNames.Find(Change.Sheet, now) and not AnsiSameText(now, Change.Sheet) and
    AnsiContainsText(aText, now.Replace('''', '''''')) and TUtility.MayNameSheet(fBook.Formulas.Named(aText), now);
end;

procedure TCellFormulaPlaces.ListFormulas;
begin
  var rows: TXlsxRows := fStore.RowList(False);
  rows.LookAtFormulas;
  if Change.SheetNames <> nil then
    fStore.ReadFormulas(WaitingNowhere)
  else if not TablesStay and (Change.Names = nil) then // what names a renamed one waits on: TWaitingFormulas knows the names
    fStore.ReadFormulas(WaitingGone);
  if (Change.Lines <> nil) and Change.Lines.Change.Guards then
    fStore.ReadLosing(Change);
  for var row: TGridRow in rows.FormulaRows(TablesStay) do
  begin
    var plain: boolean := True;
    for var at: TGridCell in row.Cells do
      if at.Cell.IsPresent('F') then
      begin
        var formula: TCellFormulaCT := at.Cell.F;
        var text: string := '';
        var waits: boolean := (formula.T = stcftShared) and rows.Shared.Wait;
        if (formula.T <> stcftDataTable) and not waits and fStore.FormulaText(at.Row, at.Column, text) then
          AddCellFormula(at.Cell, fPlain.Count, text, at.Row, at.Column, formula.Ref);
        plain := plain and (formula.T = stcftNormal);
      end;
    fPlain.Add(IfThen(plain, row.Number));
  end;
  rows.FormulasListed;
end;

// a row found to name no cell is passed by from then on
procedure TCellFormulaPlaces.Looked;
begin
  for var formula: TFormulaPlace in Formulas do
  begin
    if formula.NamesCell then
      fPlain[formula.Item] := 0;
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
  for var row: integer in fPlain do
    if row > 0 then
      rows.FoundNoCell(row);
end;

function TCellFormulaPlaces.Say(aFormula: TFormulaPlace; const aWhat: string): string;
begin
  Result := SaidAt(fName, TCellFormulaPlace(aFormula).Cell, aWhat);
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
  var cells: TArray<TSharedCell>;
  SetLength(cells, aMembers.Count);
  var count: integer := 0;
  var area: TArea := Default(TArea);
  for var member: TCellFormulaPlace in aMembers do
  begin
    changed := changed or member.Changed;
    if member.Ref <> '' then // the area is told by a cell gone too
      member.AreaNow(area);
    if member.IsGone then
      Continue;
    cells[count].Cell := TCellCT(member.Owner);
    cells[count].Row := member.Row;
    cells[count].Column := member.Column;
    cells[count].Text := member.Now;
    Inc(count);
  end;
  SetLength(cells, count);
  if not changed or (cells = nil) then
    Exit;
  fStore.Objects(True);
  var row: integer := WriteSharedCells(cells, area);
  if row > 0 then
    fStore.RowList(False).FormulaAdded(row, True); // the group's first cell may be another row's now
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
  for var row: TGridRow in fStore.RowEntries(area.Top, area.Bottom) do
    for var at: TGridCell in row.Cells(area.Left, area.Right) do
    begin
      if at.Cell = cell then
        Continue;
      fStore.RemoveValue(at.Cell);
      if IsBare(at.Cell, ['S', 'Ph', 'ExtLst']) then
        row.Row.Remove(at.Cell);
    end;
  cell.F.Ref := TUtility.CellName(aFormula.Row, aFormula.Column);
  if not TRegEx.IsMatch(aFormula.Now, '^(?:(?:''(?:[^'']|'''')*''|[^''!]+)!)?#REF!$') then
    Exit;
  cell.T := stctE;
  cell.V := '#REF!';
end;

// the formulas of rows read since the listing, plain ones: as the others then wait; the shared ones wait on
procedure TCellFormulaPlaces.WriteBehind;
begin
  for var row: TRowCT in fStore.RowList(False).Behind do
    for var cell: TCellCT in row.C do
    begin
      if not cell.IsPresent('F') or (cell.F.T = stcftShared) then
        Continue;
      var text: string := DecodeText(cell.F.XmlValue);
      var now: string := TextNow(text);
      if now = text then
        Continue;
      fStore.Objects(True);
      cell.F.XmlValue := EncodeText(now);
    end;
end;

procedure TCellFormulaPlaces.TellFormulas;
begin
  WriteBehind;
  if Formulas.Count = 0 then
    Exit;
  for var formula: TFormulaPlace in Formulas do
    WriteOne(TCellFormulaPlace(formula));
  for var members: TList<TCellFormulaPlace> in fShared.Values do
    WriteShared(members);
  for var formula: TFormulaPlace in Formulas do // after every area is written
    FoldSpill(TCellFormulaPlace(formula));
  if Change.Cells <> nil then
    for var formula: TFormulaPlace in Formulas do
      if formula.Now <> formula.Was then
        fStore.RowList(False).FormulaAdded(TCellFormulaPlace(formula).Row); // told to name no cell before, it names some now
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

function TFormattingPlaces.Say(aFormula: TFormulaPlace; const aWhat: string): string;
begin
  Result := '';
  for var formatting: TConditionalFormattingCT in fStore.Objects(False).ConditionalFormatting do
    if formatting.CfRule.Contains(TCfRuleCT(aFormula.Owner)) then
      Result := SaidAt(fName, formatting.Sqref, aWhat);
end;

function TFormattingPlaces.Goes(aFormula: TFormulaPlace): boolean;
begin
  var formats: TConditionalFormattingCTList := fStore.Objects(False).ConditionalFormatting;
  Result := False;
  for var index: integer := 0 to formats.Count - 1 do
    if formats[index].CfRule.Contains(TCfRuleCT(aFormula.Owner)) then
      Result := ItemGone(index);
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

function TValidationPlaces.Say(aFormula: TFormulaPlace; const aWhat: string): string;
begin
  Result := SaidAt(fName, TDataValidationCT(aFormula.Owner).Sqref, aWhat);
end;

function TValidationPlaces.Goes(aFormula: TFormulaPlace): boolean;
begin
  Result := ItemGone(fStore.Objects(False).DataValidations.DataValidation.IndexOf(TDataValidationCT(aFormula.Owner)));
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

class function TLinkPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frSheets;
end;

procedure TLinkPlaces.ListFormulas;
begin
  if Change.SheetNames = nil then
    Exit;
  for var link: THyperlinkCT in fStore.Objects(False).Hyperlinks.Hyperlink do
    if link.Id = '' then // else in another file
      AddLink('', link, '', link.Location, cOwn);
  AddTargets(fStore.Part);
end;

procedure TLinkPlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  var site: TSite := fSites[aFormula.Item];
  if site.Index = cTarget then
    WriteShape(site, aFormula)
  else
  begin
    fStore.Objects(True);
    THyperlinkCT(site.Owner).Location := LinkNow(site, THyperlinkCT(site.Owner).Location, aFormula.Now);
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

procedure TTablePlaces.TakeInput(const aInput: TTableInput);
begin
  fInput := aInput;
end;

class function TTablePlaces.All(aBook: TXlsxBook; aSheet: TXlsxNamedSheet): TArray<TXlsxPlaces>;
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
        AddFormula(column.CalculatedColumnFormula, 0, DecodeText(column.CalculatedColumnFormula.XmlValue), fTable.DataTop);
      if column.IsPresent('TotalsRowFormula') then
        AddFormula(column.TotalsRowFormula, 0, DecodeText(column.TotalsRowFormula.XmlValue), fTable.DataBottom + 1);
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

function TTablePlaces.Say(aFormula: TFormulaPlace; const aWhat: string): string;
begin
  Result := Format('a formula of the table %s %s', [fTable.Part, aWhat]);
end;

function TTablePlaces.Goes(aFormula: TFormulaPlace): boolean;
begin
  var place: TPlace := PlaceOf(0);
  Result := False;
  if place = nil then // another sheet's table
    Exit;
  var columns: TTableColumnCTList := fTable.Table.TableColumns.TableColumn;
  for var index: integer := 0 to columns.Count - 1 do
    if columns[index].IsPresent('CalculatedColumnFormula') and (columns[index].CalculatedColumnFormula = aFormula.Owner) or
      columns[index].IsPresent('TotalsRowFormula') and (columns[index].TotalsRowFormula = aFormula.Owner) then
      Result := place.IsGone or (place.ColumnNow(index) < 0);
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
    begin
      fBook.IdGone(fTable.Table.Id, columns[index].Id);
      columns.Delete(index);
    end;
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
      id := fBook.NewId(fTable.Table.Id, id);
      var number: integer := 1;
      for var index: integer := fPlace.Added.Left to fPlace.Added.Right do
      begin
        while names.IndexOf('Column' + IntToStr(number)) >= 0 do
          Inc(number);
        var column: TTableColumnCT := TTableColumnCT.Create;
        column.Id := id;
        Inc(id);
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
  for var at: TGridCell in fStore.RowEntries(body.Top, body.Top)[0].Cells(body.Left, body.Right) do
    fStore.RemoveValue(at.Cell);
end;

constructor TPivotPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet);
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

class function TConsolidationPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frSheets;
end;

procedure TConsolidationPlaces.ListFormulas;
begin
  for var source: TDataRefCT in fStore.Objects(False).DataConsolidate.DataRefs.DataRef do
    if not source.Present[@source.Id] then // another workbook's
      AddSheetName(source, 0, source.Sheet);
end;

procedure TConsolidationPlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  fStore.Objects(True);
  TDataRefCT(aFormula.Owner).Sheet := aFormula.Now;
end;

constructor TPivotSourcePlaces.Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet);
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

const
  cWholeTable = '[]'; // Sales is Sales[] in a formula of a file, Sales alone as a pivot's source
  cPivotRows = '[[#Headers],[#Data]]'; // what a pivot reads of it

// the sheets a cache's source names, beside a name too
procedure TPivotSourcePlaces.ListSheets(const aPart: string; aSource: TCacheSourceCT);
begin
  if aSource.IsPresent('WorksheetSource') and not aSource.WorksheetSource.Present[@aSource.WorksheetSource.Id] then
    AddSheetName(aSource.WorksheetSource, fCaches.Add(aPart), aSource.WorksheetSource.Sheet);
  if aSource.IsPresent('Consolidation') then
    for var source: TRangeSetCT in aSource.Consolidation.RangeSets.RangeSet do
      if not source.Present[@source.Id] then
        AddSheetName(source, fCaches.Add(aPart), source.Sheet);
end;

// a source by a name: a table's or a defined one
procedure TPivotSourcePlaces.ListFormulas;
begin
  if (Change.Names = nil) and (Change.Cells = nil) and (Change.SheetNames = nil) then
    Exit;
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fBook.WorkbookPart, cPivotCacheDefinition) do
  begin
    var cache: TPivotCacheDefinitionE := fBook.Package.Part<TPivotCacheDefinitionE>(relationship.Part);
    if cache = nil then
      Refuse(Format('a pivot cache that does not read (%s)', [relationship.Part]))
    else if Change.SheetNames <> nil then
      ListSheets(relationship.Part, cache.CacheSource)
    else if cache.CacheSource.IsPresent('WorksheetSource') then
    begin
      var source: TWorksheetSourceCT := cache.CacheSource.WorksheetSource;
      var name: string := DecodeText(string(source.Name));
      if (name <> '') and not source.Present[@source.Id] then
        AddFormula(nil, fCaches.Add(relationship.Part), name + IfThen(name.Contains('['), '',
          IfThen(Change.Cells <> nil, cPivotRows, cWholeTable)));
    end;
  end;
end;

procedure TPivotSourcePlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  var name: string := aFormula.Now;
  if Change.SheetNames <> nil then
  begin
    fBook.Package.EditPart<TPivotCacheDefinitionE>(fCaches[aFormula.Item]);
    if aFormula.Owner is TRangeSetCT then
      TRangeSetCT(aFormula.Owner).Sheet := name
    else
      TWorksheetSourceCT(aFormula.Owner).Sheet := name;
    Exit;
  end;
  if Change.Cells <> nil then
  begin
    var area: TArea;
    if not TArea.TryParse(name.Substring(name.LastIndexOf('!') + 1), area) then
      Exit; // nothing of the table: the name stays, as Excel leaves one whose source is gone
    var place: TWorksheetSourceCT := fBook.Package.EditPart<TPivotCacheDefinitionE>(fCaches[aFormula.Item]).CacheSource.WorksheetSource;
    place.Clear(@place.Name);
    place.Ref := area.CellsAddress;
    place.Sheet := EncodeText(Change.Cells.Sheet);
    Exit;
  end;
  if name.EndsWith(cWholeTable) then
    name := name.Substring(0, name.Length - Length(cWholeTable));
  fBook.Package.EditPart<TPivotCacheDefinitionE>(fCaches[aFormula.Item]).CacheSource.WorksheetSource.Name := EncodeText(name);
end;

constructor TDrawingPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet);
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
  item.Covers := cells;
  var index: integer;
  var offset: Int64;
  if (cells.Bottom > cells.Top) and MarkerPlace(aTo, True, index, offset) and (offset = 0) then // it ends where that row starts
    Dec(item.Covers.Bottom);
  if (cells.Right > cells.Left) and MarkerPlace(aTo, False, index, offset) and (offset = 0) then
    Dec(item.Covers.Right);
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

class function TDrawingPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frSheets;
end;

procedure TDrawingPlaces.ListFormulas;
begin
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fStore.Part, cDrawing) do
    AddDrawing(relationship.Part);
end;

procedure TDrawingPlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  WriteShape(fSites[aFormula.Item], aFormula);
end;

function TDrawingPlaces.Say(aFormula: TFormulaPlace; const aWhat: string): string;
begin
  Result := Format('the cells %s shown by an object of the drawing %s %s', [aFormula.Was, fSites[aFormula.Item].Part, aWhat]);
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

function TDrawingPlaces.Stays(aPlace: TPlace): boolean;
begin
  var item: TAnchored := fObjects[aPlace.Item];
  Result := aPlace.Aside(item.Covers) or
    not (item.Anchor is TOneCellAnchorCT) and (TTwoCellAnchorCT(item.Anchor).EditAs = steaAbsolute);
end;

// an object that keeps its size, or its place on the sheet, is measured
procedure TDrawingPlaces.Before(aPlace: TPlace);
begin
  var item: TAnchored := fObjects[aPlace.Item];
  var single: boolean := item.Anchor is TOneCellAnchorCT;
  if not Stays(aPlace) and (single or (TTwoCellAnchorCT(item.Anchor).EditAs = steaTwoCell)) then
    Exit;
  if fBefore = nil then
    fBefore := TAxis.Create(fStore, aPlace.ByRows);
  var index: integer;
  var offset: Int64;
  if single then
    MarkerPlace(TOneCellAnchorCT(item.Anchor).From, aPlace.ByRows, index, offset)
  else
  begin
    MarkerPlace(TTwoCellAnchorCT(item.Anchor).&To, aPlace.ByRows, index, offset);
    item.&To := fBefore.Start(index) + offset;
    MarkerPlace(TTwoCellAnchorCT(item.Anchor).From, aPlace.ByRows, index, offset);
  end;
  item.From := fBefore.Start(index) + offset;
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
  var free: boolean := Stays(aPlace);
  if free and (fAfter = nil) then
    fAfter := TAxis.Create(fStore, aPlace.ByRows);
  if free and (item.Anchor is TOneCellAnchorCT) then
    AtDistance(TOneCellAnchorCT(item.Anchor).From, aPlace.ByRows, item.From)
  else if free then
  begin
    AtDistance(TTwoCellAnchorCT(item.Anchor).From, aPlace.ByRows, item.From);
    AtDistance(TTwoCellAnchorCT(item.Anchor).&To, aPlace.ByRows, item.&To);
  end
  else if item.Anchor is TOneCellAnchorCT then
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

destructor TVmlPlaces.Destroy;
begin
  fAxis.Free;
  inherited;
end;

// told when any row or column from the note's cell to its box's end changes
class function TVmlPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frSheets;
end;

procedure TVmlPlaces.FindPart;
begin
  var sheet: TWorksheetE := fStore.Objects(False);
  if sheet.IsPresent('LegacyDrawing') then
    for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fStore.Part) do
      if (relationship.Id = sheet.LegacyDrawing.Id) and (relationship.Id <> '') then
        fPart := relationship.Part;
end;

procedure TVmlPlaces.ListFormulas;
begin
  AddControls;
  FindPart;
  if fPart <> '' then
    AddControlShapes;
end;

// the controls' own parts, and the sheet's list of them (an ActiveX one's cells are there)
procedure TVmlPlaces.AddControls;
const
  cFormulas: array[0 .. 3] of string = ('fmlaLink', 'fmlaRange', 'fmlaGroup', 'fmlaTxbx');
begin
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fStore.Part, '/ctrlProp') do
  begin
    var control: TFormControl := fBook.Package.Part<TFormControl>(relationship.Part);
    var text: string;
    if control <> nil then
      for var name: string in cFormulas do
        if control.XmlAttributes.TryGetValue(name, text) then
          AddOwn(relationship.Part, control, name, text);
  end;
  var sheet: TWorksheetE := fStore.Objects(False);
  AddKept('', sheet); // Excel's own list: mc:AlternateContent
  if not sheet.IsPresent('Controls') then
    Exit;
  AddKept('', sheet.Controls);
  for var control: TControlCT in sheet.Controls.Control do
    if control.IsPresent('ControlPr') then
    begin
      AddOwn('', control.ControlPr, 'linkedCell', DecodeText(control.ControlPr.LinkedCell));
      AddOwn('', control.ControlPr, 'listFillRange', DecodeText(control.ControlPr.ListFillRange));
    end;
end;

const
  cVmlFormulas: array[0 .. 4] of string = ('FmlaLink', 'FmlaRange', 'FmlaPict', 'FmlaGroup', 'FmlaTxbx');

function VmlFormulas(aData: TClientDataE; const aName: string): TStringSTList;
begin
  case IndexStr(aName, cVmlFormulas) of
    0: Result := aData.FmlaLink;
    1: Result := aData.FmlaRange;
    2: Result := aData.FmlaPict;
    3: Result := aData.FmlaGroup;
  else
    Result := aData.FmlaTxbx;
  end;
end;

// the controls and camera pictures of the VML drawing, in groups too
procedure TVmlPlaces.AddControlShapes;
begin
  var drawing: TVmlDrawing := fBook.Package.Part<TVmlDrawing>(fPart);
  if drawing = nil then
    Exit;
  var found: TList<TXmlite> := TList<TXmlite>.Create;
  var seen: TDictionary<TBasite, boolean> := TDictionary<TBasite, boolean>.Create;
  try
    for var item: TBasite in drawing.XmlAny do
      if item is TShapeE then // most are notes: no walk of each
        for var data: TClientDataE in TShapeE(item).ClientData do
          found.Add(data)
      else
        FindObjects(item, [TClientDataE], found, seen);
    for var data: TXmlite in found do
      for var name: string in cVmlFormulas do
      begin
        var formulas: TStringSTList := VmlFormulas(TClientDataE(data), name);
        for var index: integer := 0 to formulas.Count - 1 do
          AddOwn(fPart, data, name, string(formulas[index]).Trim, index);
      end;
  finally
    seen.Free;
    found.Free;
  end;
end;

procedure TVmlPlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  var site: TSite := fSites[aFormula.Item];
  if site.Part = '' then
    fStore.Objects(True)
  else if not Edits(site, aFormula) then
    Exit;
  if site.Index >= 0 then
    WriteKept(site, aFormula.Now)
  else if site.Owner is TFormControl then
    site.Owner.XmlAttributes[site.Name] := aFormula.Now
  else if site.Owner is TClientDataE then
    VmlFormulas(TClientDataE(site.Owner), site.Name)[site.Kept.Start] := aFormula.Now
  else if site.Name = 'linkedCell' then
    TControlPrCT(site.Owner).LinkedCell := aFormula.Now
  else
    TControlPrCT(site.Owner).ListFillRange := aFormula.Now;
end;

function TVmlPlaces.Say(aFormula: TFormulaPlace; const aWhat: string): string;
begin
  Result := Format('the cells %s of a control on %s %s', [aFormula.Was, fName, aWhat]);
end;

procedure TVmlPlaces.List;
begin
  FindPart;
  if fPart = '' then
    Exit;
  var drawing: TVmlDrawing := fBook.Package.Part<TVmlDrawing>(fPart);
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
procedure TVmlPlaces.Moved(aPlace: TPlace);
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

procedure TVmlPlaces.Gone(aPlace: TPlace);
begin
  fBook.Package.EditPart<TVmlDrawing>(fPart).XmlAny.Delete(aPlace.Item);
  fRemoved := True;
end;

// a note's box with its cell, aBy rows or columns on, and measured again
procedure TVmlPlaces.MoveBox(aShape: TShapeE; aByRows: boolean; aBy: integer);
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

procedure TVmlPlaces.Written;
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

// past the next start tag, False: no more; aName: '' for an empty element; aFormulas: with its attributes that are formulas
function NextStartTag(var aCursor: PChar; aText, aFinish: PChar; out aName: string; var aFormulas: TArray<TKeptFormula>): boolean;
const
  // the cell a shape shows, a camera picture's cells, an ActiveX control's
  cKeptAttributes: array[0 .. 3] of string = ('textlink', 'cellRange', 'linkedCell', 'listFillRange');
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
        for var known: string in cKeptAttributes do
          if (attribute.ValueSize > 0) and (attribute.NameSize = known.Length) and
            CompareMem(attribute.Name, PChar(known), known.Length * SizeOf(Char)) then
          begin
            var kept: TKeptFormula;
            kept.Start := attribute.Value - aText;
            kept.Count := attribute.ValueSize;
            kept.InAttribute := True;
            var value: string;
            SetString(value, attribute.Value, attribute.ValueSize);
            if TReaderXmlite.UnescapeText(value, kept.Text) then
              aFormulas := aFormulas + [kept];
          end;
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
  var escaped: string := TWriterXmlite.EscapeText(aText);
  if InAttribute then
    escaped := escaped.Replace('"', '&quot;').Replace('''', '&apos;');
  Result := aXml.Substring(0, Start) + escaped + aXml.Substring(Start + Count);
end;

function KeptFormulas(const aXml: string): TArray<TKeptFormula>;
begin
  Result := nil;
  var cursor: PChar := PChar(aXml);
  var finish: PChar := cursor + aXml.Length;
  var name: string;
  while NextStartTag(cursor, PChar(aXml), finish, name, Result) do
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
    kept.InAttribute := False;
    if TReaderXmlite.UnescapeText(aXml.Substring(kept.Start, kept.Count), kept.Text) then
      Result := Result + [kept];
  end;
end;

constructor TKeptPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet);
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

procedure TKeptPlaces.AddOwn(const aPart: string; aOwner: TXmlite; const aName, aText: string; aIndex: integer);
begin
  var site: TSite := Default(TSite);
  site.Part := aPart;
  site.Owner := aOwner;
  site.Index := cOwn;
  site.Kept.Start := aIndex; // of several the same
  site.Name := aName;
  AddFormula(aOwner, fSites.Add(site), aText);
end;

procedure TKeptPlaces.AddLink(const aPart: string; aOwner: TXmlite; const aName, aLink: string; aIndex: integer);
begin
  var first: integer := Ord(aLink.StartsWith('#'));
  var last: integer := aLink.LastIndexOf('!');
  if last <= first then // a name, an address of its own sheet
    Exit;
  var site: TSite := Default(TSite);
  site.Part := aPart;
  site.Owner := aOwner;
  site.Index := aIndex;
  site.Name := aName;
  site.Kept.Start := first;
  site.Kept.Count := last - first;
  var sheet: string := aLink.Substring(first, last - first);
  if (sheet.Length > 1) and sheet.StartsWith('''') and sheet.EndsWith('''') then
    sheet := sheet.Substring(1, sheet.Length - 2).Replace('''''', '''');
  AddSheetName(aOwner, fSites.Add(site), sheet);
end;

function TKeptPlaces.LinkNow(const aSite: TSite; const aLink, aSheet: string): string;
begin
  Result := aLink.Substring(0, aSite.Kept.Start) + TUtility.QuotedSheet(aSheet) + aLink.Substring(aSite.Kept.Start + aSite.Kept.Count);
end;

procedure TKeptPlaces.AddTargets(const aPart: string);
begin
  if Change.SheetNames = nil then
    Exit;
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(aPart, '/hyperlink') do
    if relationship.Target.StartsWith('#') then
      AddLink(aPart, nil, relationship.Id, relationship.Target, cTarget);
end;

// only what holds shapes is gone into, not what a shape is made of
procedure TKeptPlaces.AddShapes(const aPart: string; aObject: TBasite);
const
  cHolders: array[0 .. 8] of TXmliteClass = (TWsDrE, TTwoCellAnchorCT, TOneCellAnchorCT, TAbsoluteAnchorCT,
    ProRock.Xmlite.Schema.Ooxml.DmlSheet.TGroupShapeCT, TUserShapesE, TRelSizeAnchorCT, TAbsSizeAnchorCT,
    ProRock.Xmlite.Schema.Ooxml.DmlChartDraw.TGroupShapeCT);
begin
  if aObject is ProRock.Xmlite.Schema.Ooxml.DmlSheet.TShapeCT then
    AddOwn(aPart, TXmlite(aObject), '', ProRock.Xmlite.Schema.Ooxml.DmlSheet.TShapeCT(aObject).Textlink)
  else if aObject is ProRock.Xmlite.Schema.Ooxml.DmlChartDraw.TShapeCT then
    AddOwn(aPart, TXmlite(aObject), '', ProRock.Xmlite.Schema.Ooxml.DmlChartDraw.TShapeCT(aObject).Textlink);
  var holds: boolean := False;
  for var holder: TXmliteClass in cHolders do
    holds := holds or (aObject is holder);
  if not holds then
    Exit;
  AddKept(aPart, TXmlite(aObject)); // the camera pictures, their anchors too: mc:AlternateContent
  for var element: TProperty in aObject.Meta.Xmlite.Elements.Values do
    if element.PropertyType = TPropertyType.ptBasite then
      AddShapes(aPart, TPropertyBasite(element).ObjectPointer(aObject)^)
    else if element.PropertyType = TPropertyType.ptBasiteList then
    begin
      var list: TBasiteList := TPropertyBasiteList(element).ObjectPointer(aObject)^;
      if list <> nil then
        for var child: TBasite in list do
          AddShapes(aPart, child);
    end;
end;

procedure TKeptPlaces.AddDrawing(const aPart: string);
begin
  AddTargets(aPart);
  AddShapes(aPart, fBook.Package.Part<TWsDrE>(aPart));
end;

procedure TKeptPlaces.AddUserShapes(const aPart: string);
begin
  AddTargets(aPart);
  AddShapes(aPart, fBook.Package.Part<TUserShapesE>(aPart));
end;

function TKeptPlaces.Edits(const aSite: TSite; aFormula: TFormulaPlace): boolean;
begin
  Result := fBook.Package.EditExact(aSite.Part);
  if not Result then
    Note(Format('%s in %s kept as it was, for that part did not read whole', [aFormula.Was, aSite.Part]));
end;

procedure TKeptPlaces.WriteShape(const aSite: TSite; aFormula: TFormulaPlace);
begin
  if aSite.Index = cTarget then
  begin
    for var relationship: TRelationshipOoxml in fBook.Package.Relationships(aSite.Part) do
      if relationship.Id = aSite.Name then
        fBook.Package.SetTarget(aSite.Part, aSite.Name, LinkNow(aSite, relationship.Target, aFormula.Now));
  end
  else if not Edits(aSite, aFormula) then
    Exit
  else if aSite.Index >= 0 then
    WriteKept(aSite, aFormula.Now)
  else if aSite.Owner is ProRock.Xmlite.Schema.Ooxml.DmlSheet.TShapeCT then
    ProRock.Xmlite.Schema.Ooxml.DmlSheet.TShapeCT(aSite.Owner).Textlink := aFormula.Now
  else
    ProRock.Xmlite.Schema.Ooxml.DmlChartDraw.TShapeCT(aSite.Owner).Textlink := aFormula.Now;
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

function TExtensionPlaces.Say(aFormula: TFormulaPlace; const aWhat: string): string;
begin
  Result := Format('a formula of %s''s extensions %s (%s)', [fName, aWhat, aFormula.Was]);
end;

class function TChartPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frBook;
end;

// the charts of every sheet's and chart sheet's drawings (but a deleted sheet's)
procedure TChartPlaces.ChartParts(aCharts, aExcel2016: TList<string>);

  procedure AddNew(aParts: TList<string>; const aPart: string);
  begin
    if (aPart <> '') and not aParts.Contains(aPart) then
      aParts.Add(aPart);
  end;

begin
  var package: TPackageOoxml := fBook.Package;
  var drawings: TList<string> := TList<string>.Create;
  try
    for var owner: TRelationshipOoxml in package.Relationships(fBook.WorkbookPart) do
      if (owner.&Type.EndsWith(cWorksheet) or owner.&Type.EndsWith(cChartsheet)) and (owner.Part <> '') and
        not (fSheetGone and (owner.Part = fStore.Part)) then
        for var relationship: TRelationshipOoxml in package.Relationships(owner.Part, cDrawing) do
          AddNew(drawings, relationship.Part);
    for var drawing: string in drawings do
      for var relationship: TRelationshipOoxml in package.Relationships(drawing) do
        if relationship.&Type.EndsWith(cChartEx) then
          AddNew(aExcel2016, relationship.Part)
        else if relationship.&Type.EndsWith(cChart) then
          AddNew(aCharts, relationship.Part);
  finally
    drawings.Free;
  end;
end;

// a pivot chart's table, [Book.xlsx]Sheet!PivotTable1, never in quotes: with another sheet's name Excel loses the table
procedure TChartPlaces.ListPivot(const aPart: string; aSource: TPivotSourceCT);
begin
  var name: string := aSource.Name;
  var site: TSite := Default(TSite);
  site.Part := aPart;
  site.Owner := aSource;
  site.Index := cPivotSheet;
  site.Kept.Start := name.IndexOf(']') + 1;
  site.Kept.Count := name.LastIndexOf('!') - site.Kept.Start;
  AddSheetName(aSource, fSites.Add(site), name.Substring(site.Kept.Start, site.Kept.Count)); // '' without a !
end;

procedure TChartPlaces.ListChart(const aPart: string);
begin
  var chart: TChartSpaceE := fBook.Package.Part<TChartSpaceE>(aPart);
  if chart = nil then
  begin
    Refuse(Format('a chart that does not read (%s)', [aPart]));
    Exit;
  end;
  if chart.IsPresent('PivotSource') then
    ListPivot(aPart, chart.PivotSource);
  var found: TList<TXmlite> := TList<TXmlite>.Create;
  var seen: TDictionary<TBasite, boolean> := TDictionary<TBasite, boolean>.Create;
  try
    FindObjects(chart, [TNumRefCT, TStrRefCT, TMultiLvlStrRefCT, TExtensionCT], found, seen);
    for var reference: TXmlite in found do
      if reference is TExtensionCT then
        AddKept(aPart, reference)
      else
      begin
        var site: TSite := Default(TSite);
        site.Part := aPart;
        site.Owner := reference;
        site.Index := cOwn;
        AddFormula(reference, fSites.Add(site), ChartFormula(reference));
      end;
  finally
    seen.Free;
    found.Free;
  end;
end;

// Excel's name cells through hidden defined names (_xlchart.v1.0), other programs' by themselves; no cached points there that Excel keeps
procedure TChartPlaces.ListChartEx(const aPart: string);
begin
  var chart: TChartEx := fBook.Package.Part<TChartEx>(aPart);
  if chart <> nil then
    AddKept(aPart, chart);
end;

procedure TChartPlaces.ListFormulas;
begin
  var package: TPackageOoxml := fBook.Package;
  var charts: TList<string> := TList<string>.Create;
  var excel2016: TList<string> := TList<string>.Create;
  try
    ChartParts(charts, excel2016);
    for var part: string in charts do
      ListChart(part);
    fCharts := fSites.Count;
    for var part: string in excel2016 do
      ListChartEx(part);
    charts.AddRange(excel2016);
    for var part: string in charts do
      for var relationship: TRelationshipOoxml in package.Relationships(part, '/chartUserShapes') do
        AddUserShapes(relationship.Part);
    for var sheet: TRelationshipOoxml in package.Relationships(fBook.WorkbookPart, cChartsheet) do
      for var relationship: TRelationshipOoxml in package.Relationships(sheet.Part, cDrawing) do
        AddDrawing(relationship.Part);
  finally
    excel2016.Free;
    charts.Free;
  end;
end;

// its cached points follow their cells
procedure TChartPlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  var site: TSite := fSites[aFormula.Item];
  if aFormula.Item >= fCharts then
  begin
    WriteShape(site, aFormula);
    Exit;
  end;
  fBook.Package.EditPart<TChartSpaceE>(site.Part);
  if site.Index >= 0 then
  begin
    WriteKept(site, aFormula.Now);
    Exit;
  end;
  if site.Index = cPivotSheet then
  begin
    var source: TPivotSourceCT := TPivotSourceCT(site.Owner);
    var name: string := source.Name;
    source.Name := name.Substring(0, site.Kept.Start) + aFormula.Now + name.Substring(site.Kept.Start + site.Kept.Count);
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

function TChartPlaces.Say(aFormula: TFormulaPlace; const aWhat: string): string;
begin
  var part: string := fSites[aFormula.Item].Part;
  if aFormula.Item >= fCharts then
    Result := Format('the cells %s named in %s %s', [aFormula.Was, part, aWhat])
  else if fSites[aFormula.Item].Index >= 0 then
    Result := Format('a formula of the chart %s %s (%s)', [part, aWhat, aFormula.Was])
  else
    Result := Format('the formula %s of the chart %s %s', [aFormula.Was, part, aWhat]);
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

function TNamePlaces.Say(aFormula: TFormulaPlace; const aWhat: string): string;
begin
  Result := Format('the defined name %s %s', [TDefinedNameCT(aFormula.Owner).Name, aWhat]);
end;

class function TXlsxKinds.OnSheet(aStore: TXlsxSheet; aKind: TXlsxPlacesClass): boolean;
begin
  var sheet: TWorksheetE := aStore.Objects(False);
  for var index: integer := Low(cElements) to High(cElements) do // asked at every change: no line of the registry is copied
    if (cElements[index].Places = aKind) and sheet.IsPresent(cElements[index].Name) then
      Exit(True);
  Result := False;
end;

class function TXlsxKinds.Has(aBook: TXlsxBook; aStore: TXlsxSheet; aKind: TXlsxPlacesClass): boolean;
begin
  Result := True;
  if OnSheet(aStore, aKind) then
    Exit;
  var package: TPackageOoxml := aBook.Package;
  for var index: integer := Low(cParts) to High(cParts) do
    if (cParts[index].Places = aKind) and ((package.Relationships(aStore.Part, '/' + cParts[index].Name) <> nil) or
      (package.Relationships(aBook.WorkbookPart, '/' + cParts[index].Name) <> nil)) then
      Exit;
  Result := False;
end;

class function TXlsxKinds.Places: TArray<TXlsxPlacesClass>;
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

function KnownKinds(const aKinds: array of TKnownKind): TArray<TKnownKind>;
begin
  SetLength(Result, Length(aKinds));
  for var i := 0 to High(aKinds) do
    Result[i] := aKinds[i];
end;

class function TXlsxKinds.Elements: TArray<TKnownKind>;
begin
  Result := KnownKinds(cElements);
end;

class function TXlsxKinds.Parts: TArray<TKnownKind>;
begin
  Result := KnownKinds(cParts);
end;

class function TXlsxKinds.Things: TArray<TKnownThing>;
begin
  SetLength(Result, Length(cThings));
  for var i := 0 to High(cThings) do
    Result[i] := cThings[i];
end;

class function TXlsxKinds.Names: TXlsxPlacesClass;
begin
  Result := TNamePlaces;
end;

class function TXlsxKinds.PivotSources: TXlsxPlacesClass;
begin
  Result := TPivotSourcePlaces;
end;

end.
