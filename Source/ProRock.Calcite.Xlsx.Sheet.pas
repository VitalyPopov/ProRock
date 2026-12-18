unit ProRock.Calcite.Xlsx.Sheet;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.SysUtils, System.Generics.Collections, ProRock.Xmlite, ProRock.Office.Ooxml, ProRock.Xmlite.Schema.Ooxml.Sml,
  ProRock.Calcite.Utility, ProRock.Calcite.Aspects, ProRock.Calcite.Xlsx, ProRock.Calcite.Xlsx.Peek,
  ProRock.Calcite.Xlsx.Rows;

type
  // the areas Excel writes only by their own rules: array formulas (spills: the dynamic ones), data tables, tables (table
  // rows: their header and totals rows), pivot tables (with their page fields above), merged areas
  TAreaKind = (akArray, akSpill, akDataTable, akTable, akTableRow, akPivot, akMerge);

  // a table of the sheet; Table nil: its part does not read, Reads False: its ref does not either
  TXlsxTable = record
    Part, RelationshipId: string;
    Table: TTableE;
    Reads: boolean;
    Area: TArea;
    DataTop, DataBottom: integer;
    function Body: TTableBody;
    function Id: integer;
    // as Excel shows it (displayName)
    function Name: string;
    // columns from 0
    function ColumnCount: integer;
    function ColumnId(aIndex: integer): integer;
    function ColumnName(aIndex: integer): string;
  end;

  TXlsxSheet = class
  private
    fBook: TXlsxBook;
    fPart: string;
    fRows: TXlsxRows;
    // the part's objects as Objects last gave them, valid while the package and its Version are the same (Exchange swaps
    // packages between workbooks)
    fObjects: TWorksheetE;
    fObjectsPackage: TPackageOoxml;
    fObjectsVersion: cardinal;
    fObjectsEdited: boolean;
    // found on the first need (fFound), until Forget: the areas by kind (the writes here keep them), shared formulas' first
    // cells by si
    fAreas: array[TAreaKind] of TAreaList;
    fFound: set of TAreaKind;
    fShared: TDictionary<cardinal, TCellCT>;
    // the table parts in Excel's order as KnowTables found them, valid as fObjects is (handed out: TablesStillListed)
    fTables: TArray<TXlsxTable>;
    fTablesListed: integer;
    fTablesKnown: boolean;
    fTablesEdited: boolean;
    fTablesPackage: TPackageOoxml;
    fTablesVersion: cardinal;
    // dropped with fObjects: another text may stand at the same address
    fPlace: TPeekPlace;
    // where ColumnEntry found the last one
    fColumnAt: integer;

    procedure Find(aKind: TAreaKind);
    procedure FindFormulas;
    procedure FindFixedAreas;
    procedure FindMerges;
    function FoundTables(aEdit: boolean; out aListed: integer): TArray<TXlsxTable>;
    function TablesStillListed: boolean;
    function TablesFault: string;
    procedure KnowTables(aEdit: boolean);
    function IsSpilled(aCell: TCellCT): boolean;
    procedure ForgetFormula(aCell: TCellCT);
    procedure ForgetFormulas;
    // a change made here may go into the known areas; False: found again on the next need (the user may hold the objects)
    function StillFound(aKind: TAreaKind): boolean;
    function CellForValue(aRow, aColumn: integer): TCellCT;
    function CellForFormula(aRow, aColumn: integer; aArea: boolean = False): TCellCT;
    // the cell from an unread row's text, the row left unread; pkUnknown: aObject is the answer, the row read (nil: no cell)
    function Peek(aRow, aColumn: integer; out aCell: TPeekCell; out aObject: TCellCT): TPeeked;
    // the cell's own formula, Text as FormulaText gives it
    function FormulaOf(aRow, aColumn: integer; out aFormula: TPeekFormula): boolean;
    function Decode(aKind: TCellTypeST; aStyle: cardinal; const aText: string; out aValue: Variant): TCellValueType;
  public
    constructor Create(aBook: TXlsxBook; const aPart: string);
    destructor Destroy; override;

    // the areas and the shared formulas found again on the next need: their objects were changed elsewhere
    procedure Forget;
    // the part's objects for the user to keep and change
    function HandOut: TWorksheetE;
    // the objects as the file takes them: before a save
    procedure Settle;
    procedure Saved;

    // the part's objects, a missing r filled on the first call; the rows only through RowList
    function Objects(aEdit: boolean): TWorksheetE;
    function RowList(aEdit: boolean): TXlsxRows;
    function FindCell(aRow, aColumn: integer): TCellCT;
    function EffectiveStyle(aRow, aColumn: integer): cardinal;
    function CellForStyle(aRow, aColumn: integer): TCellCT;
    // the rows' and columns' entries as Excel reads and writes them
    function AxisDefault(aByRows: boolean): TAxisFormat;
    function AxisOf(aByRows: boolean; aIndex: integer): TAxisFormat;
    function AxisEntries(aByRows: boolean): TArray<TPair<integer, TAxisFormat>>;
    procedure ApplyAxis(aByRows: boolean; aFirst, aLast: integer; const aChange: TAxisChange);
    // each cell of the area given aNewStyle of its style; a whole column's or row's own style too (Excel's: the cells it
    // will have take it). aExisting: only the cells there already
    procedure SetStyles(const aArea: TArea; const aNewStyle: TFunc<cardinal, cardinal>; aExisting: boolean);
    function ColumnEntry(aColumn: integer): TColCT;
    function ColumnStyle(aColumn: integer): cardinal;
    function SortedColumns: TColCTList;
    function ColumnEntries(aLeft, aRight: integer): TArray<TColCT>;
    function RowEntries(aTop, aBottom: integer): TArray<TRowCT>;
    // from the first cell to the last one; A1 when there are none
    function UsedRange: TArea;

    // in Excel's order (the sheet's tableParts), each place read from its part at the call; aEdit: the parts saved from their objects
    function Tables(aEdit: boolean = False): TArray<TXlsxTable>;
    // the one with the id, if it reads; aEdit: its part will be saved from its objects
    function FindTable(aId: integer; aEdit: boolean; out aTable: TXlsxTable): boolean;
    // the table's data rows: none while its one row is Excel's insert row (the part says so and the row is empty)
    function TableRows(const aTable: TXlsxTable): integer;
    // after a table part added to the sheet
    procedure ForgetTables;
    // the table's part, its query's and its entry on the sheet gone; the cells stay
    procedure RemoveTable(const aTable: TXlsxTable);
    function Areas(aKind: TAreaKind): TArray<TArea>;
    // those with a cell in aArea
    function AreasOver(aKind: TAreaKind; const aArea: TArea): TArray<TArea>;
    function AreaAt(aKind: TAreaKind; aRow, aColumn: integer; out aArea: TArea): boolean;
    function ValueAt(aRow, aColumn: integer; out aValue: Variant): TCellValueType;
    function ValueOf(aCell: TCellCT; out aValue: Variant): TCellValueType;
    // the number as the file holds it, a date's too
    function StoredNumber(aRow, aColumn: integer; out aNumber: Double): boolean;
    // the formula without its =: a shared one's cells the first one's text moved to them, an array formula's and a data
    // table's cells their first one's
    function FormulaText(aRow, aColumn: integer; out aText: string): boolean;
    // a shared formula's cells as plain ones, each its own text (the values Excel calculated stay); False: its text unreadable
    function Unshare(aIndex: cardinal): boolean;
    // the value replacing the cell's, the cell created where Excel expects it; what the front let through
    procedure PutNumber(aRow, aColumn: integer; aValue: Double);
    // False: no shared strings to add it to, nothing changed (aInline: an inline string then)
    function PutText(aRow, aColumn: integer; const aValue: string; aInline: boolean = False): boolean;
    procedure PutBoolean(aRow, aColumn: integer; aValue: boolean);
    // a date's serial number, aStyle its date format's
    procedure PutSerial(aRow, aColumn: integer; aSerial: Double; aStyle: cardinal);
    procedure PutFormula(aRow, aColumn: integer; const aText: string);
    // the area's array formula, held by its first cell
    procedure PutArray(const aArea: TArea; const aText: string);
    // the cell's value as stored (a shared string's count stays), aFrom's gone
    procedure MoveValue(aFrom: TCellCT; aRow, aColumn: integer);
    // the first cell with a value, row by row, and its place; nil when there is none
    function FirstValue(const aArea: TArea; out aRow, aColumn: integer): TCellCT;
    // the values of the area gone where aClearable lets them; cells and rows with nothing left of their own go too
    procedure ClearValues(const aArea: TArea; const aClearable: TFunc<integer, integer, boolean>);
    procedure RemoveValue(aCell: TCellCT);
    // the merged areas overlapping aArea gone
    procedure RemoveMerges(const aArea: TArea);
    procedure AddMerge(const aArea: TArea);
    procedure SetTabSelected(aValue: boolean);
    // the cell below and right of a frozen pane, '' when there is none
    function FrozenAt: string;
    // why Freeze would not do, '' when nothing stands in the way; aKeepOwn: the sheet's own panes stay
    function PanesBlocker(aKeepOwn: boolean): string;
    // Excel's frozen pane and its selections, as Excel writes them for one view; 1, 1: none
    procedure Freeze(aRow, aColumn: integer);

    // for the tests: the known areas are not those found anew, '' when they are
    function Fault: string;

    property Part: string read fPart;
  end;

