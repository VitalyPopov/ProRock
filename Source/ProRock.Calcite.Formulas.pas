unit ProRock.Calcite.Formulas;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.Generics.Collections, ProRock.Calcite.Utility, ProRock.Calcite.Bands;

// Excel's A1 formula text (without the =) as a file stores it; False with aWhy when Excel would refuse the file; aNames: for StoredTables
function StoredFormula(const aFormula: string; out aResult, aWhy, aUnknown: string; out aNames: boolean): boolean;

type
  // what a change does to a prefix or a table's reference: nothing, gone (#REF!), another text (a 3-D range's end moved inward, a new name)
  TPrefixChange = (pcSame, pcGone, pcMoved);

  // a sheet by its name as a formula writes it, unquoted, in any case, '': the formula's own; nil: none of its lines moved
  TLinesOfSheet = function(const aSheet: string): TSheetMap of object;

  // tables and their columns, or sheets, renamed: each one's name in the formulas asked, its name now
  TRenames = class
  private type
    TRenamed = class
      Was, Now: string; // the same: only columns of the table were renamed
      Columns: TRenames; // nil: none
      destructor Destroy; override;
    end;
  private
    fNames: TObjectDictionary<string, TRenamed>;
    function Add(const aWas, aNow: string): TRenamed;
    procedure Take(const aWas, aNow: string);
  public
    constructor Create;
    destructor Destroy; override;
    // the table (sheet) aTable, or its column aColumn, by the names so far; two renames in a row are one, from the first name to the last
    procedure Rename(const aTable, aColumn, aNow: string);
    // False: it has the name it had
    function Find(const aTable: string; out aNow: string): boolean;
    // Table[...] with the names now, False: the same
    function Change(const aTable, aBrackets: string; out aText: string): boolean;
    // False: aText, which does not read, names none of the tables for sure
    function MayBeIn(const aText: string): boolean;
  end;

  // a table that becomes plain cells: the addresses its references stand for
  TTableCells = class
  private
    fName, fSheet: string;
    fParts: TJoinedPart;
    fColumns: TArray<string>;
    function ColumnOf(const aName: string): integer;
  public
    // aParts: where the table stands, a header or totals row not shown is none; aColumns: its columns' names in order
    constructor Create(const aSheet, aName: string; const aParts: TJoinedPart; const aColumns: TArray<string>);
    // what Table[...] is, #REF! for no such column or row; aRow: the formula's for [@...], aInCell: a cell's, #VALUE! off the data rows
    function Text(const aBrackets: string; aRow: integer; aInCell: boolean): string;
    property Name: string read fName;
    property Sheet: string read fSheet;
  end;

  // a change as a formula's text takes it: lines of a sheet moved, a sheet or tables gone or renamed; or all since the file
  TFormulaMap = record
    Sheet: string; // whose rows or columns moved, or the one deleted
    Lines: TSheetMap; // its rows and columns, borrowed; nil: none moved
    SheetGone: boolean;
    Sheets: TArray<string>; // a sheet deleted: the worksheets in order, it among them (chart sheets end no 3-D range)
    // tables (Sales) and table columns (Sales[Q1]) gone: Excel writes #REF! for what names them
    GoneTables: TArray<string>;
    Names: TRenames; // tables and columns renamed, borrowed; nil: none
    SheetNames: TRenames; // sheets renamed, borrowed; nil: none
    Cells: TTableCells; // a table that becomes cells, borrowed; nil: none
    Row: integer; // the formula's, for Cells
    InCell: boolean; // it is a cell's, for Cells
    OnSheet: boolean; // a reference without a sheet's name is on Sheet: the formula is there
    InName: boolean; // the formula is a defined name's
    LinesOf: TLinesOfSheet; // every sheet's moves since the file; Sheet and Lines tell nothing then
    class function Moved(const aSheet: string; aLines: TSheetMap; const aGoneTables: TArray<string> = nil): TFormulaMap; static;
    class function SheetDeleted(const aSheet: string; const aSheets: TArray<string>;
      const aGoneTables: TArray<string> = nil): TFormulaMap; static;
    // aNames: aSheet's new name
    class function SheetRenamed(const aSheet: string; aNames: TRenames): TFormulaMap; static;
    // tables of aSheet deleted with nothing moved
    class function TablesDeleted(const aSheet: string; const aTables: TArray<string>): TFormulaMap; static;
    class function TablesRenamed(const aSheet: string; aNames: TRenames): TFormulaMap; static;
    class function TableToCells(aCells: TTableCells): TFormulaMap; static;
    // a formula as the file has it through every move since, on any sheet, and the names now; aLinesOf is asked by the file's
    class function SinceFile(const aLinesOf: TLinesOfSheet; aNames: TRenames = nil; aSheetNames: TRenames = nil): TFormulaMap; static;
    // a sheet or tables are gone, renamed or cells now: a formula that names no cell may change too
    function ChangesNames: boolean;
    // what the references after a prefix go through, nil: they stay; aPrefix as written before its !, '' for none
    function LinesFor(const aPrefix: string): TSheetMap;
    // a sheet deleted or renamed: what becomes of a prefix (as LinesFor takes it), aText the new one (Data:Mid, 'A b:Last')
    function PrefixChange(const aPrefix: string; out aText: string): TPrefixChange;
    // a reference through its sheet's lines: False for #REF!, aText '' when it stays as written
    function Map(aLines: TSheetMap; const aReference: TReference; out aText: string): boolean;
    // what becomes of Table[...] (aBrackets with its [ and ]), aText the whole new one
    function TableChange(const aTable, aBrackets: string; out aText: string): TPrefixChange;
  private
    function RenamedPrefix(const aName: string; out aText: string): boolean;
    function TableGone(const aTable, aBrackets: string): boolean;
    function MovedEnds(aAxis: TBandMap; const aReference: TReference; var aEnd, aEnd2: integer; aFixed, aFixed2: boolean;
      aAcross, aAcross2: integer): boolean;
  end;

type
  // a formula through a change
  TShiftedFormula = record
    Text: string; // as it was when it does not read
    Why: string; // why it does not read
    NamesCell: boolean; // False: it reads and names no cell for sure
    Lost: string; // a table's own delete: the first reference it takes that is not the table's, as written, '' none
    BookNames: TArray<string>; // a sheet deleted: the names it went through that sheet for, the workbook's now (Total of [0]!Total)
  end;

  // a sheet's waiting formulas for a table's own deletes: where the references stand that one may take, found once, in the file's numbers
  TLooseReferences = class
  private type
    TSpan = record
      First, Last: integer;
    end;
  private
    fFound, fByRows: boolean;
    fSheet: string;
    fLines: TSheetMap; // that sheet's: two sheets may have taken each other's names since
    fAcrossFirst, fAcrossLast: integer; // the table's, across the lines deleted
    fSpans: TList<TSpan>;
  public
    constructor Create;
    destructor Destroy; override;
    // other formulas wait, or other lines are the file's
    procedure Clear;
    // for the table of aMap's change, aLines: its sheet's since the file; False: Add each formula first
    function Found(const aMap: TFormulaMap; aLines: TSheetMap): boolean;
    // aFormula: by the names now (TWaitingFormulas.Named)
    procedure Add(const aFormula: string; const aMap: TFormulaMap);
    // False: the change takes none of them for sure
    function MayGo(const aMap: TFormulaMap; aLines: TSheetMap): boolean;
  end;

  // a workbook's formulas in rows without objects yet: they stay as the file has them, what changed since is asked for them
  TWaitingFormulas = class
  private
    fLinesOf: TLinesOfSheet;
    fOwn: TSheetMap;
    fNames: TRenames; // nil: no table, no column was renamed
    fSheetNames: TRenames; // nil: no sheet was
    fMoved: boolean;
    fChange: integer;
    function LinesInFile(const aSheet: string): TSheetMap;
  public
    destructor Destroy; override;
    // a sheet's lines since the file, by its name now, '' the asking formula's own
    function LinesFor(const aSheet: string): TSheetMap;
    // a formula of the file, on a sheet of aOwn's lines, as it is now
    function Now(const aText: string; aOwn: TSheetMap): string;
    // the same with the names alone, the sheets' and the tables': where one is looked for by its name now
    function Named(const aText: string): string;
    // a sheet's lines moved
    procedure Taken;
    // a table, or its column aColumn
    procedure TableRenamed(const aTable, aColumn, aNow: string);
    // LinesOf is asked for it by the new name from then on
    procedure SheetRenamed(const aSheet, aNow: string);
    // a change is over, whether its lines moved or not
    procedure Close;
    // the worksheet's lines by its name
    property LinesOf: TLinesOfSheet write fLinesOf;
    // lines moved or a sheet, a table or a column was renamed since the file
    property Moved: boolean read fMoved;
    // what a sheet listed its formulas for: another number once lines moved or the change is over
    property Change: integer read fChange;
  end;

// its references changed by aMap; False: it does not read as pieces
function ShiftFormula(const aFormula: string; const aMap: TFormulaMap; out aShifted: TShiftedFormula): boolean;

// aMap, a table's own delete, may take a reference that is not the table's from a formula filled from aFirst to aLast (one alone: the same)
function MayLose(const aFirst, aLast: string; const aMap: TFormulaMap): boolean;

// a formula as Excel fills it: False as ShiftFormula; aUnnamed: as a sort moves a row, the references with a sheet's name kept
function FillFormula(const aFormula: string; aRows, aColumns: integer; out aResult, aWhy: string;
  aUnnamed: boolean = False): boolean;

// False: it reads and names no cell for sure
function MayNameCell(const aFormula: string): boolean;

// all moves at once change it as one after another do; aLastRow, aLastColumn: raised to where its ranges end
function MayWait(const aFormula: string; var aLastRow, aLastColumn: integer): boolean;

// a reference to single rows or columns, aWas moved to aNow: each cell's index in the new one (-1: gone), its count; else False
function MovedCells(const aWas, aNow: string; const aMap: TFormulaMap; out aIndexes: TArray<integer>; out aCount: integer): boolean;

// a column's name with the brackets of a reference to it alone, as a file holds them: [Qty], [a'#b], [[ lead]]
function ColumnBrackets(const aName: string): string;

// a stored formula as Excel's Formula shows it (prefixes dropped); as it is when it does not read
function ShownFormula(const aStored: string): string;

type
  TTableTest = reference to function(const aTable: string): boolean;
  TTableColumnTest = reference to function(const aTable, aColumn: string): boolean;

// table references as a file holds them: Sales is Sales[], [@Qty] Sales[[#This Row],[Qty]], a nameless one takes aTable ('' - False, aWhy)
function StoredTables(const aFormula, aTable: string; const aIsTable: TTableTest; const aIsColumn: TTableColumnTest;
  out aResult, aWhy: string): boolean;

implementation

uses System.SysUtils, System.StrUtils, System.Math, System.Character, System.Generics.Defaults;

type
  // one of Excel's functions: its argument counts, its stored prefix, the arguments that must be references, whether it may give one
  TExcelFunction = record
    Name: string;
    Min, Max, Paired, Prefix: byte;
    References: string;
    ReferenceResult: boolean;
  end;