// the <col> entry across aAt split there: ...aAt-1 and aAt...
procedure SplitColumns(aColumns: TColCTList; aAt: cardinal);
function HasValue(aCell: TCellCT): boolean;
// nothing left but its address: Excel keeps a cell with a format, a row with its own settings
function IsBare(aObject: TXmlite; const aProperties: array of string): boolean;

implementation

uses System.Math, System.Variants, System.TypInfo, System.Generics.Defaults, ProRock.Calcite.Formulas;

const
  // in points: a sheet's rows without a height of their own and no default in the file
  cDefaultRowHeight = 15;
  // found together, with the shared formulas
  cFormulaKinds = [akArray, akSpill, akDataTable];

function WidthToFile(aCharacters: Double): Double;
begin
  Result := Trunc(TUtility.WidthPixels(aCharacters) / TUtility.cDigitPixels * 256) / 256;
end;

function FileToWidth(aWidth: Double): Double;
begin
  var pixels: integer := Trunc(aWidth * TUtility.cDigitPixels + 0.5) - 5;
  if pixels <= 0 then
    Exit(0);
  Result := Trunc(pixels / TUtility.cDigitPixels * 100 + 0.5) / 100;
end;

function RowAxis(aRow: TRowCT; const aDefault: TAxisFormat): TAxisFormat;
begin
  Result.Hidden := aRow.Hidden;
  if aRow.Present[@aRow.Ht] then
    Result.Size := aRow.Ht
  else
    Result.Size := aDefault.Size;
end;

// a <col> without a width: Excel's 0
function ColumnAxis(aColumn: TColCT): TAxisFormat;
begin
  Result.Hidden := aColumn.Hidden;
  Result.Size := FileToWidth(aColumn.Width);
end;

procedure SplitColumns(aColumns: TColCTList; aAt: cardinal);
begin
  for var i := 0 to aColumns.Count - 1 do
    if (aColumns[i].Min < aAt) and (aColumns[i].Max >= aAt) then
    begin
      var copy: TColCT := aColumns[i].Clone<TColCT>;
      copy.Min := aAt;
      aColumns[i].Max := aAt - 1;
      aColumns.Insert(i + 1, copy);
      Exit;
    end;
end;

function HasValue(aCell: TCellCT): boolean;
begin
  Result := aCell.Present[@aCell.V] or aCell.IsPresent('F') or aCell.IsPresent('Is');
end;

function IsBare(aObject: TXmlite; const aProperties: array of string): boolean;
begin
  if (aObject.XmlAttributes <> nil) and (aObject.XmlAttributes.Count > 0) then
    Exit(False);
  for var name: string in aProperties do
    if aObject.IsPresent(name) then
      Exit(False);
  Result := True;
end;

// the value of a data table's cells, as Excel's Formula shows it: TABLE(row input, column input)
function TableFormula(aFormula: TCellFormulaCT): string;
begin
  if aFormula.Dt2D then
    Result := Format('TABLE(%s,%s)', [aFormula.R1, aFormula.R2])
  else if aFormula.Dtr then
    Result := Format('TABLE(%s,)', [aFormula.R1])
  else
    Result := Format('TABLE(,%s)', [aFormula.R1]);
end;

{ TXlsxSheet }

constructor TXlsxSheet.Create(aBook: TXlsxBook; const aPart: string);
begin
  inherited Create;
  fBook := aBook;
  fPart := aPart;
  fRows := TXlsxRows.Create;
  for var kind: TAreaKind := Low(TAreaKind) to High(TAreaKind) do
    fAreas[kind] := TAreaList.Create;
end;

destructor TXlsxSheet.Destroy;
begin
  for var kind: TAreaKind := Low(TAreaKind) to High(TAreaKind) do
    fAreas[kind].Free;
  fShared.Free;
  fRows.Free;
  inherited;
end;

procedure TXlsxSheet.Forget;
begin
  fFound := [];
  FreeAndNil(fShared);
end;

function TXlsxSheet.HandOut: TWorksheetE;
begin
  Forget;
  fPlace.Text := nil;
  Result := Objects(True);
  fRows.HandOut;
end;

procedure TXlsxSheet.Settle;
begin
  fRows.Settle;
end;

procedure TXlsxSheet.Saved;
begin
  fRows.Saved;
end;

function TXlsxSheet.Objects(aEdit: boolean): TWorksheetE;
begin
  var package: TPackageOoxml := fBook.Package;
  if (fObjects <> nil) and (fObjectsPackage = package) and (fObjectsVersion = package.Version) and
    (fObjectsEdited or not aEdit) then
    Exit(fObjects); // asked for several times a cell: no lookup in the package
  if aEdit then
    Result := package.EditPart<TWorksheetE>(fPart)
  else
    Result := package.Part<TWorksheetE>(fPart);
  fObjects := Result;
  fPlace.Text := nil;
  fObjectsPackage := package;
  fObjectsVersion := package.Version;
  fObjectsEdited := aEdit;
  fRows.Attach(Result);
end;

function TXlsxSheet.RowList(aEdit: boolean): TXlsxRows;
begin
  fRows.Attach(Objects(aEdit));
  Result := fRows;
end;

function TXlsxSheet.Peek(aRow, aColumn: integer; out aCell: TPeekCell; out aObject: TCellCT): TPeeked;
begin
  aObject := nil;
  var rows: TXlsxRows := RowList(False);
  var text: PChar;
  var size: integer;
  var index: integer := fPlace.Index;
  var kept: boolean := (fPlace.Text <> nil) and (index < rows.Count) and (rows.Number(index) = aRow) and
    rows.Text(index, text, size) and (text = fPlace.Text);
  if not kept and not rows.Find(aRow, index) then
    Exit(pkEnd);
  // the text is in the file's columns, whatever moved since
  var column: integer := rows.TextColumn(index, aColumn);
  Result := pkUnknown;
  if column >= 0 then
  begin
    if not kept or fPlace.Passed(column) then
    begin
      // a row read already leaves the place kept: an array's cells ask its first one in between
      kept := rows.Look(index, text, size);
      if kept then
        fPlace.Start(text, size, index);
    end;
    if kept then
    begin
      Result := fPlace.Find(column, aCell);
      if Result <> pkUnknown then
        Exit;
      fPlace.Text := nil;
    end;
  end;
  var cellIndex: integer;
  if FindInRow(rows.Row(index), aColumn, cellIndex) then
    aObject := rows.Row(index).C[cellIndex];
end;

function TXlsxSheet.FindCell(aRow, aColumn: integer): TCellCT;
begin
  Result := nil;
  var rows: TXlsxRows := RowList(False);
  var rowIndex, cellIndex: integer;
  if rows.Find(aRow, rowIndex) and FindInRow(rows.Row(rowIndex), aColumn, cellIndex) then
    Result := rows.Row(rowIndex).C[cellIndex];
end;

// the style a new cell takes, as in Excel: a formatted row's, else its column's
function TXlsxSheet.EffectiveStyle(aRow, aColumn: integer): cardinal;
begin
  var cell: TPeekCell;
  var cellObject: TCellCT;
  if Peek(aRow, aColumn, cell, cellObject) = pkCell then
    Exit(cell.Style);
  if cellObject <> nil then
    Exit(cellObject.S);
  var rows: TXlsxRows := RowList(False);
  var index, size: integer;
  if rows.Find(aRow, index) then
  begin
    var text: PChar;
    var formatted: boolean;
    if not rows.Text(index, text, size) or not RowStyle(text, size, formatted, Result) then
    begin
      formatted := rows.Row(index).CustomFormat;
      Result := rows.Row(index).S;
    end;
    if formatted then
      Exit;
  end;
  Result := ColumnStyle(aColumn);
end;

// the cell as it is, created where Excel expects it (rows in order, cells by column) with the style it shows
function TXlsxSheet.CellForStyle(aRow, aColumn: integer): TCellCT;
begin
  var style: cardinal := EffectiveStyle(aRow, aColumn);
  var sheet: TWorksheetE := Objects(True);
  var rows: TXlsxRows := RowList(True);
  var rowIndex: integer;
  var row: TRowCT;
  if rows.Find(aRow, rowIndex) then
    row := rows.Row(rowIndex)
  else
    row := rows.Insert(rowIndex, aRow);
  var cellIndex: integer;
  if FindInRow(row, aColumn, cellIndex) then
    Result := row.C[cellIndex]
  else
  begin
    Result := TCellCT.Create;
    Result.R := TUtility.CellName(aRow, aColumn);
    Result.S := style;
    row.C.Insert(cellIndex, Result);
    // spans (optional, a hint for readers) and the sheet's dimension cover the new cell
    if row.Spans <> '' then
    begin
      var first: integer := MaxInt;
      var last: integer := 0;
      for var span: string in string(row.Spans).Split([' ']) do
      begin
        var ends: TArray<string> := span.Split([':']);
        if Length(ends) = 2 then
        begin
          first := Min(first, StrToIntDef(ends[0], first));
          last := Max(last, StrToIntDef(ends[1], last));
        end;
      end;
      if (aColumn < first) or (aColumn > last) then
        row.Spans := Format('%d:%d', [Min(first, aColumn), Max(last, aColumn)]);
    end;
    if sheet.IsPresent('Dimension') then
    begin
      var dimension: TArea;
      if TArea.TryParse(sheet.Dimension.Ref, dimension) and not dimension.Holds(aRow, aColumn) then
        sheet.Dimension.Ref := TArea.Make(Min(dimension.Top, aRow), Min(dimension.Left, aColumn), Max(dimension.Bottom, aRow),
          Max(dimension.Right, aColumn)).CellsAddress;
    end;
  end;
end;

{$REGION 'the axis table: rows and columns as Excel reads and writes them'}

// rows or columns without an entry of their own: Excel's 15 points or 8.43 characters unless the sheet says; the rows
// hidden when the sheet hides those it does not list
function TXlsxSheet.AxisDefault(aByRows: boolean): TAxisFormat;
begin
  Result := Default(TAxisFormat);
  var sheet: TWorksheetE := Objects(False);
  var format: TSheetFormatPrCT := nil;
  if sheet.IsPresent('SheetFormatPr') then
    format := sheet.SheetFormatPr;
  if aByRows then
  begin
    Result.Size := cDefaultRowHeight;
    if format <> nil then
    begin
      Result.Hidden := format.ZeroHeight;
      if format.Present[@format.DefaultRowHeight] then
        Result.Size := format.DefaultRowHeight;
    end;
  end
  else if (format <> nil) and format.Present[@format.DefaultColWidth] then
    Result.Size := FileToWidth(format.DefaultColWidth)
  else
  begin
    var base: integer := 8;
    if (format <> nil) and format.Present[@format.BaseColWidth] then
      base := format.BaseColWidth;
    // base characters and the padding, in whole multiples of 8 pixels
    var pixels: integer := (base * TUtility.cDigitPixels + 5 + 7) div 8 * 8;
    Result.Size := Trunc((pixels - 5) / TUtility.cDigitPixels * 100 + 0.5) / 100;
  end;
end;

function TXlsxSheet.AxisOf(aByRows: boolean; aIndex: integer): TAxisFormat;
begin
  if aByRows then
  begin
    var rows: TXlsxRows := RowList(False);
    var rowIndex: integer;
    if not rows.Find(aIndex, rowIndex) then
      Result := AxisDefault(True)
    else
      Result := RowAxis(rows.Row(rowIndex), AxisDefault(True));
  end
  else
  begin
    var column: TColCT := ColumnEntry(aIndex);
    if column = nil then
      Result := AxisDefault(False)
    else
      Result := ColumnAxis(column);
  end;
end;

// the rows or columns with an entry of their own, in order
function TXlsxSheet.AxisEntries(aByRows: boolean): TArray<TPair<integer, TAxisFormat>>;
var
  default: TAxisFormat;
begin
  var entries: TList<TPair<integer, TAxisFormat>> := TList<TPair<integer, TAxisFormat>>.Create;
  try
    if aByRows then
    begin
      default := AxisDefault(True);
      var rows: TXlsxRows := RowList(False);
      for var index: integer := 0 to rows.Count - 1 do
        entries.Add(TPair<integer, TAxisFormat>.Create(rows.Number(index), RowAxis(rows.Row(index), default)));
    end
    else
    begin
      for var columns: TColsCT in Objects(False).Cols do // not SortedColumns: it would add an empty <cols>, which Excel refuses
        for var column: TColCT in columns.Col do
          for var index := column.Min to Min(column.Max, TUtility.cMaxColumn) do
            entries.Add(TPair<integer, TAxisFormat>.Create(index, ColumnAxis(column)));
      entries.Sort(TComparer<TPair<integer, TAxisFormat>>.Construct(
        function(const aLeft, aRight: TPair<integer, TAxisFormat>): integer
        begin
          Result := CompareValue(aLeft.Key, aRight.Key);
        end));
    end;
    Result := entries.ToArray;
  finally
    entries.Free;
  end;
end;

// aChange written to the rows or columns aFirst..aLast, their entries made where missing (a row's own height dropped and a
// row shown again only where it has an entry: Sheet.Rows makes none) - but rows shown on a sheet hiding the ones without an
// entry (zeroHeight) get entries; AutoFit there shows only rows with one
procedure TXlsxSheet.ApplyAxis(aByRows: boolean; aFirst, aLast: integer; const aChange: TAxisChange);
begin
  var aspects: TAxisAspects := aChange.Aspects;
  var entries: boolean := (axSize in aspects) or ((axHidden in aspects) and aChange.Value.Hidden)
    or ((aspects = [axHidden]) and aByRows and AxisDefault(True).Hidden);
  if aByRows and not entries then
  begin
    var rows: TXlsxRows := RowList(False);
    var first, last: integer;
    rows.Span(aFirst, aLast, first, last);
    for var rowIndex: integer := first to last do
    begin
      var row: TRowCT := rows.Row(rowIndex);
      if (axDefaultSize in aspects) and (row.Present[@row.Ht] or row.CustomHeight) then
      begin
        Objects(True);
        row.Clear(@row.Ht);
        row.Clear(@row.CustomHeight);
      end;
      if (axHidden in aspects) and row.Hidden then
      begin
        Objects(True);
        row.Clear(@row.Hidden);
      end;
    end;
  end
  else if aByRows then
    for var row: TRowCT in RowEntries(aFirst, aLast) do
    begin
      if axSize in aspects then
      begin
        row.Ht := aChange.Value.Size;
        row.SetPresent(@row.Ht);
        row.CustomHeight := True;
      end
      else if axDefaultSize in aspects then
      begin
        row.Clear(@row.Ht);
        row.Clear(@row.CustomHeight);
      end;
      if axHidden in aspects then
        if aChange.Value.Hidden then
          row.Hidden := True
        else
          row.Clear(@row.Hidden);
    end
  else
  begin
    var width: Double := 0;
    if axSize in aspects then
      width := WidthToFile(aChange.Value.Size)
    else if axDefaultSize in aspects then
      width := WidthToFile(AxisDefault(False).Size);
    for var column: TColCT in ColumnEntries(aFirst, aLast) do
    begin
      if aspects * [axSize, axDefaultSize] <> [] then
      begin
        column.Width := width;
        column.SetPresent(@column.Width);
        if axSize in aspects then
          column.CustomWidth := True
        else
          column.Clear(@column.CustomWidth);
        if axFitted in aspects then
          column.BestFit := True
        else
          column.Clear(@column.BestFit);
      end;
      if axHidden in aspects then
        if aChange.Value.Hidden then
          column.Hidden := True
        else
          column.Clear(@column.Hidden);
    end;
  end;