const
  cErrors: array [0 .. 9] of string = ('#NULL!', '#DIV/0!', '#VALUE!', '#REF!', '#NAME?', '#NUM!', '#N/A', '#GETTING_DATA',
    '#SPILL!', '#CALC!');
  cParameterPrefix = '_xlpm.';
  cFunctionPrefixes: array [0 .. 2] of string = ('', '_xlfn.', '_xlfn._xlws.');
  // Excel's functions, made from Excel itself (each count tried, a saved file read): not edited by hand
  cFunctionCount = 518;
  cLetFunction = 277;
  cLambdaFunction = 270;
  {$REGION 'Excel functions'}
  cFunctions: array [0 .. cFunctionCount - 1] of TExcelFunction = (
  (Name: 'ABS'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ACCRINT'; Min: 6; Max: 8; Paired: 8; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ACCRINTM'; Min: 4; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ACOS'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ACOSH'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ACOT'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'ACOTH'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'ADDRESS'; Min: 2; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'AGGREGATE'; Min: 3; Max: 254; Paired: 254; Prefix: 1; References: 'vvvvrrr'; ReferenceResult: False),
  (Name: 'AMORDEGRC'; Min: 6; Max: 7; Paired: 7; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'AMORLINC'; Min: 6; Max: 7; Paired: 7; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'AND'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ARABIC'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'AREAS'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: 'r'; ReferenceResult: False),
  (Name: 'ARRAYTOTEXT'; Min: 1; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'ASC'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ASIN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ASINH'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ATAN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ATAN2'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ATANH'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'AVEDEV'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'AVERAGE'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'AVERAGEA'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'AVERAGEIF'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: 'rvr'; ReferenceResult: False),
  (Name: 'AVERAGEIFS'; Min: 3; Max: 255; Paired: 3; Prefix: 0; References: 'rrvrvrv'; ReferenceResult: False),
  (Name: 'BAHTTEXT'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'BASE'; Min: 2; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'BESSELI'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'BESSELJ'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'BESSELK'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'BESSELY'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'BETA.DIST'; Min: 4; Max: 6; Paired: 6; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'BETADIST'; Min: 3; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'BETAINV'; Min: 3; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'BIN2DEC'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'BIN2HEX'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'BIN2OCT'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'BINOM.DIST'; Min: 4; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'BINOM.DIST.RANGE'; Min: 3; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'BINOM.INV'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'BINOMDIST'; Min: 4; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'BITAND'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'BITLSHIFT'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'BITOR'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'BITRSHIFT'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'BITXOR'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'BYCOL'; Min: 1; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'BYROW'; Min: 1; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CALL'; Min: 1; Max: 0; Paired: 0; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CEILING'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CEILING.MATH'; Min: 1; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CEILING.PRECISE'; Min: 1; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CELL'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: 'vr'; ReferenceResult: False),
  (Name: 'CHAR'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CHIDIST'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CHIINV'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CHISQ.DIST'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CHISQ.DIST.RT'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CHISQ.INV'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CHISQ.INV.RT'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CHISQ.TEST'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CHITEST'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CHOOSE'; Min: 2; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: True),
  (Name: 'CHOOSECOLS'; Min: 2; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CHOOSEROWS'; Min: 2; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CLEAN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CODE'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COLUMN'; Min: 0; Max: 1; Paired: 1; Prefix: 0; References: 'r'; ReferenceResult: False),
  (Name: 'COLUMNS'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COMBIN'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COMBINA'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'COMPLEX'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CONCAT'; Min: 1; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CONCATENATE'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CONFIDENCE'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CONFIDENCE.NORM'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CONFIDENCE.T'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CONVERT'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CORREL'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COS'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COSH'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COT'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'COTH'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'COUNT'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COUNTA'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COUNTBLANK'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: 'r'; ReferenceResult: False),
  (Name: 'COUNTIF'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: 'rv'; ReferenceResult: False),
  (Name: 'COUNTIFS'; Min: 2; Max: 254; Paired: 2; Prefix: 0; References: 'rvrvrv'; ReferenceResult: False),
  (Name: 'COUPDAYBS'; Min: 3; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COUPDAYS'; Min: 3; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COUPDAYSNC'; Min: 3; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COUPNCD'; Min: 3; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COUPNUM'; Min: 3; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COUPPCD'; Min: 3; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COVAR'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'COVARIANCE.P'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'COVARIANCE.S'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CRITBINOM'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CSC'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CSCH'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'CUBEKPIMEMBER'; Min: 3; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CUBEMEMBER'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CUBEMEMBERPROPERTY'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CUBERANKEDMEMBER'; Min: 3; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CUBESET'; Min: 2; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CUBESETCOUNT'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CUBEVALUE'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CUMIPMT'; Min: 6; Max: 6; Paired: 6; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'CUMPRINC'; Min: 6; Max: 6; Paired: 6; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DATE'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DATEDIF'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DATEVALUE'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DAVERAGE'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: 'rvv'; ReferenceResult: False),
  (Name: 'DAY'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DAYS'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'DAYS360'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DB'; Min: 4; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DBCS'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DCOUNT'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: 'rvv'; ReferenceResult: False),
  (Name: 'DCOUNTA'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: 'rvv'; ReferenceResult: False),
  (Name: 'DDB'; Min: 4; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DEC2BIN'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DEC2HEX'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DEC2OCT'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DECIMAL'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'DEGREES'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DELTA'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DETECTLANGUAGE'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'DEVSQ'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DGET'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: 'rvv'; ReferenceResult: False),
  (Name: 'DISC'; Min: 4; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DMAX'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: 'rvv'; ReferenceResult: False),
  (Name: 'DMIN'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: 'rvv'; ReferenceResult: False),
  (Name: 'DOLLAR'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DOLLARDE'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DOLLARFR'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DPRODUCT'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: 'rvv'; ReferenceResult: False),
  (Name: 'DROP'; Min: 2; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: True),
  (Name: 'DSTDEV'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: 'rvv'; ReferenceResult: False),
  (Name: 'DSTDEVP'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: 'rvv'; ReferenceResult: False),
  (Name: 'DSUM'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: 'rvv'; ReferenceResult: False),
  (Name: 'DURATION'; Min: 5; Max: 6; Paired: 6; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'DVAR'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: 'rvv'; ReferenceResult: False),
  (Name: 'DVARP'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: 'rvv'; ReferenceResult: False),
  (Name: 'EDATE'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'EFFECT'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ENCODEURL'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'EOMONTH'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ERF'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ERF.PRECISE'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'ERFC'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ERFC.PRECISE'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'ERROR.TYPE'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'EUROCONVERT'; Min: 0; Max: 254; Paired: 254; Prefix: 0; References: ''; ReferenceResult: True),
  (Name: 'EVEN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'EXACT'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'EXP'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'EXPAND'; Min: 2; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'EXPON.DIST'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'EXPONDIST'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'F.DIST'; Min: 4; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'F.DIST.RT'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'F.INV'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'F.INV.RT'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'F.TEST'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'FACT'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FACTDOUBLE'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FALSE'; Min: 0; Max: 0; Paired: 0; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FDIST'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FILTER'; Min: 2; Max: 3; Paired: 3; Prefix: 2; References: ''; ReferenceResult: False),
  (Name: 'FILTERXML'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'FINV'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FISHER'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FISHERINV'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FIXED'; Min: 1; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FLOOR'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FLOOR.MATH'; Min: 1; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'FLOOR.PRECISE'; Min: 1; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'FORECAST'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FORECAST.ETS'; Min: 3; Max: 6; Paired: 6; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'FORECAST.ETS.CONFINT'; Min: 3; Max: 7; Paired: 7; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'FORECAST.ETS.SEASONALITY'; Min: 2; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'FORECAST.ETS.STAT'; Min: 3; Max: 6; Paired: 6; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'FORECAST.LINEAR'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'FORMULATEXT'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: 'r'; ReferenceResult: False),
  (Name: 'FREQUENCY'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FTEST'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FV'; Min: 3; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'FVSCHEDULE'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'GAMMA'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'GAMMA.DIST'; Min: 4; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'GAMMA.INV'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'GAMMADIST'; Min: 4; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'GAMMAINV'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'GAMMALN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'GAMMALN.PRECISE'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'GAUSS'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'GCD'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'GEOMEAN'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'GESTEP'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'GETPIVOTDATA'; Min: 2; Max: 254; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'GROUPBY'; Min: 3; Max: 8; Paired: 8; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'GROWTH'; Min: 1; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'HARMEAN'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'HEX2BIN'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'HEX2DEC'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'HEX2OCT'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'HLOOKUP'; Min: 3; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'HOUR'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'HSTACK'; Min: 1; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'HYPERLINK'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'HYPGEOM.DIST'; Min: 5; Max: 5; Paired: 5; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'HYPGEOMDIST'; Min: 4; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IF'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: True),
  (Name: 'IFERROR'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IFNA'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'IFS'; Min: 2; Max: 254; Paired: 2; Prefix: 1; References: ''; ReferenceResult: True),
  (Name: 'IMABS'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMAGE'; Min: 1; Max: 5; Paired: 5; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'IMAGINARY'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMARGUMENT'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMCONJUGATE'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMCOS'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMCOSH'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'IMCOT'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'IMCSC'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'IMCSCH'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'IMDIV'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMEXP'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMLN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMLOG10'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMLOG2'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMPOWER'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMPRODUCT'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMREAL'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMSEC'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'IMSECH'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'IMSIN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMSINH'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'IMSQRT'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMSUB'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMSUM'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IMTAN'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'INDEX'; Min: 2; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: True),
  (Name: 'INDIRECT'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: True),
  (Name: 'INFO'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'INT'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'INTERCEPT'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'INTRATE'; Min: 4; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IPMT'; Min: 4; Max: 6; Paired: 6; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'IRR'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISBLANK'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISERR'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISERROR'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISEVEN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISFORMULA'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: 'r'; ReferenceResult: False),
  (Name: 'ISLOGICAL'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISNA'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISNONTEXT'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISNUMBER'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISO.CEILING'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISODD'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISOMITTED'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'ISOWEEKNUM'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'ISPMT'; Min: 4; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISREF'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ISTEXT'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'JIS'; Min: 0; Max: 254; Paired: 254; Prefix: 0; References: ''; ReferenceResult: True),
  (Name: 'KURT'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LAMBDA'; Min: 1; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: True),
  (Name: 'LARGE'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LCM'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LEFT'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LEFTB'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LEN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LENB'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LET'; Min: 3; Max: 253; Paired: 3; Prefix: 1; References: ''; ReferenceResult: True),
  (Name: 'LINEST'; Min: 1; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LOG'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LOG10'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LOGEST'; Min: 1; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LOGINV'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LOGNORM.DIST'; Min: 4; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'LOGNORM.INV'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'LOGNORMDIST'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LOOKUP'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'LOWER'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MAKEARRAY'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'MAP'; Min: 2; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'MATCH'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MAX'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MAXA'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MAXIFS'; Min: 3; Max: 253; Paired: 3; Prefix: 1; References: 'rrvrvrv'; ReferenceResult: False),
  (Name: 'MDETERM'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MDURATION'; Min: 5; Max: 6; Paired: 6; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MEDIAN'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MID'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MIDB'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MIN'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MINA'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MINIFS'; Min: 3; Max: 253; Paired: 3; Prefix: 1; References: 'rrvrvrv'; ReferenceResult: False),
  (Name: 'MINUTE'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MINVERSE'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MIRR'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MMULT'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MOD'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MODE'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MODE.MULT'; Min: 1; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'MODE.SNGL'; Min: 1; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'MONTH'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MROUND'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MULTINOMIAL'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'MUNIT'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'N'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NA'; Min: 0; Max: 0; Paired: 0; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NEGBINOM.DIST'; Min: 4; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'NEGBINOMDIST'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NETWORKDAYS'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NETWORKDAYS.INTL'; Min: 2; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NOMINAL'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NORM.DIST'; Min: 4; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'NORM.INV'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'NORM.S.DIST'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'NORM.S.INV'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'NORMDIST'; Min: 4; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NORMINV'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NORMSDIST'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NORMSINV'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NOT'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NOW'; Min: 0; Max: 0; Paired: 0; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NPER'; Min: 3; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NPV'; Min: 2; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'NUMBERVALUE'; Min: 1; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'OCT2BIN'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'OCT2DEC'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'OCT2HEX'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ODD'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ODDFPRICE'; Min: 8; Max: 9; Paired: 9; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ODDFYIELD'; Min: 8; Max: 9; Paired: 9; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ODDLPRICE'; Min: 7; Max: 8; Paired: 8; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ODDLYIELD'; Min: 7; Max: 8; Paired: 8; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'OFFSET'; Min: 3; Max: 5; Paired: 5; Prefix: 0; References: 'rvvvv'; ReferenceResult: True),
  (Name: 'OR'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PDURATION'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'PEARSON'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PERCENTILE'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PERCENTILE.EXC'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'PERCENTILE.INC'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'PERCENTOF'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'PERCENTRANK'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PERCENTRANK.EXC'; Min: 2; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'PERCENTRANK.INC'; Min: 2; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'PERMUT'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PERMUTATIONA'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'PHI'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'PHONETIC'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: 'r'; ReferenceResult: False),
  (Name: 'PI'; Min: 0; Max: 0; Paired: 0; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PIVOTBY'; Min: 4; Max: 11; Paired: 11; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'PMT'; Min: 3; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'POISSON'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'POISSON.DIST'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'POWER'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PPMT'; Min: 4; Max: 6; Paired: 6; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PRICE'; Min: 6; Max: 7; Paired: 7; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PRICEDISC'; Min: 4; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PRICEMAT'; Min: 5; Max: 6; Paired: 6; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PROB'; Min: 3; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PRODUCT'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PROPER'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'PV'; Min: 3; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'QUARTILE'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'QUARTILE.EXC'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'QUARTILE.INC'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'QUOTIENT'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'RADIANS'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'RAND'; Min: 0; Max: 0; Paired: 0; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'RANDARRAY'; Min: 0; Max: 5; Paired: 5; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'RANDBETWEEN'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'RANK'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: 'vrv'; ReferenceResult: False),
  (Name: 'RANK.AVG'; Min: 2; Max: 3; Paired: 3; Prefix: 1; References: 'vrv'; ReferenceResult: False),
  (Name: 'RANK.EQ'; Min: 2; Max: 3; Paired: 3; Prefix: 1; References: 'vrv'; ReferenceResult: False),
  (Name: 'RATE'; Min: 3; Max: 6; Paired: 6; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'RECEIVED'; Min: 4; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'REDUCE'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: True),
  (Name: 'REGEXEXTRACT'; Min: 2; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'REGEXREPLACE'; Min: 3; Max: 5; Paired: 5; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'REGEXTEST'; Min: 2; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'REGISTER.ID'; Min: 1; Max: 0; Paired: 0; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'REPLACE'; Min: 4; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'REPLACEB'; Min: 4; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'REPT'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'RIGHT'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'RIGHTB'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ROMAN'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ROUND'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ROUNDDOWN'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ROUNDUP'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'ROW'; Min: 0; Max: 1; Paired: 1; Prefix: 0; References: 'r'; ReferenceResult: False),
  (Name: 'ROWS'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'RRI'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'RSQ'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'RTD'; Min: 3; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SCAN'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'SEARCH'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SEARCHB'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SEC'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'SECH'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'SECOND'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SEQUENCE'; Min: 1; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'SERIESSUM'; Min: 4; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SHEET'; Min: 0; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'SHEETS'; Min: 0; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'SIGN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SIN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SINH'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SKEW'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SKEW.P'; Min: 1; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'SLN'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SLOPE'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SMALL'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SORT'; Min: 1; Max: 4; Paired: 4; Prefix: 2; References: ''; ReferenceResult: False),
  (Name: 'SORTBY'; Min: 2; Max: 253; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'SQRT'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SQRTPI'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'STANDARDIZE'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'STDEV'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'STDEV.P'; Min: 1; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'STDEV.S'; Min: 1; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'STDEVA'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'STDEVP'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'STDEVPA'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'STEYX'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'STOCKHISTORY'; Min: 2; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'SUBSTITUTE'; Min: 3; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SUBTOTAL'; Min: 2; Max: 255; Paired: 255; Prefix: 0; References: 'vrrrrr'; ReferenceResult: False),
  (Name: 'SUM'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SUMIF'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: 'rvr'; ReferenceResult: False),
  (Name: 'SUMIFS'; Min: 3; Max: 255; Paired: 3; Prefix: 0; References: 'rrvrvrv'; ReferenceResult: False),
  (Name: 'SUMPRODUCT'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SUMSQ'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SUMX2MY2'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SUMX2PY2'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SUMXMY2'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'SWITCH'; Min: 3; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: True),
  (Name: 'SYD'; Min: 4; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'T'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'T.DIST'; Min: 3; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'T.DIST.2T'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'T.DIST.RT'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'T.INV'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'T.INV.2T'; Min: 2; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'T.TEST'; Min: 4; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'TAKE'; Min: 2; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: True),
  (Name: 'TAN'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TANH'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TBILLEQ'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TBILLPRICE'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TBILLYIELD'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TDIST'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TEXT'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TEXTAFTER'; Min: 2; Max: 6; Paired: 6; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'TEXTBEFORE'; Min: 2; Max: 6; Paired: 6; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'TEXTJOIN'; Min: 3; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'TEXTSPLIT'; Min: 2; Max: 6; Paired: 6; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'TIME'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TIMEVALUE'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TINV'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TOCOL'; Min: 1; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'TODAY'; Min: 0; Max: 0; Paired: 0; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TOROW'; Min: 1; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'TRANSLATE'; Min: 1; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'TRANSPOSE'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TREND'; Min: 1; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TRIM'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TRIMMEAN'; Min: 2; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TRIMRANGE'; Min: 1; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: True),
  (Name: 'TRUE'; Min: 0; Max: 0; Paired: 0; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TRUNC'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TTEST'; Min: 4; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'TYPE'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'UNICHAR'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'UNICODE'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'UNIQUE'; Min: 1; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'UPPER'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'VALUE'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'VALUETOTEXT'; Min: 1; Max: 2; Paired: 2; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'VAR'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'VAR.P'; Min: 1; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'VAR.S'; Min: 1; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'VARA'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'VARP'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'VARPA'; Min: 1; Max: 255; Paired: 255; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'VDB'; Min: 5; Max: 7; Paired: 7; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'VLOOKUP'; Min: 3; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'VSTACK'; Min: 1; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'WEBSERVICE'; Min: 1; Max: 1; Paired: 1; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'WEEKDAY'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'WEEKNUM'; Min: 1; Max: 2; Paired: 2; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'WEIBULL'; Min: 4; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'WEIBULL.DIST'; Min: 4; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'WORKDAY'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'WORKDAY.INTL'; Min: 2; Max: 4; Paired: 4; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'WRAPCOLS'; Min: 2; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'WRAPROWS'; Min: 2; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'XIRR'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'XLOOKUP'; Min: 3; Max: 6; Paired: 6; Prefix: 1; References: ''; ReferenceResult: True),
  (Name: 'XMATCH'; Min: 2; Max: 4; Paired: 4; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'XNPV'; Min: 3; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'XOR'; Min: 1; Max: 254; Paired: 254; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'YEAR'; Min: 1; Max: 1; Paired: 1; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'YEARFRAC'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'YIELD'; Min: 6; Max: 7; Paired: 7; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'YIELDDISC'; Min: 4; Max: 5; Paired: 5; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'YIELDMAT'; Min: 5; Max: 6; Paired: 6; Prefix: 0; References: ''; ReferenceResult: False),
  (Name: 'Z.TEST'; Min: 2; Max: 3; Paired: 3; Prefix: 1; References: ''; ReferenceResult: False),
  (Name: 'ZTEST'; Min: 2; Max: 3; Paired: 3; Prefix: 0; References: ''; ReferenceResult: False)
  );
  {$ENDREGION}

// aName against aText[aStart .. aFinish - 1] as CompareText orders them: ASCII letters in either case
function CompareSpan(const aName, aText: string; aStart, aFinish: integer): integer;
begin
  var count: integer := aFinish - aStart;
  for var i := 1 to Min(aName.Length, count) do
  begin
    var one: Char := aName[i];
    var other: Char := aText[aStart + i - 1];
    if CharInSet(one, ['a' .. 'z']) then
      one := Char(Ord(one) - 32);
    if CharInSet(other, ['a' .. 'z']) then
      other := Char(Ord(other) - 32);
    if one <> other then
      Exit(Ord(one) - Ord(other));
  end;
  Result := aName.Length - count;
end;

// whether aText[aStart .. aFinish - 1] begins with aWord, ASCII letters in either case
function StartsWithWord(const aText: string; aStart, aFinish: integer; const aWord: string): boolean;
begin
  Result := (aFinish - aStart >= aWord.Length) and (CompareSpan(aWord, aText, aStart, aStart + aWord.Length) = 0);
end;

// whether aText[aStart .. aFinish - 1] is aWord, ASCII letters in either case
function IsWord(const aText: string; aStart, aFinish: integer; const aWord: string): boolean;
begin
  Result := (aFinish - aStart = aWord.Length) and (CompareSpan(aWord, aText, aStart, aFinish) = 0);
end;

// Excel's function by its name without a prefix (aText[aStart .. aFinish - 1]), in any case; -1 when it is none of them
function FindFunction(const aText: string; aStart, aFinish: integer): integer; overload;
begin
  var low: integer := 0;
  var high: integer := cFunctionCount - 1;
  while low <= high do
  begin
    Result := (low + high) div 2;
    var order: integer := CompareSpan(cFunctions[Result].Name, aText, aStart, aFinish); // ASCII only: no SUMME, no СУММ
    if order = 0 then
      Exit
    else if order < 0 then
      low := Result + 1
    else
      high := Result - 1;
  end;
  Result := -1;
end;

function FindFunction(const aName: string): integer; overload;
begin
  Result := FindFunction(aName, 1, aName.Length + 1);
end;

function IsFormulaSpace(aChar: Char): boolean;
begin
  Result := CharInSet(aChar, [' ', #9, #10, #13]);
end;

function IsWordStart(aChar: Char): boolean;
begin
  Result := aChar.IsLetterOrDigit or CharInSet(aChar, ['_', '\', '$', '.']);
end;

type
  TFormulaTokenKind = (fkSpace, fkNumber, fkText, fkLogical, fkError, fkReference, fkName, fkFunction, fkTable, fkOperator,
    fkOpen, fkClose, fkArrayOpen, fkArrayClose, fkComma, fkSemicolon, fkPercent);

  // a formula's piece at Start .. Finish - 1; a prefix at Prefix .. Bang - 1 (Prefix 0: none), spaces may stand between the ! and Start
  TFormulaToken = record
    Kind: TFormulaTokenKind;
    Start, Finish, Prefix, Bang: integer;
    Reference: TReference; // a reference's ends
    NameFinish: integer; // a table's: where its [ begins (Start for one without its name: [@Sales])
  end;

  // a formula's pieces in turn, each told by the characters around it, never by the grammar; nothing allocated
  TFormulaScanner = record
  private
    fText: string;
    fIndex, fLast: integer;
    function Fail(const aWhy: string): boolean;
    function WordEnd(aFrom: integer): integer;
    function ClosingQuote(aFrom: integer): integer;
    function ClosingBracket(aFrom: integer): integer;
    function SheetBang(aFrom: integer): integer;
    function QuotedBang(aFrom: integer; out aBang: integer): boolean;
    function Prefixed(var aToken: TFormulaToken; aBang: integer): boolean;
    function ErrorValue(var aToken: TFormulaToken): boolean;
    function Word(var aToken: TFormulaToken): boolean;
  public
    Error: string; // why reading stopped; '' at the formula's end
    constructor Create(const aFormula: string);
    // False at the end or when the text reads no further (Error)
    function Next(out aToken: TFormulaToken): boolean;
  end;

constructor TFormulaScanner.Create(const aFormula: string);
begin
  fText := aFormula;
  fIndex := 1;
  fLast := aFormula.Length;
  Error := '';
end;

function TFormulaScanner.Fail(const aWhy: string): boolean;
begin
  Error := aWhy;
  fIndex := fLast + 1;
  Result := False;
end;

function TFormulaScanner.WordEnd(aFrom: integer): integer;
begin
  Result := aFrom;
  while (Result <= fLast) and (fText[Result].IsLetterOrDigit or CharInSet(fText[Result], ['_', '\', '$', '.', '?'])) do
    Inc(Result);
end;

// the closing quote of the one at aFrom (a doubled one is inside), 0 when there is none
function TFormulaScanner.ClosingQuote(aFrom: integer): integer;
begin
  var quote: Char := fText[aFrom];
  Result := aFrom + 1;
  while Result <= fLast do
  begin
    if fText[Result] = quote then
    begin
      if (Result < fLast) and (fText[Result + 1] = quote) then
        Inc(Result)
      else
        Exit;
    end;
    Inc(Result);
  end;
  Result := 0;
end;

// the ] closing the [ at aFrom (nested ones inside, ' escaping the character after it), 0 when there is none
function TFormulaScanner.ClosingBracket(aFrom: integer): integer;
begin
  var depth: integer := 0;
  Result := aFrom;
  while Result <= fLast do
  begin
    case fText[Result] of
      '''':
        Inc(Result);
      '[':
        Inc(depth);
      ']':
        begin
          Dec(depth);
          if depth = 0 then
            Exit;
        end;
    end;
    Inc(Result);
  end;
  Result := 0;
end;

// the ! after a sheet's name that is a word from aFrom; 0 when the word names no sheet (A3:Sheet1!A5 is a range)
function TFormulaScanner.SheetBang(aFrom: integer): integer;
var
  row, column: integer;
  rowFixed, columnFixed: boolean;
begin
  Result := WordEnd(aFrom);
  if (Result <= fLast) and (fText[Result] = '!') then
    Exit;
  if (Result < fLast) and (fText[Result] = ':') and IsWordStart(fText[Result + 1]) and
    (TUtility.ReadReference(fText, aFrom, Result, row, column, rowFixed, columnFixed) <> TReferenceKind.rkCell) then
  begin
    Result := WordEnd(Result + 1);
    if (Result <= fLast) and (fText[Result] = '!') then
      Exit;
  end;
  Result := 0;
end;

// a quoted sheet's name at aFrom, its ! (aBang) after it
function TFormulaScanner.QuotedBang(aFrom: integer; out aBang: integer): boolean;
begin
  var close: integer := ClosingQuote(aFrom);
  if close = 0 then
    Exit(Fail('a sheet name without its closing quote'));
  if (close = fLast) or (fText[close + 1] <> '!') then
    Exit(Fail('a quoted sheet name without ! after it'));
  aBang := close + 1;
  Result := True;
end;

// the piece after a prefix whose ! is at aBang: a reference, a name or an error
function TFormulaScanner.Prefixed(var aToken: TFormulaToken; aBang: integer): boolean;
begin
  aToken.Prefix := aToken.Start;
  aToken.Bang := aBang;
  fIndex := aBang + 1;
  while (fIndex <= fLast) and IsFormulaSpace(fText[fIndex]) do
    Inc(fIndex);
  aToken.Start := fIndex;
  if fIndex > fLast then
    Exit(Fail('a reference missing'));
  if fText[fIndex] = '#' then
    Result := ErrorValue(aToken)
  else if IsWordStart(fText[fIndex]) then
    Result := Word(aToken)
  else
    Result := Fail('a reference missing');
  aToken.Finish := fIndex;
end;

function TFormulaScanner.ErrorValue(var aToken: TFormulaToken): boolean;
begin
  for var error: string in cErrors do
    if StartsWithWord(fText, fIndex, fLast + 1, error) then
    begin
      aToken.Kind := fkError;
      Inc(fIndex, error.Length);
      Exit(True);
    end;
  Result := Fail('an error value Excel does not have');
end;

// a word: a function's or table's name, a reference alone or a range of two, a number, TRUE or FALSE, a name
function TFormulaScanner.Word(var aToken: TFormulaToken): boolean;
begin
  var after: integer := WordEnd(fIndex);
  if (after <= fLast) and (fText[after] = '(') then
    aToken.Kind := fkFunction
  else if (after <= fLast) and (fText[after] = '[') then
  begin
    aToken.Kind := fkTable;
    aToken.NameFinish := after;
    var close: integer := ClosingBracket(after);
    if close = 0 then
      Exit(Fail('a [ without its ]'));
    after := close + 1;
  end
  else
  begin
    var kind: TReferenceKind := TUtility.ReadReference(fText, fIndex, after, aToken.Reference.Row, aToken.Reference.Column,
      aToken.Reference.RowFixed, aToken.Reference.ColumnFixed);
    aToken.Reference.Kind := kind;
    aToken.Reference.Range := False;
    if (kind <> TReferenceKind.rkNone) and (after < fLast) and (fText[after] = ':') and IsWordStart(fText[after + 1]) then
    begin
      var second: integer := WordEnd(after + 1);
      if TUtility.ReadReference(fText, after + 1, second, aToken.Reference.Row2, aToken.Reference.Column2,
        aToken.Reference.RowFixed2, aToken.Reference.ColumnFixed2) = kind then
      begin
        aToken.Reference.Range := True;
        after := second;
      end;
    end;
    if (kind <> TReferenceKind.rkNone) and ((kind = TReferenceKind.rkCell) or aToken.Reference.Range) then
      aToken.Kind := fkReference
    else if CharInSet(fText[fIndex], ['0' .. '9', '.']) then
    begin
      aToken.Kind := fkNumber;
      // the exponent's sign is no word's: 1.5E+3
      if CharInSet(fText[after - 1], ['E', 'e']) and (after < fLast) and CharInSet(fText[after], ['+', '-']) and
        CharInSet(fText[after + 1], ['0' .. '9']) then
        after := WordEnd(after + 1);
    end
    else if IsWord(fText, fIndex, after, 'TRUE') or IsWord(fText, fIndex, after, 'FALSE') then
      aToken.Kind := fkLogical
    else
      aToken.Kind := fkName;
  end;
  fIndex := after;
  Result := True;
end;

function TFormulaScanner.Next(out aToken: TFormulaToken): boolean;
begin
  if fIndex > fLast then
    Exit(False);
  aToken.Start := fIndex;
  aToken.Prefix := 0;
  aToken.Bang := 0;
  aToken.NameFinish := 0;
  var bang: integer;
  case fText[fIndex] of
    ' ', #9, #10, #13:
      begin
        aToken.Kind := fkSpace;
        repeat
          Inc(fIndex);
        until (fIndex > fLast) or not IsFormulaSpace(fText[fIndex]);
      end;
    '"':
      begin
        var close: integer := ClosingQuote(fIndex);
        if close = 0 then
          Exit(Fail('a text without its closing quote'));
        aToken.Kind := fkText;
        fIndex := close + 1;
      end;
    '''':
      Exit(QuotedBang(fIndex, bang) and Prefixed(aToken, bang));
    '[':
      begin // another workbook ([1]Sheet1!A1, [1]'My Sheet'!A1, [1]!Total) or a table's columns without its name ([@Sales])
        var close: integer := ClosingBracket(fIndex);
        if close = 0 then
          Exit(Fail('a [ without its ]'));
        var after: integer := close + 1;
        if after <= fLast then
          case fText[after] of
            '!':
              Exit(Prefixed(aToken, after));
            '''':
              Exit(QuotedBang(after, bang) and Prefixed(aToken, bang));
          else
            if IsWordStart(fText[after]) then
            begin
              bang := SheetBang(after);
              if bang > 0 then
                Exit(Prefixed(aToken, bang));
            end;
          end;
        aToken.Kind := fkTable;
        aToken.NameFinish := fIndex;
        fIndex := after;
      end;
    '#':
      if not ErrorValue(aToken) then
        Exit(False);
    '(', ')', '{', '}', ',', ';', '%':
      begin // the kinds fkOpen to fkPercent in this order
        aToken.Kind := TFormulaTokenKind(Ord(fkOpen) + Pos(fText[fIndex], '(){},;%') - 1);
        Inc(fIndex);
      end;
    '+', '-', '*', '/', '^', '&', '=', ':', '<', '>':
      begin
        aToken.Kind := fkOperator;
        Inc(fIndex);
        if (fIndex <= fLast) and (((fText[fIndex - 1] = '<') and CharInSet(fText[fIndex], ['>', '='])) or
          ((fText[fIndex - 1] = '>') and (fText[fIndex] = '='))) then
          Inc(fIndex);
      end;
  else
    if not IsWordStart(fText[fIndex]) then
      Exit(Fail('a character no formula has: ' + fText[fIndex]));
    bang := SheetBang(fIndex);
    if bang > 0 then
      Exit(Prefixed(aToken, bang));
    if not Word(aToken) then
      Exit(False);
  end;
  aToken.Finish := fIndex;
  Result := True;
end;

// whether aText[aStart .. aFinish - 1] is aWord exactly
function IsExactly(const aText: string; aStart, aFinish: integer; const aWord: string): boolean;
begin
  Result := (aFinish - aStart = aWord.Length) and ((aWord = '') or CompareMem(@aText[aStart], Pointer(aWord),
    aWord.Length * SizeOf(Char)));
end;

// whether aText[aStart .. aFinish - 1] and aText[aOther .. aOtherFinish - 1] are one word, ASCII letters in either case
function SameSpans(const aText: string; aStart, aFinish, aOther, aOtherFinish: integer): boolean;
begin
  if aFinish - aStart <> aOtherFinish - aOther then
    Exit(False);
  for var i := 0 to aFinish - aStart - 1 do
  begin
    var one: Char := aText[aStart + i];
    var other: Char := aText[aOther + i];
    if (one <> other) and ((Ord(one) xor Ord(other) <> 32) or not CharInSet(Char(Ord(one) or 32), ['a' .. 'z'])) then
      Exit(False);
  end;
  Result := True;
end;

const
  cMaxArguments = 255;
  cUnknown = -1; // a function Excel does not have
  cResult = -2; // a LAMBDA's result or a parameter called: LAMBDA(x,x+1)(5), f(5)
  cNoCall = -3;

type
  // a parameter's name in the formula, without its _xlpm.
  TFormulaSpan = record
    Start, Finish: integer;
  end;

  // a bracket open: a function's ( (f), a group's ( (g), an array constant's { ({)
  TFormulaOpen = record
    Kind: Char;
    Called: integer; // a function's: cFunctions' index, cUnknown, cResult
    Commas: integer;
    Scope: integer; // the parameters declared before it: those after it end at its )
    // its argument so far may be a reference: Excel refuses a file with a value where one must stand
    ReferenceLike: boolean;
  end;

  // StoredFormula's walk: Excel's grammar over the scanner's tokens, the stored form written (prefixes, Excel's names)
  TFormulaGrammar = record
    Text: string;
    Why, Unknown: string;
    Names: boolean; // a name or a table's columns met, not LET's or LAMBDA's own
    Output: TTextCopy;
    // what comes next: a value (at the start, after an operator, an opening bracket, a comma) or an operator
    ExpectValue: boolean;
    // the value before was a constant (a number, a text, TRUE, an error, an array): no range or intersection with it
    Constant: boolean;
    Spaced: boolean; // spaces after a value: an intersection when another value follows
    Ranged: boolean; // after a : the next value is a reference too
    Arguments: boolean; // just after a function's ( or a comma between its arguments: an argument may be left out
    Callable: boolean; // just after a LAMBDA's ) or a call's: a ( calls its result
    Call: integer; // after a function's name: what its ( opens; cNoCall otherwise
    Opened: TArray<TFormulaOpen>;
    Depth: integer;
    Parameters: TArray<TFormulaSpan>; // LET's and LAMBDA's in scope
    ParameterCount: integer;
    procedure Start(const aFormula: string);
    function Fail(const aWhy: string): boolean;
    function Inside: Char;
    function NextChar(aFrom: integer): Char;
    procedure NotAReference;
    function Value(aConstant, aPrefixed: boolean): boolean;
    function NotAValue: boolean;
    function CheckReference(aPosition: integer): boolean;
    procedure Push(aKind: Char; aCalled: integer);
    function CloseFunction: boolean;
    function Declares(aEnd: integer): boolean;
    function Declared(aStart, aFinish: integer): integer;
    function Parameter(const aToken: TFormulaToken; aStart: integer): boolean;
    function FunctionName(const aToken: TFormulaToken): boolean;
    function Constants(const aToken: TFormulaToken): boolean;
    function Bracket(const aToken: TFormulaToken; aWasCallable: boolean): boolean;
    function Separator(const aToken: TFormulaToken): boolean;
    function Operator(const aToken: TFormulaToken): boolean;
    function Token(const aToken: TFormulaToken): boolean;
    function Ended: boolean;
  end;

procedure TFormulaGrammar.Start(const aFormula: string);
begin
  Text := aFormula;
  Why := '';
  Unknown := '';
  Names := False;
  Output.Start(aFormula);
  ExpectValue := True;
  Constant := False;
  Spaced := False;
  Ranged := False;
  Arguments := False;
  Callable := False;
  Call := cNoCall;
  Depth := 0;
  ParameterCount := 0;
end;

function TFormulaGrammar.Fail(const aWhy: string): boolean;
begin
  Why := aWhy;
  Result := False;
end;

function TFormulaGrammar.Inside: Char;
begin
  if Depth = 0 then
    Result := #0
  else
    Result := Opened[Depth - 1].Kind;
end;

// the first character from aFrom past spaces, #0 at the end
function TFormulaGrammar.NextChar(aFrom: integer): Char;
begin
  while (aFrom <= Text.Length) and IsFormulaSpace(Text[aFrom]) do
    Inc(aFrom);
  if aFrom > Text.Length then
    Result := #0
  else
    Result := Text[aFrom];
end;

// the innermost function's argument is no reference: a group's ( ) inside it is part of it, an array constant is not
procedure TFormulaGrammar.NotAReference;
begin
  for var index := Depth - 1 downto 0 do
    case Opened[index].Kind of
      'f':
        begin
          Opened[index].ReferenceLike := False;
          Exit;
        end;
      '{':
        Exit;
    end;
end;

// a value where one may stand: next to another only through spaces, both references; aPrefixed: after Sheet1! or [1]!
function TFormulaGrammar.Value(aConstant, aPrefixed: boolean): boolean;
begin
  if not ExpectValue and not (Spaced and not Constant and not aConstant and (Inside <> '{')) then
    Exit(Fail('two values without an operator between them'));
  if (Inside = '{') and not aConstant then
    Exit(Fail('an array constant holds constants only'));
  if (Ranged or aPrefixed) and aConstant then
    Exit(Fail('a reference missing'));
  if aConstant then
    NotAReference;
  ExpectValue := False;
  Constant := aConstant;
  Spaced := False;
  Ranged := False;
  Arguments := False;
  Result := True;
end;

// anything but a value: not right after a :
function TFormulaGrammar.NotAValue: boolean;
begin
  Result := not Ranged or Fail('a reference missing');
  Spaced := False;
end;

// the argument ending here (aPosition, from 0) where Excel's function needs a reference: one or Excel refuses the file
function TFormulaGrammar.CheckReference(aPosition: integer): boolean;
begin
  Result := True;
  var called: integer := Opened[Depth - 1].Called;
  if (called < 0) or (cFunctions[called].References = '') then
    Exit;
  var pattern: string := cFunctions[called].References;
  var position: integer := aPosition;
  if position >= pattern.Length then
  begin // past its end the last one repeats, or the last two when paired
    var period: integer := 1;
    if cFunctions[called].Paired < cFunctions[called].Max then
      period := 2;
    position := pattern.Length - period + (position - pattern.Length) mod period;
  end;
  if (pattern[position + 1] = 'r') and (Arguments or not Opened[Depth - 1].ReferenceLike) then
    Result := Fail(Format('%s''s argument %d must be a reference (A1, a name, INDEX(...)), not a value or left out',
      [cFunctions[called].Name, aPosition + 1]));
  Opened[Depth - 1].ReferenceLike := True;
end;

procedure TFormulaGrammar.Push(aKind: Char; aCalled: integer);
begin
  if Depth = Length(Opened) then
    SetLength(Opened, Max(8, 2 * Depth));
  Opened[Depth].Kind := aKind;
  Opened[Depth].Called := aCalled;
  Opened[Depth].Commas := 0;
  Opened[Depth].Scope := ParameterCount;
  Opened[Depth].ReferenceLike := True;
  Inc(Depth);
  Call := cNoCall;
  ExpectValue := True;
  Arguments := aKind = 'f';
end;

// a function's ): Excel refuses a file where its own one has another number of arguments
function TFormulaGrammar.CloseFunction: boolean;
begin
  var top: TFormulaOpen := Opened[Depth - 1];
  var count: integer := top.Commas + 1;
  if (top.Commas = 0) and ExpectValue then
    count := 0;
  ParameterCount := top.Scope;
  Callable := (top.Called = cLambdaFunction) or (top.Called = cResult);
  if top.Called < 0 then
    Exit(True);
  var known: TExcelFunction := cFunctions[top.Called];
  if known.Min > known.Max then
    Exit(Fail(Format('Excel takes %s in no cell''s formula', [known.Name])));
  if (count >= known.Min) and (count <= known.Max) and ((count <= known.Paired) or not Odd(count - known.Paired)) then
    Exit((count = 0) or CheckReference(top.Commas));
  var counts: string := IntToStr(known.Min);
  if known.Max > known.Min then
    counts := counts + ' to ' + IntToStr(known.Max);
  if (known.Min = 1) and (known.Max = 1) then
    counts := counts + ' argument'
  else
    counts := counts + ' arguments';
  if known.Paired < known.Max then
    counts := Format('%s, those after %d in pairs', [counts, known.Paired]);
  Result := Fail(Format('%s takes %s, not %d', [known.Name, counts, count]));
end;

// a name ending before aEnd declares a parameter: LET's (each other argument, not its last), LAMBDA's (all but its last)
function TFormulaGrammar.Declares(aEnd: integer): boolean;
begin
  Result := (Inside = 'f') and Arguments and (NextChar(aEnd) = ',') and ((Opened[Depth - 1].Called = cLambdaFunction) or
    ((Opened[Depth - 1].Called = cLetFunction) and not Odd(Opened[Depth - 1].Commas)));
end;

// the parameter in scope named Text[aStart .. aFinish - 1] in any case (the last declared), -1 when there is none
function TFormulaGrammar.Declared(aStart, aFinish: integer): integer;
begin
  for var index := ParameterCount - 1 downto 0 do
    if SameSpans(Text, Parameters[index].Start, Parameters[index].Finish, aStart, aFinish) then
      Exit(index);
  Result := -1;
end;

// LET's or LAMBDA's parameter, its name from aStart (past _xlpm.), written as declared; called when a function's token
function TFormulaGrammar.Parameter(const aToken: TFormulaToken; aStart: integer): boolean;
begin
  var declaring: boolean := (aToken.Kind = fkName) and Declares(aToken.Finish);
  if not Value(False, False) then
    Exit(False);
  var name: TFormulaSpan;
  if declaring then
  begin
    if ParameterCount = Length(Parameters) then
      SetLength(Parameters, Max(4, 2 * ParameterCount));
    name.Start := aStart;
    name.Finish := aToken.Finish;
    Parameters[ParameterCount] := name;
    Inc(ParameterCount);
  end
  else
    name := Parameters[Declared(aStart, aToken.Finish)];
  var count: integer := name.Finish - name.Start;
  if (aStart - aToken.Start <> cParameterPrefix.Length) or not IsExactly(Text, aToken.Start, aStart, cParameterPrefix) or
    (aToken.Finish - aStart <> count) or not CompareMem(@Text[aStart], @Text[name.Start], count * SizeOf(Char)) then
    Output.Replace(aToken.Start, aToken.Finish, cParameterPrefix + Copy(Text, name.Start, count));
  if aToken.Kind = fkFunction then
    Call := cResult;
  Result := True;
end;

// a function's name, its ( next: one of Excel's with its prefix, upper case; another as it is
function TFormulaGrammar.FunctionName(const aToken: TFormulaToken): boolean;
begin
  if not Value(False, False) then
    Exit(False);
  var start: integer := aToken.Start;
  while StartsWithWord(Text, start, aToken.Finish, '_xlfn.') or StartsWithWord(Text, start, aToken.Finish, '_xlws.') do
    Inc(start, 6);
  Call := FindFunction(Text, start, aToken.Finish);
  if Call >= 0 then
  begin
    if not cFunctions[Call].ReferenceResult then
      NotAReference;
    var written: string := cFunctionPrefixes[cFunctions[Call].Prefix] + cFunctions[Call].Name;
    if not IsExactly(Text, aToken.Start, aToken.Finish, written) then
      Output.Replace(aToken.Start, aToken.Finish, written);
  end
  else
  begin
    Call := cUnknown;
    if (Unknown = '') and not StartsWithWord(Text, aToken.Start, aToken.Finish, '_xl') then // _xludf.: a user's function
      Unknown := Copy(Text, aToken.Start, aToken.Finish - aToken.Start);
  end;
  Result := True;
end;

// a number, TRUE or FALSE, an error (Excel's in upper case)
function TFormulaGrammar.Constants(const aToken: TFormulaToken): boolean;
begin
  var prefixed: boolean := aToken.Prefix > 0;
  case aToken.Kind of
    fkNumber:
      begin
        var word: string := Copy(Text, aToken.Start, aToken.Finish - aToken.Start);
        var number: Double;
        if not TUtility.TryFloatFromText(word, number) then
          Exit(Fail('not a number: ' + word));
        Result := Value(True, prefixed);
      end;
    fkLogical:
      Result := Value(True, prefixed);
  else
    var error: integer := High(cErrors);
    while not IsWord(Text, aToken.Start, aToken.Finish, cErrors[error]) do
      Dec(error);
    Result := Value(cErrors[error] <> '#REF!', prefixed); // Sheet1!#REF! stands for a reference
    if not IsExactly(Text, aToken.Start, aToken.Finish, cErrors[error]) then
      Output.Replace(aToken.Start, aToken.Finish, cErrors[error]);
  end;
end;

// ( ) { }
function TFormulaGrammar.Bracket(const aToken: TFormulaToken; aWasCallable: boolean): boolean;
begin
  if not NotAValue then
    Exit(False);
  case aToken.Kind of
    fkOpen:
      if Call <> cNoCall then
        Push('f', Call)
      else if aWasCallable and not ExpectValue then
        Push('f', cResult)
      else if ExpectValue and (Inside <> '{') then
        Push('g', cNoCall)
      else
        Exit(Fail('a ( where an operator should be'));
    fkClose:
      begin
        case Inside of
          'f':
            if ExpectValue and not Arguments then
              Exit(Fail('an operator without the value after it'))
            else if not CloseFunction then
              Exit(False);
          'g':
            if ExpectValue then
              Exit(Fail('a ( ) without a value inside'));
        else
          Exit(Fail('a ) without its opening one'));
        end;
        Dec(Depth);
        ExpectValue := False;
        Constant := False;
        Arguments := False;
      end;
    fkArrayOpen:
      begin
        if not ExpectValue or (Inside = '{') then
          Exit(Fail('a { where it cannot stand'));
        Push('{', cNoCall);
      end;
  else
    if Inside <> '{' then
      Exit(Fail('a } without its opening one'));
    if ExpectValue then
      Exit(Fail('an array constant with a value missing'));
    Dec(Depth);
    ExpectValue := True; // the array is the value
    Exit(Value(True, False));
  end;
  Result := True;
end;

// , ; %
function TFormulaGrammar.Separator(const aToken: TFormulaToken): boolean;
begin
  if not NotAValue then
    Exit(False);
  case aToken.Kind of
    fkComma:
      case Inside of
        'f':
          begin
            if not CheckReference(Opened[Depth - 1].Commas) then
              Exit(False);
            Arguments := True; // an argument may be left out: IF(A1,,2)
            Inc(Opened[Depth - 1].Commas);
            if Opened[Depth - 1].Commas >= cMaxArguments then
              Exit(Fail(Format('more than %d arguments to a function', [cMaxArguments])));
          end;
        'g', '{':
          if ExpectValue then
            Exit(Fail('a comma without a value before it'));
      else
        Exit(Fail('a comma outside a function''s brackets'));
      end;
    fkSemicolon:
      if (Inside <> '{') or ExpectValue then
        Exit(Fail('a ; outside an array constant''s rows'));
  else
    if ExpectValue or (Inside = '{') then
      Exit(Fail('a % without a value before it'));
    NotAReference;
    Exit(True);
  end;
  ExpectValue := True;
  Result := True;
end;

function TFormulaGrammar.Operator(const aToken: TFormulaToken): boolean;
begin
  if not NotAValue then
    Exit(False);
  var letter: Char := Text[aToken.Start];
  if CharInSet(letter, ['+', '-']) and ExpectValue then
  begin // a sign
    Arguments := False;
    NotAReference;
    Exit(True);
  end;
  if ExpectValue or (Inside = '{') then
    Exit(Fail('an operator without the value before it'));
  if (letter = ':') and Constant then
    Exit(Fail('a range of a constant'));
  Ranged := letter = ':';
  if not Ranged then
    NotAReference;
  ExpectValue := True;
  Result := True;
end;

function TFormulaGrammar.Token(const aToken: TFormulaToken): boolean;
begin
  var wasCallable: boolean := Callable;
  Callable := False;
  case aToken.Kind of
    fkSpace:
      begin
        if not ExpectValue then
          Spaced := True;
        Result := True;
      end;
    fkText:
      Result := Value(True, False);
    fkNumber, fkLogical, fkError:
      Result := Constants(aToken);
    fkReference:
      Result := Value(False, False);
    fkTable:
      begin
        Names := True;
        Result := Value(False, False);
      end;
    fkName, fkFunction:
      begin
        var start: integer := aToken.Start;
        if StartsWithWord(Text, start, aToken.Finish, cParameterPrefix) then
          Inc(start, cParameterPrefix.Length);
        if (aToken.Prefix = 0) and (((aToken.Kind = fkName) and Declares(aToken.Finish)) or
          (Declared(start, aToken.Finish) >= 0)) then
          Result := Parameter(aToken, start)
        else if aToken.Kind = fkFunction then
          Result := FunctionName(aToken)
        else
        begin
          Names := True;
          Result := Value(False, False);
        end;
      end;
    fkOpen, fkClose, fkArrayOpen, fkArrayClose:
      Result := Bracket(aToken, wasCallable);
    fkComma, fkSemicolon, fkPercent:
      Result := Separator(aToken);
  else
    Result := Operator(aToken);
  end;
end;

// the checks at the formula's end
function TFormulaGrammar.Ended: boolean;
begin
  if Inside = '{' then
    Exit(Fail('a { without its closing one'));
  if Depth > 0 then
    Exit(Fail('a ( without its closing one'));
  if Ranged then
    Exit(Fail('a reference missing'));
  if ExpectValue then
    if Text.Trim = '' then
      Exit(Fail('an empty formula'))
    else
      Exit(Fail('an operator without the value after it'));
  Result := True;
end;

function StoredFormula(const aFormula: string; out aResult, aWhy, aUnknown: string; out aNames: boolean): boolean;
var
  scanner: TFormulaScanner;
  token: TFormulaToken;
  grammar: TFormulaGrammar;
begin
  scanner := TFormulaScanner.Create(aFormula);
  grammar.Start(aFormula);
  try
    Result := True;
    while Result and scanner.Next(token) do
      Result := grammar.Token(token);
    if Result and (scanner.Error <> '') then
      Result := grammar.Fail(scanner.Error);
    Result := Result and grammar.Ended;
    aWhy := grammar.Why;
    aUnknown := grammar.Unknown;
    aNames := grammar.Names;
    if Result then
      aResult := grammar.Output.Done
    else
      aResult := '';
  finally
    grammar.Output.Builder.Free;
  end;
end;

// a column's name between a structured reference's brackets
function EscapedColumn(const aName: string): string;
begin
  Result := '';
  for var c: char in aName do
    if CharInSet(c, ['[', ']', '#', '''']) then
      Result := Result + '''' + c
    else
      Result := Result + c;
end;

function ColumnBrackets(const aName: string): string;
begin
  Result := '[' + EscapedColumn(aName) + ']';
  if aName.StartsWith(' ') or aName.EndsWith(' ') then
    Result := '[' + Result + ']';
end;

{ TRenames }

destructor TRenames.TRenamed.Destroy;
begin
  Columns.Free;
  inherited;
end;

constructor TRenames.Create;
begin
  inherited;
  fNames := TObjectDictionary<string, TRenamed>.Create([doOwnsValues], TIStringComparer.Ordinal);
end;

destructor TRenames.Destroy;
begin
  fNames.Free;
  inherited;
end;

function TRenames.Add(const aWas, aNow: string): TRenamed;
begin
  Result := TRenamed.Create;
  Result.Was := aWas;
  Result.Now := aNow;
  fNames.Add(aWas, Result);
end;

procedure TRenames.Take(const aWas, aNow: string);
begin
  var known: boolean := False;
  for var item: TRenamed in fNames.Values do
    if AnsiSameText(item.Now, aWas) then // TRAP: all of them, one deleted since may have had the name too
    begin
      item.Now := aNow;
      known := True;
    end;
  if not known and not fNames.ContainsKey(aWas) then // there already: that was another one, this one was made since
    Add(aWas, aNow);
end;

procedure TRenames.Rename(const aTable, aColumn, aNow: string);
begin
  if aColumn = '' then
  begin
    Take(aTable, aNow);
    Exit;
  end;
  if not fNames.ContainsKey(aTable) then // for one renamed before too: nothing that waits names it so
    Add(aTable, aTable);
  for var item: TRenamed in fNames.Values do
    if AnsiSameText(item.Now, aTable) then
    begin
      if item.Columns = nil then
        item.Columns := TRenames.Create;
      item.Columns.Take(aColumn, aNow);
    end;
end;

function TRenames.Find(const aTable: string; out aNow: string): boolean;
begin
  var item: TRenamed;
  Result := fNames.TryGetValue(aTable, item) and (item.Now <> item.Was);
  if Result then
    aNow := item.Now;
end;

// aBrackets with its columns' names now
function RenamedBrackets(const aBrackets: string; aColumns: TRenames): string;
begin
  Result := aBrackets;
  var columns: TArray<TNamedColumn> := TUtility.TableColumns(aBrackets);
  for var index: integer := High(columns) downto 0 do
  begin
    var now: string;
    if not aColumns.Find(columns[index].Name, now) then
      Continue;
    var before: string := Copy(Result, 1, columns[index].Start - 1);
    var after: string := Copy(Result, columns[index].Finish);
    if (before = '[') or (before = '[[') and (after = ']]') then
      Result := ColumnBrackets(now)
    else if before = '[@' then
      Result := '[@[' + EscapedColumn(now) + ']]'
    else
      Result := before + EscapedColumn(now) + after;
  end;
end;

function TRenames.Change(const aTable, aBrackets: string; out aText: string): boolean;
begin
  var item: TRenamed;
  if not fNames.TryGetValue(aTable, item) then
    Exit(False);
  aText := aTable;
  if item.Now <> item.Was then
    aText := item.Now;
  if item.Columns = nil then
    aText := aText + aBrackets
  else
    aText := aText + RenamedBrackets(aBrackets, item.Columns);
  Result := aText <> aTable + aBrackets;
end;

function TRenames.MayBeIn(const aText: string): boolean;
begin
  Result := False;
  for var name: string in fNames.Keys do
    Result := Result or AnsiContainsText(aText, name);
end;

{ TTableCells }

constructor TTableCells.Create(const aSheet, aName: string; const aParts: TJoinedPart; const aColumns: TArray<string>);
begin
  inherited Create;
  fSheet := aSheet;
  fName := aName;
  fParts := aParts;
  fColumns := aColumns;
end;

// on the sheet, 0: none
function TTableCells.ColumnOf(const aName: string): integer;
begin
  for var index: integer := 0 to High(fColumns) do
    if AnsiSameText(fColumns[index], aName) then
      Exit(fParts.Left + index);
  Result := 0;
end;

function TTableCells.Text(const aBrackets: string; aRow: integer; aInCell: boolean): string;
const
  cReference = '#REF!';
var
  top, bottom: integer;

  // Excel takes the parts named together from the first to the last
  procedure Take(aTop, aBottom: integer);
  begin
    if aTop > aBottom then
      Exit;
    top := Min(top, aTop);
    bottom := Max(bottom, aBottom);
  end;

begin
  top := MaxInt;
  bottom := 0;
  var left: integer := MaxInt;
  var right: integer := 0;
  var thisRow: boolean := aBrackets.StartsWith('[@');
  var data: boolean := False;
  var parts: boolean := False;
  for var item: TNamedColumn in TUtility.TableItems(aBrackets) do
    if not item.Keyword then
    begin
      var column: integer := ColumnOf(item.Name);
      if column = 0 then
        Exit(cReference);
      left := Min(left, column);
      right := Max(right, column);
    end
    else if SameText(item.Name, '#This Row') then
      thisRow := True
    else
    begin
      parts := True;
      var all: boolean := SameText(item.Name, '#All');
      data := data or all or SameText(item.Name, '#Data');
      if all or SameText(item.Name, '#Headers') then
        Take(fParts.Top, fParts.DataTop - 1);
      if all or SameText(item.Name, '#Totals') then
        Take(fParts.DataBottom + 1, fParts.Bottom);
    end;
  if right = 0 then
  begin
    left := fParts.Left;
    right := fParts.Right;
  end;
  if thisRow then
  begin
    if aInCell and ((aRow < fParts.DataTop) or (aRow > fParts.DataBottom)) then
      Exit('#VALUE!');
    top := aRow;
    bottom := aRow;
  end
  else if data or not parts then
    Take(fParts.DataTop, fParts.DataBottom);
  if bottom = 0 then
    Exit(cReference);
  var first, last: string;
  TUtility.MoveReference(TReferenceKind.rkCell, top, left, not thisRow, True, 0, 0, first);
  TUtility.MoveReference(TReferenceKind.rkCell, bottom, right, not thisRow, True, 0, 0, last);
  Result := TUtility.QuotedSheet(fSheet) + '!' + first;
  if (first <> last) or not thisRow and (data or not parts) then // the data rows as a range, one row alone too
    Result := Result + ':' + last;
end;

{ TFormulaMap }

class function TFormulaMap.Moved(const aSheet: string; aLines: TSheetMap; const aGoneTables: TArray<string>): TFormulaMap;
begin
  Result := Default(TFormulaMap);
  Result.Sheet := aSheet;
  Result.Lines := aLines;
  Result.GoneTables := aGoneTables;
end;

class function TFormulaMap.SheetDeleted(const aSheet: string; const aSheets, aGoneTables: TArray<string>): TFormulaMap;
begin
  Result := Moved(aSheet, nil, aGoneTables);
  Result.SheetGone := True;
  Result.Sheets := aSheets;
end;

class function TFormulaMap.SheetRenamed(const aSheet: string; aNames: TRenames): TFormulaMap;
begin
  Result := Moved(aSheet, nil);
  Result.SheetNames := aNames;
end;

class function TFormulaMap.TablesDeleted(const aSheet: string; const aTables: TArray<string>): TFormulaMap;
begin
  Result := Moved(aSheet, nil, aTables);
end;

class function TFormulaMap.TablesRenamed(const aSheet: string; aNames: TRenames): TFormulaMap;
begin
  Result := Moved(aSheet, nil);
  Result.Names := aNames;
end;

class function TFormulaMap.TableToCells(aCells: TTableCells): TFormulaMap;
begin
  Result := Moved(aCells.Sheet, nil);
  Result.Cells := aCells;
end;

function TFormulaMap.ChangesNames: boolean;
begin
  Result := SheetGone or (SheetNames <> nil) or (GoneTables <> nil) or (Names <> nil) or (Cells <> nil);
end;

// a prefix's sheet names, its quotes undone
function UnquotedPrefix(const aPrefix: string): string;
begin
  Result := aPrefix;
  if (Result.Length >= 2) and (Result[1] = '''') and (Result[Result.Length] = '''') then
    Result := Copy(Result, 2, Result.Length - 2).Replace('''''', '''');
end;

class function TFormulaMap.SinceFile(const aLinesOf: TLinesOfSheet; aNames, aSheetNames: TRenames): TFormulaMap;
begin
  Result := Default(TFormulaMap);
  Result.LinesOf := aLinesOf;
  Result.Names := aNames;
  Result.SheetNames := aSheetNames;
end;

function TFormulaMap.LinesFor(const aPrefix: string): TSheetMap;
begin
  Result := nil;
  var whole: boolean := Assigned(LinesOf);
  if (Lines = nil) and not whole then
    Exit; // a sheet deleted: the prefix changes, PrefixChange
  var name: string := '';
  if aPrefix <> '' then
  begin
    name := UnquotedPrefix(aPrefix);
    // another workbook's or 3-D: a sheet's name has neither [ nor :
    if name.StartsWith('[') or name.Contains(':') then
      Exit;
  end;
  if whole then
    Result := LinesOf(name)
  else if (name = '') and OnSheet or (name <> '') and AnsiSameText(name, Sheet) then
    Result := Lines;
end;

// the names of one sheet or a 3-D range's two as a formula writes them before the !
function PrefixText(const aFirst, aLast: string): string;
begin
  if AnsiSameText(aFirst, aLast) then
    Result := TUtility.QuotedSheet(aFirst)
  else if (TUtility.QuotedSheet(aFirst) = aFirst) and (TUtility.QuotedSheet(aLast) = aLast) then
    Result := aFirst + ':' + aLast
  else
    Result := '''' + (aFirst + ':' + aLast).Replace('''', '''''') + '''';
end;

// aName: a prefix's sheet or 3-D range, unquoted; False: none of them was renamed
function TFormulaMap.RenamedPrefix(const aName: string; out aText: string): boolean;
begin
  var first, last: string;
  var colon: integer := aName.IndexOf(':');
  if colon < 0 then
  begin
    Result := SheetNames.Find(aName, first);
    if Result then
      aText := TUtility.QuotedSheet(first);
    Exit;
  end;
  var changed: boolean := SheetNames.Find(aName.Substring(0, colon), first);
  if not changed then
    first := aName.Substring(0, colon);
  Result := SheetNames.Find(aName.Substring(colon + 1), last);
  if not Result then
    last := aName.Substring(colon + 1);
  Result := Result or changed;
  if Result then
    aText := PrefixText(first, last);
end;

function TFormulaMap.PrefixChange(const aPrefix: string; out aText: string): TPrefixChange;

  function IndexOf(const aName: string): integer;
  begin
    for var i := 0 to High(Sheets) do
      if AnsiSameText(Sheets[i], aName) then
        Exit(i);
    Result := -1;
  end;

begin
  aText := '';
  Result := pcSame;
  if not SheetGone and (SheetNames = nil) or (aPrefix = '') then
    Exit;
  var name: string := UnquotedPrefix(aPrefix);
  if name.StartsWith('[') then // another workbook's
    Exit;
  if SheetNames <> nil then
  begin
    if RenamedPrefix(name, aText) then
      Result := pcMoved;
    Exit;
  end;
  var colon: integer := name.IndexOf(':');
  if colon < 0 then
  begin
    if AnsiSameText(name, Sheet) then
      Result := pcGone;
    Exit;
  end;
  var first: integer := IndexOf(name.Substring(0, colon));
  var last: integer := IndexOf(name.Substring(colon + 1));
  var gone: integer := IndexOf(Sheet);
  if (first < 0) or (last < 0) or (gone < 0) or ((first <> gone) and (last <> gone)) then
    Exit;
  if first = last then
    Exit(pcGone);
  var step: integer := Sign(last - first);
  if first = gone then
    Inc(first, step)
  else
    Dec(last, step);
  Result := pcMoved;
  aText := PrefixText(Sheets[first], Sheets[last]);
end;

function TFormulaMap.TableGone(const aTable, aBrackets: string): boolean;
begin
  var columns: TArray<TNamedColumn> := nil;
  for var gone: string in GoneTables do
  begin
    var bracket: integer := gone.IndexOf('[');
    if bracket < 0 then
    begin
      if AnsiSameText(gone, aTable) then
        Exit(True);
    end
    else if AnsiSameText(gone.Substring(0, bracket), aTable) then
    begin
      if columns = nil then
        columns := TUtility.TableColumns(aBrackets);
      for var column: TNamedColumn in columns do
        if AnsiSameText(column.Name, gone.Substring(bracket + 1, gone.Length - bracket - 2)) then
          Exit(True);
    end;
  end;
  Result := False;
end;

function TFormulaMap.TableChange(const aTable, aBrackets: string; out aText: string): TPrefixChange;
begin
  Result := TPrefixChange.pcSame;
  aText := '';
  if TableGone(aTable, aBrackets) then
    Result := TPrefixChange.pcGone
  else if (Names <> nil) and Names.Change(aTable, aBrackets, aText) then
    Result := TPrefixChange.pcMoved
  else if (Cells <> nil) and AnsiSameText(aTable, Cells.Name) then
  begin
    aText := Cells.Text(aBrackets, Row, InCell);
    Result := TPrefixChange.pcMoved;
  end;
end;

// one end of a reference as written, with its kind's parts
function EndText(aKind: TReferenceKind; aRow, aColumn: integer; aRowFixed, aColumnFixed: boolean): string;
begin
  TUtility.MoveReference(aKind, aRow, aColumn, aRowFixed, aColumnFixed, 0, 0, Result);
end;

// a reference as Excel writes it: a range over every column as rows (5:7), over every row as columns (B:D)
function ReferenceText(const aReference: TReference): string;
begin
  if not aReference.Range then
    Result := EndText(aReference.Kind, aReference.Row, aReference.Column, aReference.RowFixed, aReference.ColumnFixed)
  else if (aReference.Kind = TReferenceKind.rkCell) and (Min(aReference.Column, aReference.Column2) = 1) and
    (Max(aReference.Column, aReference.Column2) = TUtility.cMaxColumn) then
    Result := EndText(TReferenceKind.rkRow, aReference.Row, 0, aReference.RowFixed, False) + ':' +
      EndText(TReferenceKind.rkRow, aReference.Row2, 0, aReference.RowFixed2, False)
  else if (aReference.Kind = TReferenceKind.rkCell) and (Min(aReference.Row, aReference.Row2) = 1) and
    (Max(aReference.Row, aReference.Row2) = TUtility.cMaxRow) then
    Result := EndText(TReferenceKind.rkColumn, 0, aReference.Column, False, aReference.ColumnFixed) + ':' +
      EndText(TReferenceKind.rkColumn, 0, aReference.Column2, False, aReference.ColumnFixed2)
  else
    Result := EndText(aReference.Kind, aReference.Row, aReference.Column, aReference.RowFixed, aReference.ColumnFixed) +
      ':' + EndText(aReference.Kind, aReference.Row2, aReference.Column2, aReference.RowFixed2, aReference.ColumnFixed2);
end;

// an end alone, or a range's two along aAxis, aAcross and aAcross2 its other two: False when it is deleted or pushed off the sheet
function TFormulaMap.MovedEnds(aAxis: TBandMap; const aReference: TReference; var aEnd, aEnd2: integer; aFixed, aFixed2: boolean;
  aAcross, aAcross2: integer): boolean;
begin
  if not aReference.Range or InName and not (aFixed and aFixed2) then
  begin // each end by itself; a name's relative one stays
    if aFixed or not InName then
      aEnd := aAxis.Now(aEnd);
    if aReference.Range and (aFixed2 or not InName) then
      aEnd2 := aAxis.Now(aEnd2);
    Exit((aEnd > 0) and (not aReference.Range or (aEnd2 > 0)));
  end;
  // a range written backwards (A5:A1) stays so
  var low: integer := Min(aEnd, aEnd2);
  var high: integer := Max(aEnd, aEnd2);
  var swapped: boolean := aEnd > aEnd2;
  Result := aAxis.Moved(low, high, arFormula, Min(aAcross, aAcross2), Max(aAcross, aAcross2));
  aEnd := IfThen(swapped, high, low);
  aEnd2 := IfThen(swapped, low, high);
end;

function TFormulaMap.Map(aLines: TSheetMap; const aReference: TReference; out aText: string): boolean;
begin
  aText := '';
  Result := True;
  var lastRow: integer := aReference.Row;
  var lastColumn: integer := aReference.Column;
  if aReference.Range then
  begin
    lastRow := Max(lastRow, aReference.Row2);
    lastColumn := Max(lastColumn, aReference.Column2);
  end;
  var rows: boolean := (aReference.Kind <> TReferenceKind.rkColumn) and not aLines.Rows.Stands(lastRow);
  var columns: boolean := (aReference.Kind <> TReferenceKind.rkRow) and not aLines.Columns.Stands(lastColumn);
  if not rows and not columns then
    Exit;
  var now: TReference := aReference;
  if rows then
    Result := MovedEnds(aLines.Rows, aReference, now.Row, now.Row2, now.RowFixed, now.RowFixed2, now.Column, now.Column2);
  if Result and columns then
    Result := MovedEnds(aLines.Columns, aReference, now.Column, now.Column2, now.ColumnFixed, now.ColumnFixed2,
      aReference.Row, aReference.Row2);
  if Result and ((now.Row <> aReference.Row) or (now.Column <> aReference.Column) or
    now.Range and ((now.Row2 <> aReference.Row2) or (now.Column2 <> aReference.Column2))) then
    aText := ReferenceText(now);
end;

// the cells of a reference, whole rows' and columns' too
function CellsOf(const aReference: TReference): TArea;
begin
  Result := TArea.Make(1, 1, TUtility.cMaxRow, TUtility.cMaxColumn);
  var last: TReference := aReference;
  if not aReference.Range then
  begin
    last.Row2 := aReference.Row;
    last.Column2 := aReference.Column;
  end;
  if aReference.Kind <> TReferenceKind.rkColumn then
  begin
    Result.Top := Min(last.Row, last.Row2);
    Result.Bottom := Max(last.Row, last.Row2);
  end;
  if aReference.Kind <> TReferenceKind.rkRow then
  begin
    Result.Left := Min(last.Column, last.Column2);
    Result.Right := Max(last.Column, last.Column2);
  end;
end;

function ShiftFormula(const aFormula: string; const aMap: TFormulaMap; out aShifted: TShiftedFormula): boolean;
var
  scanner: TFormulaScanner;
  token: TFormulaToken;
  output: TTextCopy;
begin
  aShifted := Default(TShiftedFormula);
  scanner := TFormulaScanner.Create(aFormula);
  output.Start(aFormula);
  try
    while scanner.Next(token) do
    begin
      aShifted.NamesCell := aShifted.NamesCell or (token.Kind = fkReference);
      var change: TPrefixChange := TPrefixChange.pcSame;
      var prefix: string := '';
      var moved: string;
      if (token.Prefix > 0) and (token.Kind in [fkReference, fkName, fkFunction, fkNumber, fkLogical, fkError]) then
      begin
        prefix := Copy(aFormula, token.Prefix, token.Bang - token.Prefix);
        change := aMap.PrefixChange(prefix, moved);
        if change = TPrefixChange.pcMoved then
          output.Replace(token.Prefix, token.Bang, moved);
      end;
      case token.Kind of
        fkReference:
          if change = TPrefixChange.pcGone then
            output.Replace(token.Prefix, token.Finish, '#REF!')
          else
          begin
            var lines: TSheetMap := aMap.LinesFor(prefix);
            if lines = nil then
              Continue;
            if not aMap.Map(lines, token.Reference, moved) then
            begin
              output.Replace(token.Start, token.Finish, '#REF!');
              if (aShifted.Lost = '') and lines.Change.Loses(CellsOf(token.Reference)) then
                aShifted.Lost := Copy(aFormula, token.Start, token.Finish - token.Start);
            end
            else if (moved <> '') and not IsWord(aFormula, token.Start, token.Finish, moved) then
              output.Replace(token.Start, token.Finish, moved);
          end;
        fkName, fkFunction, fkNumber, fkLogical:
          if change = TPrefixChange.pcGone then
          begin
            output.Replace(token.Prefix, token.Start, '[0]!'); // the workbook's name then
            aShifted.BookNames := aShifted.BookNames + [Copy(aFormula, token.Start, token.Finish - token.Start)];
          end;
        fkError:
          if change = TPrefixChange.pcGone then
            output.Replace(token.Prefix, token.Start, '');
        fkTable:
          if (token.Prefix = 0) and (token.NameFinish > token.Start) and aMap.ChangesNames then
            case aMap.TableChange(Copy(aFormula, token.Start, token.NameFinish - token.Start),
              Copy(aFormula, token.NameFinish, token.Finish - token.NameFinish), moved) of
              pcGone: output.Replace(token.Start, token.Finish, '#REF!');
              pcMoved: output.Replace(token.Start, token.Finish, moved);
            end;
      end;
    end;
    aShifted.Why := scanner.Error;
    Result := aShifted.Why = '';
    aShifted.NamesCell := aShifted.NamesCell or not Result;
    if Result then
      aShifted.Text := output.Done
    else
      aShifted.Text := aFormula;
  finally
    output.Builder.Free;
  end;
end;

// what LinesFor takes
function PrefixOf(const aFormula: string; const aToken: TFormulaToken): string;
begin
  Result := '';
  if aToken.Prefix > 0 then
    Result := Copy(aFormula, aToken.Prefix, aToken.Bang - aToken.Prefix);
end;

function MayLose(const aFirst, aLast: string; const aMap: TFormulaMap): boolean;
var
  scanner, scanner2: TFormulaScanner;
  token, token2: TFormulaToken;
begin
  if aFirst = aLast then
  begin
    var shifted: TShiftedFormula;
    ShiftFormula(aFirst, aMap, shifted);
    Exit(shifted.Lost <> '');
  end;
  var change: TSheetChange := aMap.Lines.Change;
  scanner := TFormulaScanner.Create(aFirst);
  scanner2 := TFormulaScanner.Create(aLast);
  while scanner.Next(token) do
  begin
    if not scanner2.Next(token2) or (token.Kind <> token2.Kind) then // one end lost its reference before
      Exit(True);
    if (token.Kind <> fkReference) or (aMap.LinesFor(PrefixOf(aFirst, token)) = nil) then
      Continue;
    var cells: TArea := CellsOf(token.Reference);
    var cells2: TArea := CellsOf(token2.Reference);
    cells := TArea.Make(Min(cells.Top, cells2.Top), Min(cells.Left, cells2.Left), Max(cells.Bottom, cells2.Bottom),
      Max(cells.Right, cells2.Right));
    if change.Aside(cells) and (change.ByRows and change.Cuts(cells.Top, cells.Bottom) or
      not change.ByRows and change.Cuts(cells.Left, cells.Right)) then
      Exit(True);
  end;
  Result := False;
end;

function FillFormula(const aFormula: string; aRows, aColumns: integer; out aResult, aWhy: string; aUnnamed: boolean): boolean;
var
  scanner: TFormulaScanner;
  token: TFormulaToken;
  output: TTextCopy;
begin
  scanner := TFormulaScanner.Create(aFormula);
  output.Start(aFormula);
  try
    while scanner.Next(token) do
      if (token.Kind = fkReference) and ((aRows <> 0) or (aColumns <> 0)) and (not aUnnamed or (token.Prefix = 0)) then
      begin
        var reference: TReference := token.Reference;
        var moved, moved2: string;
        if not TUtility.MoveReference(reference.Kind, reference.Row, reference.Column, reference.RowFixed, reference.ColumnFixed,
          aRows, aColumns, moved) or reference.Range and not TUtility.MoveReference(reference.Kind, reference.Row2,
          reference.Column2, reference.RowFixed2, reference.ColumnFixed2, aRows, aColumns, moved2) then
          moved := '#REF!'
        else if reference.Range then
          moved := moved + ':' + moved2;
        if not IsWord(aFormula, token.Start, token.Finish, moved) then
          output.Replace(token.Start, token.Finish, moved);
      end;
    aWhy := scanner.Error;
    Result := aWhy = '';
    if Result then
      aResult := output.Done
    else
      aResult := aFormula;
  finally
    output.Builder.Free;
  end;
end;

function MayNameCell(const aFormula: string): boolean;
var
  scanner: TFormulaScanner;
  token: TFormulaToken;
begin
  scanner := TFormulaScanner.Create(aFormula);
  while scanner.Next(token) do
    if token.Kind = fkReference then
      Exit(True);
  Result := scanner.Error <> '';
end;

// one end of a range at the sheet's last line stays there whatever moves, so a range that comes to end there must know it does
function MayWait(const aFormula: string; var aLastRow, aLastColumn: integer): boolean;

  // a range over every line stays so
  function Ends(aEnd, aEnd2, aLimit: integer; var aLast: integer): boolean;
  begin
    var last: integer := Max(aEnd, aEnd2);
    if (Min(aEnd, aEnd2) = 1) and (last = aLimit) then
      Exit(True);
    aLast := Max(aLast, last);
    Result := last < aLimit;
  end;

var
  scanner: TFormulaScanner;
  token: TFormulaToken;
begin
  scanner := TFormulaScanner.Create(aFormula);
  while scanner.Next(token) do
  begin
    if (token.Kind <> fkReference) or not token.Reference.Range then
      Continue;
    var reference: TReference := token.Reference;
    if (reference.Kind <> TReferenceKind.rkColumn) and not Ends(reference.Row, reference.Row2, TUtility.cMaxRow, aLastRow) or
      (reference.Kind <> TReferenceKind.rkRow) and
      not Ends(reference.Column, reference.Column2, TUtility.cMaxColumn, aLastColumn) then
      Exit(False);
  end;
  Result := scanner.Error = '';
end;

{ TLooseReferences }

constructor TLooseReferences.Create;
begin
  inherited;
  fSpans := TList<TSpan>.Create;
end;

destructor TLooseReferences.Destroy;
begin
  fSpans.Free;
  inherited;
end;

procedure TLooseReferences.Clear;
begin
  fFound := False;
  fSpans.Clear;
end;

function TLooseReferences.Found(const aMap: TFormulaMap; aLines: TSheetMap): boolean;
begin
  var change: TSheetChange := aMap.Lines.Change;
  var across: TBandMap := aLines.Rows;
  var first: integer := change.Table.Top;
  var last: integer := change.Table.Bottom;
  if change.ByRows then
  begin
    across := aLines.Columns;
    first := change.Table.Left;
    last := change.Table.Right;
  end;
  // the file's own lines of the table, First after Last: all are new
  first := across.Below(first);
  last := across.Source(last);
  Result := fFound and (fByRows = change.ByRows) and (fAcrossFirst = first) and (fAcrossLast = last) and (fSheet = aMap.Sheet) and
    (fLines = aLines);
  if Result then
    Exit;
  Clear;
  fFound := True;
  fByRows := change.ByRows;
  fSheet := aMap.Sheet;
  fLines := aLines;
  fAcrossFirst := first;
  fAcrossLast := last;
end;

procedure TLooseReferences.Add(const aFormula: string; const aMap: TFormulaMap);
var
  scanner: TFormulaScanner;
  token: TFormulaToken;
begin
  scanner := TFormulaScanner.Create(aFormula);
  while scanner.Next(token) do
  begin
    if (token.Kind <> fkReference) or (aMap.LinesFor(PrefixOf(aFormula, token)) = nil) then
      Continue;
    var cells: TArea := CellsOf(token.Reference);
    var span: TSpan;
    span.First := cells.Left;
    span.Last := cells.Right;
    var first: integer := cells.Top;
    var last: integer := cells.Bottom;
    if fByRows then
    begin
      span.First := cells.Top;
      span.Last := cells.Bottom;
      first := cells.Left;
      last := cells.Right;
    end;
    if (fAcrossFirst > fAcrossLast) or (last < fAcrossFirst) or (first > fAcrossLast) then
      fSpans.Add(span);
  end;
end;

function TLooseReferences.MayGo(const aMap: TFormulaMap; aLines: TSheetMap): boolean;
begin
  var change: TSheetChange := aMap.Lines.Change;
  var along: TBandMap := aLines.Columns;
  if fByRows then
    along := aLines.Rows;
  // those deleted before beside them too: a range may have lost its other lines
  var first: integer := along.Source(change.First - 1) + 1;
  var last: integer := along.Below(change.Last + 1) - 1;
  Result := False;
  for var index: integer := 0 to fSpans.Count - 1 do
    if (fSpans.List[index].First >= first) and (fSpans.List[index].Last <= last) then
      Exit(True);
end;

{ TWaitingFormulas }

destructor TWaitingFormulas.Destroy;
begin
  fSheetNames.Free;
  fNames.Free;
  inherited;
end;

function TWaitingFormulas.LinesFor(const aSheet: string): TSheetMap;
begin
  if aSheet = '' then
    Result := fOwn
  else
    Result := fLinesOf(aSheet);
end;

// TRAP: a formula of the file names a sheet as the file does, LinesOf takes its name now
function TWaitingFormulas.LinesInFile(const aSheet: string): TSheetMap;
begin
  var now: string;
  if (fSheetNames <> nil) and fSheetNames.Find(aSheet, now) then
    Result := LinesFor(now)
  else
    Result := LinesFor(aSheet);
end;

function TWaitingFormulas.Now(const aText: string; aOwn: TSheetMap): string;
begin
  if not fMoved then
    Exit(aText);
  fOwn := aOwn;
  var shifted: TShiftedFormula;
  ShiftFormula(aText, TFormulaMap.SinceFile(LinesInFile, fNames, fSheetNames), shifted);
  Result := shifted.Text;
end;

function TWaitingFormulas.Named(const aText: string): string;
begin
  if (fNames = nil) and (fSheetNames = nil) then
    Exit(aText);
  var shifted: TShiftedFormula;
  ShiftFormula(aText, TFormulaMap.SinceFile(nil, fNames, fSheetNames), shifted);
  Result := shifted.Text;
end;

procedure TWaitingFormulas.TableRenamed(const aTable, aColumn, aNow: string);
begin
  if fNames = nil then
    fNames := TRenames.Create;
  fNames.Rename(aTable, aColumn, aNow);
  Taken;
end;

procedure TWaitingFormulas.SheetRenamed(const aSheet, aNow: string);
begin
  if fSheetNames = nil then
    fSheetNames := TRenames.Create;
  fSheetNames.Rename(aSheet, '', aNow);
  Taken;
end;

procedure TWaitingFormulas.Taken;
begin
  fMoved := True;
  Inc(fChange);
end;

procedure TWaitingFormulas.Close;
begin
  Inc(fChange);
end;

// the brackets of Excel's short spelling as a file holds them ('' - not short): [@], [@Qty], [@[Qty]:[Price]]
function ThisRowBrackets(const aInner, aTable: string; const aIsColumn: TTableColumnTest): string;
begin
  Result := '';
  if not aInner.StartsWith('@') then
    Exit;
  var rest: string := aInner.Substring(1).Trim;
  if rest = '' then
    Result := '[#This Row]'
  else if rest[1] = '[' then
    Result := '[[#This Row],' + rest + ']'
  else
    Result := '[[#This Row],[' + rest + ']]';
  if ((rest = '') or (rest[1] <> '[')) and Assigned(aIsColumn) then
  begin // a file does not escape @: a column of this very name is meant
    var name: string := '';
    var index: integer := 1;
    while index <= aInner.Length do
    begin
      if (aInner[index] = '''') and (index < aInner.Length) then
        Inc(index);
      name := name + aInner[index];
      Inc(index);
    end;
    if aIsColumn(aTable, name) then
      Result := '';
  end;
end;

function StoredTables(const aFormula, aTable: string; const aIsTable: TTableTest; const aIsColumn: TTableColumnTest;
  out aResult, aWhy: string): boolean;
var
  scanner: TFormulaScanner;
  token: TFormulaToken;
  output: TTextCopy;
begin
  aResult := aFormula;
  aWhy := '';
  scanner := TFormulaScanner.Create(aFormula);
  output.Start(aFormula);
  try
    while scanner.Next(token) do
      if (token.Kind = fkTable) and (token.Prefix = 0) then
      begin
        var name: string := Copy(aFormula, token.Start, token.NameFinish - token.Start);
        var nameless: boolean := name = '';
        if nameless then
          name := aTable;
        if name = '' then
        begin
          aWhy := 'a table''s columns without the table''s name (' + Copy(aFormula, token.Start, token.Finish - token.Start) +
            ') in a cell outside a table';
          Exit(False);
        end;
        var brackets: string := ThisRowBrackets(Copy(aFormula, token.NameFinish + 1, token.Finish - token.NameFinish - 2), name,
          aIsColumn);
        if brackets <> '' then
          output.Replace(token.Start, token.Finish, name + brackets)
        else if nameless then
          output.Replace(token.Start, token.Finish, name + Copy(aFormula, token.Start, token.Finish - token.Start));
      end
      else if (token.Kind = fkName) and (token.Prefix = 0) and aIsTable(Copy(aFormula, token.Start, token.Finish - token.Start)) then
        output.Replace(token.Finish, token.Finish, '[]');
    if scanner.Error = '' then
      aResult := output.Done;
    Result := True;
  finally
    output.Builder.Free;
  end;
end;

function ShownFormula(const aStored: string): string;
var
  scanner: TFormulaScanner;
  token: TFormulaToken;
  output: TTextCopy;
begin
  scanner := TFormulaScanner.Create(aStored);
  output.Start(aStored);
  try
    while scanner.Next(token) do
      if (token.Kind in [fkFunction, fkName]) and StartsWithWord(aStored, token.Start, token.Finish, cParameterPrefix) then
        output.Replace(token.Start, token.Start + cParameterPrefix.Length, '')
      else if (token.Kind = fkTable) and (token.Prefix = 0) and (token.NameFinish > token.Start) and
        (token.Finish - token.NameFinish = 2) then
        output.Replace(token.NameFinish, token.Finish, '') // Sales[]
      else if token.Kind = fkFunction then
      begin // one of Excel's in upper case, without its prefixes; another as it is
        var start: integer := token.Start;
        while StartsWithWord(aStored, start, token.Finish, '_xlfn.') or StartsWithWord(aStored, start, token.Finish, '_xlws.') do
          Inc(start, 6);
        var index: integer := FindFunction(aStored, start, token.Finish);
        if (index >= 0) and ((start > token.Start) or
          not CompareMem(@aStored[start], Pointer(cFunctions[index].Name), (token.Finish - start) * SizeOf(Char))) then
          output.Replace(token.Start, token.Finish, cFunctions[index].Name);
      end;
    if scanner.Error <> '' then
      Exit(aStored);
    Result := output.Done;
  finally
    output.Builder.Free;
  end;
end;

type
  // a cell of a reference that lists them in order
  TListedCell = record
    Sheet: string;
    Row, Column: integer;
  end;

// the cells of a reference in order; False for what is not single rows or columns of cells
function ListedCells(const aText: string; out aCells: TArray<TListedCell>): boolean;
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
  var cells: TList<TListedCell> := TList<TListedCell>.Create;
  try
    for var part: string in parts do
    begin
      var bang: integer := part.LastIndexOf('!');
      if bang < 0 then
        Exit(False);
      var cell: TListedCell := Default(TListedCell);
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

function MovedCells(const aWas, aNow: string; const aMap: TFormulaMap; out aIndexes: TArray<integer>; out aCount: integer): boolean;

  function Key(const aCell: TListedCell): string;
  begin
    Result := Format('%s!%d,%d', [aCell.Sheet, aCell.Row, aCell.Column]);
  end;

begin
  aIndexes := nil;
  aCount := 0;
  var before, after: TArray<TListedCell>;
  Result := ListedCells(aWas, before) and ListedCells(aNow, after);
  if not Result then
    Exit;
  var places: TDictionary<string, integer> := TDictionary<string, integer>.Create(TIStringComparer.Ordinal);
  try
    for var i := 0 to High(after) do
      places.AddOrSetValue(Key(after[i]), i);
    SetLength(aIndexes, Length(before));
    for var i := 0 to High(before) do
    begin
      var cell: TListedCell := before[i];
      if (aMap.Lines <> nil) and AnsiSameText(cell.Sheet, aMap.Sheet) then
      begin
        cell.Row := aMap.Lines.Rows.Now(cell.Row);
        cell.Column := aMap.Lines.Columns.Now(cell.Column);
      end;
      if (cell.Row = 0) or (cell.Column = 0) or not places.TryGetValue(Key(cell), aIndexes[i]) then
        aIndexes[i] := -1;
    end;
    aCount := Length(after);
  finally
    places.Free;
  end;
end;

end.