end;

{$ENDREGION}

procedure TXlsxSheet.SetStyles(const aArea: TArea; const aNewStyle: TFunc<cardinal, cardinal>; aExisting: boolean);
begin
  var rows: TXlsxRows := RowList(True);
  var wholeColumns: boolean := (aArea.Top = 1) and (aArea.Bottom = TUtility.cMaxRow);
  var wholeRows: boolean := (aArea.Left = 1) and (aArea.Right = TUtility.cMaxColumn);
  if wholeColumns or wholeRows or aExisting then
  begin
    if aExisting then
      // the cells there already, below
    else if wholeColumns then
      for var column: TColCT in ColumnEntries(aArea.Left, aArea.Right) do
      begin
        column.Style := aNewStyle(column.Style);
        column.SetPresent(@column.Style);
      end
    else
      for var row: TRowCT in RowEntries(aArea.Top, aArea.Bottom) do
      begin
        if row.CustomFormat then
          row.S := aNewStyle(row.S)
        else
          row.S := aNewStyle(0);
        row.CustomFormat := True;
      end;
    // the cells there already
    var first, last: integer;
    rows.Span(aArea.Top, aArea.Bottom, first, last);
    for var rowIndex: integer := first to last do
    begin
      var row: TRowCT := rows.Row(rowIndex);
      if wholeColumns and wholeRows and row.CustomFormat and not aExisting then
        row.S := aNewStyle(row.S); // the whole sheet: a formatted row's empty cells too
      var cellIndex: integer;
      FindInRow(row, aArea.Left, cellIndex);
      while (cellIndex < row.C.Count) and (TUtility.ColumnOf(row.C[cellIndex].R) <= aArea.Right) do
      begin
        row.C[cellIndex].S := aNewStyle(row.C[cellIndex].S);
        Inc(cellIndex);
      end;
    end;
  end
  else
    for var row := aArea.Top to aArea.Bottom do
      for var column := aArea.Left to aArea.Right do
      begin
        var cell: TCellCT := CellForStyle(row, column);
        cell.S := aNewStyle(cell.S);
      end;
end;

// the column's <col>, nil when it has none
function TXlsxSheet.ColumnEntry(aColumn: integer): TColCT;

  function Found(aColumns: TColCTList; aFirst, aLast: integer): TColCT;
  begin
    for var index: integer := aFirst to Min(aLast, integer(aColumns.Count) - 1) do
      if (cardinal(aColumn) >= aColumns[index].Min) and (cardinal(aColumn) <= aColumns[index].Max) then
      begin
        fColumnAt := index;
        Exit(aColumns[index]);
      end;
    Result := nil;
  end;

begin
  Result := nil;
  for var columns: TColsCT in Objects(False).Cols do
  begin
    Result := Found(columns.Col, fColumnAt, fColumnAt + 1); // columns are mostly asked for in order
    if Result = nil then
      Result := Found(columns.Col, 0, MaxInt);
    if Result <> nil then
      Exit;
  end;
end;

function TXlsxSheet.ColumnStyle(aColumn: integer): cardinal;
begin
  var column: TColCT := ColumnEntry(aColumn);
  if column = nil then
    Result := 0
  else
    Result := column.Style;
end;

// the <col> entries in one <cols> sorted, as Excel writes them (a <cols> added when there is none)
function TXlsxSheet.SortedColumns: TColCTList;
begin
  var sheet: TWorksheetE := Objects(True);
  if sheet.Cols.Count = 0 then
    sheet.Cols.Add(TColsCT.Create);
  Result := sheet.Cols[0].Col;
  while sheet.Cols.Count > 1 do
  begin
    var other: TColCTList := sheet.Cols[1].Col;
    while other.Count > 0 do
      Result.Add(other.Extract(other[0]));
    sheet.Cols.Delete(1);
  end;
  Result.Sort(TComparer<TColCT>.Construct(
    function(const aLeftColumn, aRightColumn: TColCT): integer
    begin
      Result := CompareValue(int64(aLeftColumn.Min), int64(aRightColumn.Min));
    end));
end;

// the <col> entries covering aLeft..aRight exactly, in order: those there split at the ends, the gaps filled with the
// default width (a <col> without one reads 0)
function TXlsxSheet.ColumnEntries(aLeft, aRight: integer): TArray<TColCT>;
begin
  var columns: TColCTList := SortedColumns;
  SplitColumns(columns, aLeft);
  if aRight < TUtility.cMaxColumn then
    SplitColumns(columns, aRight + 1);
  Result := [];
  var i: integer := 0;
  while (i < columns.Count) and (columns[i].Max < cardinal(aLeft)) do
    Inc(i);
  var next: integer := aLeft;
  while next <= aRight do
    if (i < columns.Count) and (columns[i].Min = cardinal(next)) then
    begin
      Result := Result + [columns[i]];
      next := columns[i].Max + 1;
      Inc(i);
    end
    else
    begin
      var last: integer := aRight;
      if (i < columns.Count) and (columns[i].Min <= cardinal(aRight)) then
        last := columns[i].Min - 1;
      var added: TColCT := TColCT.Create;
      added.Min := next;
      added.Max := last;
      added.Width := WidthToFile(AxisDefault(False).Size);
      columns.Insert(i, added);
      Inc(i);
      Result := Result + [added];
      next := last + 1;
    end;
end;

// the <row> entries of aTop..aBottom, made where missing
function TXlsxSheet.RowEntries(aTop, aBottom: integer): TArray<TRowCT>;
begin
  var rows: TXlsxRows := RowList(True);
  SetLength(Result, aBottom - aTop + 1);
  var rowIndex: integer;
  rows.Find(aTop, rowIndex);
  for var number := aTop to aBottom do
  begin
    if (rowIndex < rows.Count) and (rows.Number(rowIndex) = number) then
      Result[number - aTop] := rows.Row(rowIndex)
    else
      Result[number - aTop] := rows.Insert(rowIndex, number);
    Inc(rowIndex);
  end;
end;

function TXlsxSheet.UsedRange: TArea;
begin
  var top: integer := MaxInt;
  var left: integer := MaxInt;
  var bottom: integer := 0;
  var right: integer := 0;
  var rows: TXlsxRows := RowList(False);
  for var index: integer := 0 to rows.Count - 1 do
  begin
    var first, last: integer;
    rows.Ends(index, first, last);
    if last = 0 then
      Continue;
    top := Min(top, rows.Number(index));
    bottom := Max(bottom, rows.Number(index));
    left := Min(left, first);
    right := Max(right, last);
  end;
  if bottom = 0 then
    Result := TArea.Make(1, 1, 1, 1)
  else
    Result := TArea.Make(top, left, bottom, right);
end;

{$REGION 'the areas by kind'}

procedure TXlsxSheet.Find(aKind: TAreaKind);
begin
  if aKind in fFound then
    Exit;
  case aKind of
    akArray, akSpill, akDataTable:
      FindFormulas;
    akTable, akTableRow, akPivot:
      FindFixedAreas;
    akMerge:
      FindMerges;
  end;
end;

// gathered beside the known ones: the user's OnIssue may ask this sheet, or take its objects, in between
procedure TXlsxSheet.FindFormulas;
begin
  var arrays: TList<TArea> := TList<TArea>.Create;
  var spills: TList<TArea> := TList<TArea>.Create;
  var dataTables: TList<TArea> := TList<TArea>.Create;
  var shared: TDictionary<cardinal, TCellCT> := TDictionary<cardinal, TCellCT>.Create;
  try
    var rows: TXlsxRows := RowList(False);
    for var index: integer := 0 to rows.Count - 1 do
    begin
      if not rows.MayHoldArea(index) then
        Continue;
      for var cell: TCellCT in rows.Row(index).C do
        if cell.IsPresent('F') and (cell.F.T <> stcftNormal) then
        begin
          rows.SettleCell(index, cell); // its place is taken from its address, a shared one's later
          if cell.F.T = stcftShared then
          begin
            if cell.F.Ref <> '' then // the first cell: its text, the group's area
              shared.AddOrSetValue(cell.F.Si, cell);
          end
          else
          begin
            var area: TArea;
            if not TArea.TryParse(cell.F.Ref, area) then
              TArea.TryParse(cell.R, area);
            if cell.F.T = stcftArray then
            begin
              arrays.Add(area);
              if IsSpilled(cell) then
                spills.Add(area);
            end
            else
              dataTables.Add(area);
          end;
        end;
    end;
    fAreas[akArray].Assign(arrays.ToArray);
    fAreas[akSpill].Assign(spills.ToArray);
    fAreas[akDataTable].Assign(dataTables.ToArray);
    fShared.Free;
    fShared := shared;
    shared := nil;
  finally
    shared.Free;
    dataTables.Free;
    spills.Free;
    arrays.Free;
  end;
  fFound := fFound + cFormulaKinds;
end;

// from the tables' and pivot tables' own parts
procedure TXlsxSheet.FindFixedAreas;
begin
  fAreas[akTable].Clear;
  fAreas[akTableRow].Clear;
  fAreas[akPivot].Clear;
  for var table: TXlsxTable in Tables do
    if table.Reads then
    begin
      fAreas[akTable].Add(table.Area);
      var row: TArea := table.Area;
      if table.DataTop > table.Area.Top then
      begin
        row.Bottom := table.DataTop - 1;
        fAreas[akTableRow].Add(row);
      end;
      if table.DataBottom < table.Area.Bottom then
      begin
        row.Top := table.DataBottom + 1;
        row.Bottom := table.Area.Bottom;
        fAreas[akTableRow].Add(row);
      end;
    end;
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fPart, cPivotTable) do
  begin
    var area: TArea;
    var pivot: TPivotTableDefinitionE := fBook.Package.Part<TPivotTableDefinitionE>(relationship.Part);
    if (pivot <> nil) and TArea.TryParse(pivot.Location.Ref, area) then
    begin
      if pivot.Location.RowPageCount > 0 then // the page fields and a blank row
        area.Top := Max(1, area.Top - integer(pivot.Location.RowPageCount) - 1);
      fAreas[akPivot].Add(area);
    end;
  end;
  fFound := fFound + [akTable, akTableRow, akPivot];
end;

function TXlsxTable.Body: TTableBody;
begin
  Result.Left := Area.Left;
  Result.Right := Area.Right;
  Result.Top := Area.Top;
  Result.Bottom := Area.Bottom;
  Result.DataTop := DataTop;
  Result.DataBottom := DataBottom;
  Result.Grows := False;
end;

function TXlsxTable.Id: integer;
begin
  Result := integer(Table.Id);
end;

function TXlsxTable.Name: string;
begin
  Result := DecodeText(string(Table.DisplayName));
end;

function TXlsxTable.ColumnCount: integer;
begin
  Result := Table.TableColumns.TableColumn.Count;
end;

function TXlsxTable.ColumnId(aIndex: integer): integer;
begin
  Result := integer(Table.TableColumns.TableColumn[aIndex].Id);
end;

function TXlsxTable.ColumnName(aIndex: integer): string;
begin
  Result := DecodeText(string(Table.TableColumns.TableColumn[aIndex].Name));
end;

procedure ReadPlace(var aTable: TXlsxTable);
begin
  aTable.Reads := (aTable.Table <> nil) and TArea.TryParse(aTable.Table.Ref, aTable.Area);
  if aTable.Reads then
  begin
    aTable.DataTop := aTable.Area.Top + integer(aTable.Table.HeaderRowCount);
    aTable.DataBottom := aTable.Area.Bottom - integer(aTable.Table.TotalsRowCount);
  end;
end;

procedure TXlsxSheet.KnowTables(aEdit: boolean);
begin
  var package: TPackageOoxml := fBook.Package;
  if fTablesKnown and (fTablesPackage = package) and (fTablesVersion = package.Version) and
    (not fRows.HandedOut or TablesStillListed) then
  begin
    if aEdit and not fTablesEdited then
      for var table: TXlsxTable in fTables do
        package.EditPart<TTableE>(table.Part);
    fTablesEdited := fTablesEdited or aEdit;
    Exit;
  end;
  fTablesKnown := False;
  fTables := FoundTables(aEdit, fTablesListed); // may tell an issue: the user's OnIssue may raise
  fTablesPackage := package;
  fTablesVersion := package.Version;
  fTablesEdited := aEdit;
  fTablesKnown := True;
end;

procedure TXlsxSheet.ForgetTables;
begin
  fTablesKnown := False;
end;

function TXlsxSheet.Tables(aEdit: boolean): TArray<TXlsxTable>;
begin
  KnowTables(aEdit);
  Result := Copy(fTables);
  for var index: integer := 0 to High(Result) do
    ReadPlace(Result[index]);
end;

function TXlsxSheet.TableRows(const aTable: TXlsxTable): integer;
begin
  Result := aTable.DataBottom - aTable.DataTop + 1;
  var row, column: integer;
  if (Result = 1) and aTable.Table.InsertRow and
    (FirstValue(TArea.Make(aTable.DataTop, aTable.Area.Left, aTable.DataTop, aTable.Area.Right), row, column) = nil) then
    Result := 0;
end;

function TXlsxSheet.FindTable(aId: integer; aEdit: boolean; out aTable: TXlsxTable): boolean;
begin
  KnowTables(False);
  for var index: integer := 0 to High(fTables) do
    if (fTables[index].Table <> nil) and (integer(fTables[index].Table.Id) = aId) then
    begin
      aTable := fTables[index];
      ReadPlace(aTable);
      if not aTable.Reads then
        Continue;
      if aEdit and not fTablesEdited then
        fBook.Package.EditPart<TTableE>(aTable.Part);
      Exit(True);
    end;
  aTable := Default(TXlsxTable);
  Result := False;
end;

// the objects handed out may have tableParts edited: the first fTablesListed in order; an id again or without a part skipped
function TXlsxSheet.TablesStillListed: boolean;
begin
  var next: integer := 0;
  var sheet: TWorksheetE := Objects(False);
  if sheet.IsPresent('TableParts') then
    for var listed: TTablePartCT in sheet.TableParts.TablePart do
    begin
      var id: string := string(listed.Id);
      if (next < fTablesListed) and (fTables[next].RelationshipId = id) then
        Inc(next)
      else
        for var index: integer := next to High(fTables) do
          if fTables[index].RelationshipId = id then
            Exit(False);
    end;
  Result := next = fTablesListed;
end;

function TXlsxSheet.FoundTables(aEdit: boolean; out aListed: integer): TArray<TXlsxTable>;
begin
  Result := nil;
  var found: TArray<TXlsxTable> := nil;
  var package: TPackageOoxml := fBook.Package;
  for var relationship: TRelationshipOoxml in package.Relationships(fPart, cTable) do
  begin
    var table: TXlsxTable := Default(TXlsxTable);
    table.Part := relationship.Part;
    table.RelationshipId := relationship.Id;
    if aEdit then
      table.Table := package.EditPart<TTableE>(relationship.Part)
    else
      table.Table := package.Part<TTableE>(relationship.Part);
    found := found + [table];
  end;
  var sheet: TWorksheetE := Objects(False);
  if sheet.IsPresent('TableParts') then
    for var listed: TTablePartCT in sheet.TableParts.TablePart do
      for var i := 0 to High(found) do
        if found[i].RelationshipId = string(listed.Id) then
        begin
          Result := Result + [found[i]];
          found[i].RelationshipId := '';
        end;
  aListed := Length(Result);
  for var table: TXlsxTable in found do
    if table.RelationshipId <> '' then
      Result := Result + [table];
end;

procedure TXlsxSheet.RemoveTable(const aTable: TXlsxTable);
begin
  var sheet: TWorksheetE := Objects(True);
  if sheet.IsPresent('TableParts') then
  begin
    var parts: TTablePartCTList := sheet.TableParts.TablePart;
    for var i := parts.Count - 1 downto 0 do
      if parts[i].Id = aTable.RelationshipId then
        parts.Delete(i);
    if parts.Count = 0 then
      sheet.Clear('TableParts')
    else
      sheet.TableParts.Count := parts.Count;
  end;
  var package: TPackageOoxml := fBook.Package;
  for var query: TRelationshipOoxml in package.Relationships(aTable.Part, cQueryTable) do
    package.RemovePart(aTable.Part, query.Part);
  package.RemovePart(fPart, aTable.Part);
  fFound := fFound - [akTable, akTableRow];
end;

procedure TXlsxSheet.FindMerges;
begin
  var merges: TArray<TArea> := nil;
  var sheet: TWorksheetE := Objects(False);
  if sheet.IsPresent('MergeCells') then
  begin
    var count: integer := 0;
    SetLength(merges, sheet.MergeCells.MergeCell.Count);
    for var merged: TMergeCellCT in sheet.MergeCells.MergeCell do
      if TArea.TryParse(merged.Ref, merges[count]) then
        Inc(count);
    SetLength(merges, count);
  end;
  fAreas[akMerge].Assign(merges);
  Include(fFound, akMerge);
end;

procedure TXlsxSheet.ForgetFormulas;
begin
  fFound := fFound - cFormulaKinds;
  FreeAndNil(fShared);
end;

function TXlsxSheet.StillFound(aKind: TAreaKind): boolean;
begin
  if fRows.HandedOut then
    if aKind in cFormulaKinds then
      ForgetFormulas
    else
      Exclude(fFound, aKind);
  Result := aKind in fFound;
end;

function TXlsxSheet.Areas(aKind: TAreaKind): TArray<TArea>;
begin
  Find(aKind);
  Result := fAreas[aKind].ToArray;
end;

function TXlsxSheet.AreasOver(aKind: TAreaKind; const aArea: TArea): TArray<TArea>;
begin
  Find(aKind);
  Result := fAreas[aKind].Over(aArea);
end;

function TXlsxSheet.AreaAt(aKind: TAreaKind; aRow, aColumn: integer; out aArea: TArea): boolean;
begin
  Find(aKind);
  Result := fAreas[aKind].Find(aRow, aColumn, aArea);
end;

function TXlsxSheet.Fault: string;
var
  found: set of TAreaKind;
  kept: array[TAreaKind] of TArray<TArea>;
begin
  Result := TablesFault;
  if (Result <> '') or fRows.HandedOut then
    Exit;
  found := fFound;
  for var kind: TAreaKind in found do
    kept[kind] := fAreas[kind].ToArray;
  Forget;
  for var kind: TAreaKind in found do
  begin
    var there: TArray<TArea> := Areas(kind);
    var same: boolean := Length(there) = Length(kept[kind]);
    for var index: integer := 0 to High(there) do
      same := same and (there[index].Address = kept[kind][index].Address);
    if not same then
      Exit(Format('%s: %d areas known, %d there, or not the same', [GetEnumName(TypeInfo(TAreaKind), Ord(kind)),
        Length(kept[kind]), Length(there)]));
  end;
end;

// the kept list as KnowTables would keep it, against the tables found anew
function TXlsxSheet.TablesFault: string;
begin
  Result := '';
  if fTablesKnown and (fTablesPackage = fBook.Package) and (fTablesVersion = fBook.Package.Version) and
    (not fRows.HandedOut or TablesStillListed) then
  begin
    var known: TArray<TXlsxTable> := fTables;
    var listed: integer;
    var there: TArray<TXlsxTable> := FoundTables(False, listed);
    var same: boolean := (Length(there) = Length(known)) and (listed = fTablesListed);
    for var index: integer := 0 to High(there) do
      same := same and (there[index].Part = known[index].Part) and (there[index].Table = known[index].Table) and
        (there[index].RelationshipId = known[index].RelationshipId);
    if not same then
      Result := Format('tables: %d known, %d there, or not the same', [Length(known), Length(there)]);
  end;
end;

// where aArea stands in the list: by its address as Calcite and Excel write it, else by what it reads as
function MergeIndex(aList: TMergeCellCTList; const aArea: TArea): integer;
begin
  var address: string := aArea.CellsAddress;
  for var i := 0 to aList.Count - 1 do
    if aList[i].Ref = address then
      Exit(i);
  for var i := 0 to aList.Count - 1 do
  begin
    var area: TArea;
    if TArea.TryParse(aList[i].Ref, area) and (area.CellsAddress = address) then
      Exit(i);
  end;
  Result := -1;
end;

procedure TXlsxSheet.RemoveMerges(const aArea: TArea);
begin
  StillFound(akMerge);
  var sheet: TWorksheetE := Objects(False);
  if not sheet.IsPresent('MergeCells') then
    Exit;
  var list: TMergeCellCTList := sheet.MergeCells.MergeCell;
  for var area: TArea in AreasOver(akMerge, aArea) do
  begin
    Objects(True);
    list.Delete(MergeIndex(list, area));
    fAreas[akMerge].Remove(area);
  end;
  if list.Count = 0 then // the schema wants one at least
    sheet.Clear('MergeCells')
  else if sheet.MergeCells.Present[@sheet.MergeCells.Count] then
    sheet.MergeCells.Count := list.Count;
  StillFound(akMerge); // found again above
end;

procedure TXlsxSheet.AddMerge(const aArea: TArea);
begin
  var sheet: TWorksheetE := Objects(True);
  var added: TMergeCellCT := TMergeCellCT.Create;
  added.Ref := aArea.CellsAddress;
  sheet.MergeCells.MergeCell.Add(added);
  sheet.MergeCells.Count := sheet.MergeCells.MergeCell.Count;
  sheet.MergeCells.SetPresent(@sheet.MergeCells.Count);
  if StillFound(akMerge) then
    fAreas[akMerge].Add(aArea);
end;

{$ENDREGION}

{$REGION 'the views: the tab, frozen panes'}

procedure TXlsxSheet.SetTabSelected(aValue: boolean);
begin
  var sheet: TWorksheetE := Objects(False);
  if sheet.IsPresent('SheetViews') then
    for var view: TSheetViewCT in sheet.SheetViews.SheetView do
      if view.TabSelected <> aValue then
      begin
        Objects(True);
        if aValue then
          view.TabSelected := True
        else
          view.Clear(@view.TabSelected);
      end;
end;

function TXlsxSheet.FrozenAt: string;
begin
  Result := '';
  var sheet: TWorksheetE := Objects(False);
  if not sheet.IsPresent('SheetViews') or (sheet.SheetViews.SheetView.Count = 0) or
    not sheet.SheetViews.SheetView[0].IsPresent('Pane') then
    Exit;
  var pane: TPaneCT := sheet.SheetViews.SheetView[0].Pane;
  if not (pane.State in [stpsFrozen, stpsFrozenSplit]) then
    Exit;
  var at: TArea;
  if (pane.TopLeftCell <> '') and TArea.TryParse(pane.TopLeftCell, at) and (at.Top = at.Bottom) and (at.Left = at.Right) then
    Result := TUtility.CellName(at.Top, at.Left)
  else
    Result := TUtility.CellName(Trunc(pane.YSplit) + 1, Trunc(pane.XSplit) + 1);
end;

function TXlsxSheet.PanesBlocker(aKeepOwn: boolean): string;
begin
  Result := '';
  var sheet: TWorksheetE := Objects(False);
  if sheet.IsPresent('SheetViews') and (sheet.SheetViews.SheetView.Count > 1) then
    Result := 'the sheet has several views; Calcite freezes panes only with one'
  else if aKeepOwn and sheet.IsPresent('SheetViews') and (sheet.SheetViews.SheetView.Count = 1) and
    sheet.SheetViews.SheetView[0].IsPresent('Pane') then
    Result := 'the sheet has panes of its own, which Calcite does not change yet';
end;

procedure TXlsxSheet.Freeze(aRow, aColumn: integer);
begin
  var sheet: TWorksheetE := Objects(False);
  if (aRow = 1) and (aColumn = 1) and not sheet.IsPresent('SheetViews') then
    Exit;
  sheet := Objects(True);
  if sheet.SheetViews.SheetView.Count = 0 then
  begin
    var added: TSheetViewCT := TSheetViewCT.Create;
    added.SetPresent(@added.WorkbookViewId);
    sheet.SheetViews.SheetView.Add(added);
  end;
  var view: TSheetViewCT := sheet.SheetViews.SheetView[0];
  view.Clear('Pane');
  view.Selection.Clear;
  if (aRow = 1) and (aColumn = 1) then
    Exit;
  var pane: TPaneCT := view.Pane;
  pane.XSplit := aColumn - 1;
  pane.YSplit := aRow - 1;
  pane.TopLeftCell := TUtility.CellName(aRow, aColumn);
  pane.State := stpsFrozen;
  pane.SetPresent(@pane.State);
  // a selection in each pane that scrolls, its first cell: Excel's own
  var panes: TArray<TPaneST>;
  var cells: TArray<string>;
  if aRow = 1 then
  begin
    panes := [stpTopRight];
    cells := [TUtility.CellName(1, aColumn)];
  end
  else if aColumn = 1 then
  begin
    panes := [stpBottomLeft];
    cells := [TUtility.CellName(aRow, 1)];
  end
  else
  begin
    panes := [stpTopRight, stpBottomLeft, stpBottomRight];
    cells := [TUtility.CellName(1, aColumn), TUtility.CellName(aRow, 1), TUtility.CellName(aRow, aColumn)];
  end;
  pane.ActivePane := panes[High(panes)];
  pane.SetPresent(@pane.ActivePane);
  for var i := 0 to High(panes) do
  begin
    var selection: TSelectionCT := TSelectionCT.Create;
    selection.Pane := panes[i];
    selection.SetPresent(@selection.Pane);
    selection.ActiveCell := cells[i];
    selection.Sqref := cells[i];
    view.Selection.Add(selection);
  end;
end;

{$ENDREGION}

{$REGION 'values and formulas'}

function TXlsxSheet.ValueAt(aRow, aColumn: integer; out aValue: Variant): TCellValueType;
begin
  var cell: TPeekCell;
  var cellObject: TCellCT;
  case Peek(aRow, aColumn, cell, cellObject) of
    pkCell:
      if cell.ValueSize >= 0 then
        Exit(Decode(cell.Kind, cell.Style, cell.ValueText, aValue));
    pkUnknown:
      Exit(ValueOf(cellObject, aValue));
  end;
  aValue := Unassigned;
  Result := cvEmpty;
end;

function TXlsxSheet.StoredNumber(aRow, aColumn: integer; out aNumber: Double): boolean;
begin
  var text: string := '';
  var cell: TPeekCell;
  var cellObject: TCellCT;
  case Peek(aRow, aColumn, cell, cellObject) of
    pkCell:
      text := cell.ValueText;
    pkUnknown:
      if cellObject <> nil then
        text := cellObject.V;
  end;
  Result := TUtility.TryFloatFromText(text.Trim, aNumber);
end;

function TXlsxSheet.ValueOf(aCell: TCellCT; out aValue: Variant): TCellValueType;
begin
  aValue := Unassigned;
  if aCell = nil then
    Exit(cvEmpty);
  if aCell.T = stctInlineStr then
  begin
    if not aCell.IsPresent('Is') then
      Exit(cvEmpty);
    aValue := RichText(aCell.&Is);
    Exit(cvText);
  end;
  if not aCell.Present[@aCell.V] then
    Exit(cvEmpty);
  Result := Decode(aCell.T, aCell.S, aCell.V, aValue);
end;

// a cell's v as a value; an inline string is not its
function TXlsxSheet.Decode(aKind: TCellTypeST; aStyle: cardinal; const aText: string; out aValue: Variant): TCellValueType;
begin
  case aKind of
    stctS:
      begin
        aValue := fBook.SharedString(StrToIntDef(aText, -1));
        Result := cvText;
      end;
    stctStr:
      begin
        aValue := DecodeText(aText);
        Result := cvText;
      end;
    stctB:
      begin
        aValue := (aText = '1') or SameText(aText, 'true');
        Result := cvBoolean;
      end;
    stctE:
      begin
        aValue := aText;
        Result := cvError;
      end;
  else
    var number: Double;
    if not TUtility.TryFloatFromText(aText.Trim, number) then
    begin // not a number: shown as it is
      aValue := aText;
      Exit(cvText);
    end;
    if fBook.IsDateStyle(aStyle) then
    begin
      aValue := VarFromDateTime(TUtility.SerialToDate(number, fBook.Date1904));
      Result := cvDate;
    end
    else
    begin
      aValue := number;
      Result := cvNumber;
    end;
  end;
end;

function TXlsxSheet.FormulaOf(aRow, aColumn: integer; out aFormula: TPeekFormula): boolean;
begin
  var cell: TPeekCell;
  var cellObject: TCellCT;
  case Peek(aRow, aColumn, cell, cellObject) of
    pkEnd:
      Exit(False);
    pkCell:
      begin
        if cell.Formula = nil then
          Exit(False);
        if FormulaIn(cell, aFormula) then
        begin
          aFormula.Text := DecodeText(aFormula.Text);
          Exit(True);
        end;
        cellObject := FindCell(aRow, aColumn);
      end;
  end;
  Result := (cellObject <> nil) and cellObject.IsPresent('F');
  if not Result then
    Exit;
  aFormula.Kind := cellObject.F.T;
  aFormula.Index := cellObject.F.Si;
  if aFormula.Kind = stcftDataTable then
    aFormula.Text := TableFormula(cellObject.F)
  else
    aFormula.Text := DecodeText(cellObject.F.XmlValue);
end;

function TXlsxSheet.FormulaText(aRow, aColumn: integer; out aText: string): boolean;
begin
  aText := '';
  var formula: TPeekFormula;
  if FormulaOf(aRow, aColumn, formula) then
    if (formula.Kind = stcftShared) and (formula.Text = '') then
    begin
      Find(akArray);
      var first: TCellCT;
      var at: TArea;
      if fShared.TryGetValue(formula.Index, first) and TArea.TryParse(first.R, at) then
      begin
        var why: string;
        if not ShiftFormula(DecodeText(first.F.XmlValue), TReferenceMap.Fill(aRow - at.Top, aColumn - at.Left), aText, why) then
          aText := '';
      end;
    end
    else
      aText := formula.Text;
  if aText = '' then
  begin
    var area: TArea;
    if (AreaAt(akArray, aRow, aColumn, area) or AreaAt(akDataTable, aRow, aColumn, area)) and
      ((area.Top <> aRow) or (area.Left <> aColumn)) then
      FormulaText(area.Top, area.Left, aText);
  end;
  Result := aText <> '';
end;

function TXlsxSheet.Unshare(aIndex: cardinal): boolean;
begin
  Find(akArray);
  var first: TCellCT;
  var area: TArea;
  if not fShared.TryGetValue(aIndex, first) then
    Exit(True); // no first cell: nothing the others could be read from
  var text: string := DecodeText(first.F.XmlValue);
  var checked, why, unknown: string;
  if not TArea.TryParse(first.F.Ref, area) or
    not StoredFormula(text, checked, why, unknown) then
    Exit(False);
  var at: TArea;
  TArea.TryParse(first.R, at);
  var rows: TXlsxRows := RowList(True);
  var firstRow, lastRow: integer;
  rows.Span(area.Top, area.Bottom, firstRow, lastRow);
  for var rowIndex: integer := firstRow to lastRow do
  begin
    var row: TRowCT := rows.Row(rowIndex);
    for var cell: TCellCT in row.C do
      if cell.IsPresent('F') and (cell.F.T = stcftShared) and (cell.F.Si = aIndex) then
      begin
        var moved: string;
        ShiftFormula(text, TReferenceMap.Fill(integer(row.R) - at.Top, TUtility.ColumnOf(cell.R) - at.Left), moved, why);
        cell.F.Clear('T');
        cell.F.Clear('Si');
        cell.F.Clear('Ref');
        cell.F.XmlValue := EncodeText(moved);
      end;
  end;
  ForgetFormulas;
  fBook.FormulaChanged;
  Result := True;
end;

// a dynamic array's cell
function TXlsxSheet.IsSpilled(aCell: TCellCT): boolean;
begin
  Result := (aCell.Cm > 0) and fBook.IsDynamicArray(aCell.Cm);
end;

// an array formula leaves the known areas, with another kind they are found again
procedure TXlsxSheet.ForgetFormula(aCell: TCellCT);
begin
  var area: TArea;
  if not StillFound(akArray) or (aCell.F.T <> stcftArray) or not TArea.TryParse(aCell.F.Ref, area) or
    not fAreas[akArray].Remove(area) then
    ForgetFormulas
  else if IsSpilled(aCell) then
    fAreas[akSpill].Remove(area);
end;

procedure TXlsxSheet.RemoveValue(aCell: TCellCT);
begin
  if (aCell.T = stctS) and aCell.Present[@aCell.V] then
    fBook.SharedStringReleased;
  if aCell.IsPresent('F') then
  begin
    if aCell.F.T <> stcftNormal then
      ForgetFormula(aCell);
    aCell.Clear('F');
    fBook.FormulaChanged;
  end;
  aCell.Clear('Is');
  aCell.Clear(@aCell.V);
  aCell.Clear(@aCell.T);
  // cell and value metadata (dynamic arrays, rich values) belong to the value
  aCell.Clear(@aCell.Cm);
  aCell.Clear(@aCell.Vm);
end;

function TXlsxSheet.CellForValue(aRow, aColumn: integer): TCellCT;
begin
  Result := CellForStyle(aRow, aColumn);
  RemoveValue(Result);
  fBook.ValueChanged;
end;

function TXlsxSheet.CellForFormula(aRow, aColumn: integer; aArea: boolean = False): TCellCT;
begin
  Result := CellForValue(aRow, aColumn);
  var rows: TXlsxRows := RowList(True);
  var rowIndex: integer;
  if rows.Find(aRow, rowIndex) then
    rows.FormulaAdded(rowIndex, aArea);
  fBook.FormulaChanged;
end;

procedure TXlsxSheet.PutNumber(aRow, aColumn: integer; aValue: Double);
begin
  CellForValue(aRow, aColumn).V := TUtility.FloatText(aValue, ftDouble);
end;

function TXlsxSheet.PutText(aRow, aColumn: integer; const aValue: string; aInline: boolean): boolean;
begin
  var index: integer := fBook.SharedStringIndex(aValue);
  Result := index >= 0;
  if not Result and not aInline then
    Exit;
  var cell: TCellCT := CellForValue(aRow, aColumn);
  if Result then
  begin
    cell.T := stctS;
    cell.V := IntToStr(index);
  end
  else
  begin
    cell.T := stctInlineStr;
    cell.&Is.T := EncodeText(aValue);
  end;
end;

procedure TXlsxSheet.PutBoolean(aRow, aColumn: integer; aValue: boolean);
begin
  var cell: TCellCT := CellForValue(aRow, aColumn);
  cell.T := stctB;
  cell.V := IntToStr(Ord(aValue));
end;

procedure TXlsxSheet.PutSerial(aRow, aColumn: integer; aSerial: Double; aStyle: cardinal);
begin
  var cell: TCellCT := CellForValue(aRow, aColumn);
  cell.S := aStyle;
  cell.V := TUtility.FloatText(aSerial, ftDouble);
end;

procedure TXlsxSheet.PutFormula(aRow, aColumn: integer; const aText: string);
begin
  CellForFormula(aRow, aColumn).F.XmlValue := EncodeText(aText);
end;

procedure TXlsxSheet.PutArray(const aArea: TArea; const aText: string);
begin
  var formula: TCellFormulaCT := CellForFormula(aArea.Top, aArea.Left, True).F;
  formula.T := stcftArray;
  formula.Ref := aArea.CellsAddress;
  formula.XmlValue := EncodeText(aText);
  if StillFound(akArray) then
    fAreas[akArray].Add(aArea);
end;

procedure TXlsxSheet.MoveValue(aFrom: TCellCT; aRow, aColumn: integer);
begin
  var target: TCellCT := CellForValue(aRow, aColumn);
  target.T := aFrom.T;
  target.V := aFrom.V;
  aFrom.Clear(@aFrom.V);
  aFrom.Clear(@aFrom.T);
end;

function TXlsxSheet.FirstValue(const aArea: TArea; out aRow, aColumn: integer): TCellCT;
begin
  aRow := 0;
  aColumn := 0;
  var rows: TXlsxRows := RowList(False);
  var first, last: integer;
  rows.Span(aArea.Top, aArea.Bottom, first, last);
  for var rowIndex: integer := first to last do
  begin
    var cellIndex: integer;
    FindInRow(rows.Row(rowIndex), aArea.Left, cellIndex);
    var cells: TCellCTList := rows.Row(rowIndex).C;
    while (cellIndex < cells.Count) and (TUtility.ColumnOf(cells[cellIndex].R) <= aArea.Right) do
    begin
      if HasValue(cells[cellIndex]) then
      begin
        aRow := rows.Number(rowIndex);
        aColumn := TUtility.ColumnOf(cells[cellIndex].R);
        Exit(cells[cellIndex]);
      end;
      Inc(cellIndex);
    end;
  end;
  Result := nil;
end;

procedure TXlsxSheet.ClearValues(const aArea: TArea; const aClearable: TFunc<integer, integer, boolean>);
begin
  var rows: TXlsxRows := RowList(False);
  var rowIndex, last: integer;
  rows.Span(aArea.Top, aArea.Bottom, rowIndex, last);
  while rowIndex <= last do
  begin
    var row: TRowCT := rows.Row(rowIndex);
    var cellIndex: integer;
    FindInRow(row, aArea.Left, cellIndex);
    while (cellIndex < row.C.Count) and (TUtility.ColumnOf(row.C[cellIndex].R) <= aArea.Right) do
    begin
      var cell: TCellCT := row.C[cellIndex];
      if HasValue(cell) then
      begin
        if not aClearable(row.R, TUtility.ColumnOf(cell.R)) then
        begin
          Inc(cellIndex);
          Continue;
        end;
        Objects(True);
        RemoveValue(cell);
        fBook.ValueChanged;
      end;
      if IsBare(cell, ['S', 'Ph', 'ExtLst']) then
      begin
        Objects(True);
        row.Remove(cell);
      end
      else
        Inc(cellIndex);
    end;
    if (row.C.Count = 0) and IsBare(row, ['S', 'CustomFormat', 'Ht', 'Hidden', 'CustomHeight', 'OutlineLevel', 'Collapsed',
      'ThickTop', 'ThickBot', 'Ph', 'ExtLst']) then
    begin
      Objects(True);
      rows.Delete(rowIndex);
      Dec(last);
    end
    else
      Inc(rowIndex);
  end;
end;

{$ENDREGION}

end.
