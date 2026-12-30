unit ProRock.Calcite.Xlsx.Tables;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses ProRock.Calcite.Utility, ProRock.Calcite.Shift, ProRock.Calcite.Types, ProRock.Calcite.Xlsx, ProRock.Calcite.Xlsx.Sheet,
  ProRock.Calcite.Xlsx.Shift.Places, ProRock.Calcite.Xlsx.Objects, ProRock.Calcite.Xlsx.Run;

type
  // a sort's key: the table's column from 0
  TSortKey = record
    Column: integer;
    Descending: boolean;
  end;

  TXlsxTables = class abstract
  public
    // a table over aArea of aSheet; aName '' - Excel's TableN. The table's id; 0 with aWhy when refused, nothing changed then
    class function Add(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; const aArea: TArea; const aName: string;
      out aWhy: string): integer; static;
    // the table gone, its cells cleared with their formats, what names it #REF!. Why when refused, nothing changed then
    class function Delete(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId: integer): string; static;
    // the table gone, its style's look in its cells; what names it gets their addresses. Why when refused, nothing changed then
    class function ConvertToRange(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId: integer): string; static;
    // named aName in its part and in all that names it. Why when refused, nothing changed then
    class function Rename(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId: integer; const aName: string): string; static;
    // the same for the column with id aColumn, its header cell too
    class function RenameColumn(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId, aColumn: integer; const aName: string): string; static;
    // the totals row shown or hidden; aBeside the first thing beside the table moved too ('' none). Why when refused, nothing changed then
    class function ShowTotals(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId: integer; aShow: boolean;
      out aBeside: string): string; static;
    // aCount rows before data row aIndex (one past the last: under it); an empty table's first is its insert row; aBeside as ShowTotals'
    class function InsertRows(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId, aIndex, aCount: integer;
      out aBeside: string): string; static;
    // aCount data rows from aIndex deleted, whole sheet rows; all of them: the first stays, emptied, the table's insert row
    class function DeleteRows(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId, aIndex, aCount: integer;
      out aBeside: string): string; static;
    // a column before column aIndex (from 1; one past the last: right of it), a whole sheet column; aName '' or aTaken: Excel's ColumnN
    class function InsertColumn(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId, aIndex: integer; const aName: string;
      out aBeside: string; out aTaken: boolean): string; static;
    // column aIndex deleted with its whole sheet column; aBeside: what stood above or under the table right of it
    class function DeleteColumn(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId, aIndex: integer; out aBeside: string): string; static;
    // the table's style as the file names it, '' - none
    class function StyleOf(const aTable: TXlsxTable): string; static;
    // the style named aName in any case, '' - none; stripes and the like stay. Why when refused, nothing changed then
    class function SetStyle(aBook: TXlsxBook; aStore: TXlsxSheet; aId: integer; const aName: string): string; static;
    // the total of the column with id aColumn: a function, or with ttNone the label aText ('' - nothing); a hidden row keeps it
    class function SetTotal(aBook: TXlsxBook; aStore: TXlsxSheet; aId, aColumn: integer; aTotal: TTableTotal;
      const aText: string): string; static;
    // column aIndex (from 0): its function and its label
    class function TotalOf(const aTable: TXlsxTable; aIndex: integer; out aText: string): TTableTotal; static;
    // column aIndex's (from 0) formula as the file stores it, the first body row's; '' - not a calculated column
    class function FormulaOf(const aTable: TXlsxTable; aIndex: integer): string; static;
    // the column with id aColumn made calculated by aText or with '' plain again; its cells are the caller's. Why when refused
    class function SetFormula(aStore: TXlsxSheet; aId, aColumn: integer; const aText: string): string; static;
    // Excel's sort of the rows, the first key the main one; aStale: sorted by formulas' results that may be stale. Why when refused
    class function Sort(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId: integer; const aKeys: TArray<TSortKey>;
      out aStale: boolean): string; static;
  end;

implementation

uses System.SysUtils, System.RegularExpressions, System.Character, System.Math, System.Generics.Collections,
  System.Generics.Defaults, ProRock.Xmlite, ProRock.Office.Ooxml,
  ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Calcite.NumberFormats, ProRock.Calcite.Formulas, ProRock.Calcite.Xlsx.Rows,
  ProRock.Calcite.Xlsx.TableStyles;

const
  cGone = 'the table is no longer on the sheet';
  cColumnGone = 'the column is no longer in the table';
  cTotalKinds: array[TTableTotal] of TTotalsRowFunctionST = (sttrfNone, sttrfSum, sttrfAverage, sttrfCount, sttrfCountNums,
    sttrfMax, sttrfMin, sttrfStdDev, sttrfVar, sttrfCustom);
  // SUBTOTAL's function for each: the ones that skip hidden rows
  cSubtotals: array[TTotalsRowFunctionST] of integer = (0, 109, 105, 104, 101, 103, 102, 107, 110, 0);

function IsTaken(const aNames: TArray<string>; const aName: string): boolean;
begin
  for var taken: string in aNames do
    if AnsiSameText(taken, aName) then
      Exit(True);
  Result := False;
end;

// the names of the workbook's tables but aExcept and its defined names: a table's name is none of them
function TakenNames(aRun: TXlsxRun; aExcept: TTableE = nil): TArray<string>;
begin
  Result := nil;
  for var sheet: TXlsxNamedSheet in aRun.Sheets do
    for var table: TXlsxTable in sheet.Store.Tables do
      if (table.Table <> nil) and (table.Table <> aExcept) then
        Result := Result + [table.Name, DecodeText(string(table.Table.Name))];
  var workbook: TWorkbookE := aRun.Book.Package.Part<TWorkbookE>(aRun.Book.WorkbookPart);
  if (workbook <> nil) and workbook.IsPresent('DefinedNames') then
    for var defined: TDefinedNameCT in workbook.DefinedNames.DefinedName do
      Result := Result + [DecodeText(string(defined.Name))];
end;

// R1C1, RC, R2C: Excel reads them as cells
function IsR1C1(const aName: string): boolean;
begin
  var index: integer := 1;
  if (index > aName.Length) or (UpCase(aName[index]) <> 'R') then
    Exit(False);
  Inc(index);
  while (index <= aName.Length) and CharInSet(aName[index], ['0' .. '9']) do
    Inc(index);
  if (index > aName.Length) or (UpCase(aName[index]) <> 'C') then
    Exit(False);
  Inc(index);
  while (index <= aName.Length) and CharInSet(aName[index], ['0' .. '9']) do
    Inc(index);
  Result := index > aName.Length;
end;

// why Excel would not take a table's name, '' when it would
function NameError(const aName: string): string;
begin
  Result := '';
  if aName = '' then
    Exit('it is empty');
  if aName.Length > 255 then
    Exit('it is longer than 255 characters');
  var area: TArea;
  if TArea.TryParse(aName, area) or IsR1C1(aName) or SameText(aName, 'R') or SameText(aName, 'C') then
    Exit('Excel reads it as a cell reference');
  for var index := 1 to aName.Length do
  begin
    var c: char := aName[index];
    if c.IsLetter or c.IsSurrogate or (c = '_') or (c = '\') then
      Continue;
    if index = 1 then
      Exit('a name starts with a letter, an underscore or a backslash');
    if not c.IsDigit and (c <> '.') then
      Exit(Format('a name has letters, digits, periods and underscores only, not "%s"', [c]));
  end;
end;

// the header cell as Excel would show it: the column's name comes from it. False with aWhy when Calcite cannot tell
function HeaderText(aBook: TXlsxBook; aStore: TXlsxSheet; aRow, aColumn: integer; out aText, aWhy: string): boolean;
begin
  Result := True;
  aText := '';
  aWhy := '';
  var value: Variant;
  case aStore.ValueAt(aRow, aColumn, value) of
    cvEmpty:
      if aStore.FormulaText(aRow, aColumn, aText) then
      begin
        aText := '';
        aWhy := Format('the header cell %s holds a formula with no result in the file: Excel names the column by the ' +
          'result - write the header as text', [TUtility.CellName(aRow, aColumn)]);
        Result := False;
      end;
    cvText, cvError:
      aText := string(value);
    cvBoolean:
      if boolean(value) then
        aText := 'TRUE'
      else
        aText := 'FALSE';
    cvNumber, cvDate:
      begin
        var code: string := aBook.FormatOf(aStore.EffectiveStyle(aRow, aColumn)).NumberFormat;
        if SameText(code, 'General') then
          aText := ShownNumber(Double(value), code)
        else
        begin
          aWhy := Format('the header cell %s holds a number in a format of its own (%s): Excel names the column as the cell ' +
            'shows it, Calcite does not yet - write the header as text', [TUtility.CellName(aRow, aColumn), code]);
          Result := False;
        end;
      end;
  end;
end;

// Excel's names from header texts: an empty one is Column1..., one met before or in a kept column (aKept) gets the counter
procedure UniqueNames(var aNames: TArray<string>; const aKept: TArray<boolean>);
begin
  var taken: TArray<string> := Copy(aNames);
  var counter: integer := 0;
  for var index := 0 to High(aNames) do
  begin
    if (aKept <> nil) and aKept[index] then
      Continue;
    var stem: string := aNames[index];
    if stem = '' then
      stem := 'Column'
    else
    begin
      var met: boolean := False;
      for var other := 0 to High(aNames) do
        met := met or (other <> index) and ((other < index) or (aKept <> nil) and aKept[other]) and
          AnsiSameText(aNames[other], stem);
      if not met then
        Continue;
    end;
    var made: string;
    repeat
      Inc(counter);
      made := stem + IntToStr(counter);
    until not IsTaken(taken, made);
    aNames[index] := made;
    taken := taken + [made];
  end;
end;

// the columns' names from the header row, as Excel makes them (UniqueNames). Why, or ''
function HeaderNames(aBook: TXlsxBook; aStore: TXlsxSheet; const aArea: TArea; out aNames: TArray<string>): string;
begin
  SetLength(aNames, aArea.Right - aArea.Left + 1);
  for var index := 0 to High(aNames) do
    if not HeaderText(aBook, aStore, aArea.Top, aArea.Left + index, aNames[index], Result) then
      Exit;
  Result := '';
  UniqueNames(aNames, nil);
end;

// what stands in the way of a new table over aArea, or ''; it takes merged areas inside apart
function AreaBlocker(aStore: TXlsxSheet; const aArea: TArea): string;
begin
  Result := '';
  for var table: TXlsxTable in aStore.Tables do
    if not table.Reads then
      Exit(Format('a table of the sheet does not read (%s)', [table.Part]))
    else if table.Area.Overlaps(aArea) then
      Exit('A table can''t overlap another table.');
  if aStore.AreasOver(akPivot, aArea) <> nil then
    Exit('A table cannot overlap a range that contains a PivotTable report, query results, protected cells or another table.');
  for var kind: TAreaKind in [akArray, akSpill, akDataTable] do
    for var formula: TArea in aStore.AreasOver(kind, aArea) do
      if (kind = akDataTable) or (formula.Bottom > formula.Top) or (formula.Right > formula.Left) then
        Exit('Multi-cell array formulas aren''t allowed in tables.');
  for var merged: TArea in aStore.AreasOver(akMerge, aArea) do
    if not aArea.Contains(merged) then
      Exit(Format('the merged area %s crosses the table''s edge: Excel grows the table over it, Calcite does not',
        [merged.CellsAddress]));
  var sheet: TWorksheetE := aStore.Objects(False);
  var filter: TArea;
  if sheet.IsPresent('AutoFilter') and TArea.TryParse(sheet.AutoFilter.Ref, filter) and filter.Overlaps(aArea) then
    Result := Format('the sheet''s own filter (%s) is under the table: Excel removes it, Calcite does not yet',
      [filter.CellsAddress]);
end;

// what stands in the way of a new table over aArea, '' when nothing does; one row alone: aArea with the row under it
function AddBlocker(aStore: TXlsxSheet; var aArea: TArea): string;
begin
  if aArea.Top = aArea.Bottom then
  begin
    if aArea.Bottom = TUtility.cMaxRow then
      Exit('a table has a row under its header, and the sheet has none there');
    Inc(aArea.Bottom);
    for var column := aArea.Left to aArea.Right do
    begin
      var cell: TCellCT := aStore.FindCell(aArea.Bottom, column);
      if (cell <> nil) and HasValue(cell) then
        Exit(Format('a table of one row takes the row under it, and %s is not empty: Excel moves those cells down, ' +
          'Calcite does not', [TUtility.CellName(aArea.Bottom, column)]));
    end;
  end;
  Result := AreaBlocker(aStore, aArea);
end;

// aName '' - none; a table without the element gets Excel's: row stripes only
procedure WriteStyle(aTable: TTableCT; const aName: string);
begin
  var isNew: boolean := not aTable.IsPresent('TableStyleInfo');
  if isNew and (aName = '') then
    Exit;
  var style: TTableStyleInfoCT := aTable.TableStyleInfo;
  if aName = '' then
    style.Clear(@style.Name)
  else
    style.Name := EncodeText(aName);
  if not isNew then
    Exit;
  style.ShowFirstColumn := False;
  style.SetPresent(@style.ShowFirstColumn);
  style.ShowLastColumn := False;
  style.SetPresent(@style.ShowLastColumn);
  style.ShowRowStripes := True;
  style.SetPresent(@style.ShowRowStripes);
  style.ShowColumnStripes := False;
  style.SetPresent(@style.ShowColumnStripes);
end;

// a table as Excel makes one: the header row, no totals row, a filter over all of it; aEmpty: no rows yet
function NewTable(aId: cardinal; const aName, aStyle: string; const aArea: TArea; const aColumns: TArray<string>;
  aEmpty: boolean): TTableE;
begin
  Result := TTableE.Create;
  Result.Id := aId;
  Result.Name := EncodeText(aName);
  Result.DisplayName := EncodeText(aName);
  Result.Ref := aArea.CellsAddress;
  if aEmpty then
  begin
    Result.InsertRow := True;
    Result.SetPresent(@Result.InsertRow);
  end;
  Result.TotalsRowShown := False;
  Result.SetPresent(@Result.TotalsRowShown);
  Result.AutoFilter.Ref := aArea.CellsAddress;
  for var index := 0 to High(aColumns) do
  begin
    var column: TTableColumnCT := TTableColumnCT.Create;
    column.Id := index + 1;
    column.Name := EncodeText(aColumns[index]);
    Result.TableColumns.TableColumn.Add(column);
  end;
  Result.TableColumns.Count := Length(aColumns);
  Result.TableColumns.SetPresent(@Result.TableColumns.Count);
  WriteStyle(Result, aStyle);
end;

// why aName is not one for a table of the workbook, aExcept its own; '' when it is
function NameRefusal(const aName: string; const aTaken: TArray<string>): string;
begin
  Result := NameError(aName);
  if (Result = '') and IsTaken(aTaken, aName) then
    Result := 'a table or a defined name of the workbook has it';
  if Result <> '' then
    Result := Format('the name "%s" is not one Excel takes: %s', [aName, Result]);
end;

// the table's name: aWanted by Excel's rules for names, '' - the lowest TableN free in the workbook. Why, or ''
function PickName(aRun: TXlsxRun; const aWanted: string; out aName: string): string;
begin
  Result := '';
  var taken: TArray<string> := TakenNames(aRun);
  aName := aWanted;
  if aName = '' then
  begin
    var number: integer := 0;
    repeat
      Inc(number);
      aName := 'Table' + IntToStr(number);
    until not IsTaken(taken, aName);
    Exit;
  end;
  Result := NameRefusal(aName, taken);
end;

// the header cells as the columns' names: Excel writes them as texts
procedure WriteHeaders(aStore: TXlsxSheet; const aArea: TArea; const aColumns: TArray<string>);
begin
  for var index := 0 to High(aColumns) do
  begin
    var value: Variant;
    var formula: string;
    if (aStore.ValueAt(aArea.Top, aArea.Left + index, value) <> cvText) or (string(value) <> aColumns[index]) or
      aStore.FormulaText(aArea.Top, aArea.Left + index, formula) then
      aStore.PutText(aArea.Top, aArea.Left + index, aColumns[index], True);
  end;
end;

class function TXlsxTables.Add(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; const aArea: TArea; const aName: string;
  out aWhy: string): integer;
begin
  Result := 0;
  var store: TXlsxSheet := aSheet.Store;
  var area: TArea := aArea;
  var tableName: string;
  var columns: TArray<string>;
  aWhy := '';
  if not aRun.Book.CanAddParts then
    aWhy := 'the package has no content types: a part cannot be added';
  if aWhy = '' then
    aWhy := AddBlocker(store, area);
  if aWhy = '' then
    aWhy := PickName(aRun, aName, tableName);
  if aWhy = '' then
    aWhy := HeaderNames(aRun.Book, store, area, columns);
  if aWhy <> '' then
    Exit;
  var id: cardinal := 0;
  for var sheet: TXlsxNamedSheet in aRun.Sheets do
    for var table: TXlsxTable in sheet.Store.Tables do
      if (table.Table <> nil) and (table.Table.Id > id) then
        id := table.Table.Id;
  id := aRun.Book.NewId(0, id);
  if not store.AddTable(NewTable(id, tableName, aRun.Book.DefaultTableStyle, area, columns, aArea.Top = aArea.Bottom)) then
  begin
    aWhy := 'the package does not take the table''s part';
    Exit;
  end;
  store.RemoveMerges(area);
  WriteHeaders(store, area, columns);
  Result := integer(id);
end;

// what Excel clears with the table's cells and Calcite cannot clear yet, '' when there is none
function ClearBlocker(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; const aArea: TArea): string;
begin
  Result := aRun.Standing(aSheet, aArea, TCellsAct.caClear);
  if Result <> '' then
    Result := Format('the table''s cells hold %s: Excel clears it with them, Calcite does not yet', [Result]);
end;

// Excel takes a table's slicers with it, Calcite cannot yet: left behind they make Excel repair the file; '' when there is none
function SlicerBlocker(aBook: TXlsxBook; const aTable: TXlsxTable): string;
begin
  Result := '';
  for var relationship: TRelationshipOoxml in aBook.Package.Relationships(aBook.WorkbookPart, cSlicerCache) do
  begin
    var cache: TSlicerCache := aBook.Package.Part<TSlicerCache>(relationship.Part);
    if cache = nil then
      Exit(Format('a slicer that does not read (%s)', [relationship.Part]));
    for var index: integer := 0 to cache.XmlUnknown.Count - 1 do
      if TRegEx.IsMatch(cache.XmlUnknown[index].Xml, Format('tableSlicerCache\s[^>]*\btableId\s*=\s*["'']%d["'']', [aTable.Id])) then
        Exit('it has a slicer: Excel removes it with the table, Calcite does not yet');
  end;
end;

// the area's cells as Excel's Clear leaves them: no value, the default format
procedure ClearCells(aStore: TXlsxSheet; const aArea: TArea);
begin
  aStore.Objects(True);
  for var at: TGridCell in aStore.RowList(True).Cells(aArea) do
    at.Cell.Clear(@at.Cell.S);
  aStore.ClearValues(aArea,
    function(aRow, aColumn: integer): boolean
    begin
      Result := True;
    end);
  for var row := aArea.Top to aArea.Bottom do
    for var column := aArea.Left to aArea.Right do
      if aStore.EffectiveStyle(row, column) <> 0 then
      begin
        var cell: TCellCT := aStore.CellForStyle(row, column);
        cell.Clear(@cell.S);
      end;
end;

class function TXlsxTables.Delete(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId: integer): string;
begin
  var store: TXlsxSheet := aSheet.Store;
  var found: TXlsxTable;
  if not store.FindTable(aId, False, found) then
    Exit(cGone);
  Result := SlicerBlocker(aRun.Book, found);
  if Result = '' then
    Result := ClearBlocker(aRun, aSheet, found.Area);
  if Result <> '' then
    Exit;
  Result := aRun.DropTables(aSheet, [found.Name]);
  if Result <> '' then
    Exit;
  store.RemoveTable(found);
  ClearCells(store, found.Area);
end;

{$REGION 'the look of a table made a range'}

type
  // what a table's style shows put into the styles of its cells, as Excel's Convert to Range does: a cell's own format stays
  TLookWriter = class
  private type
    // packed: compared as it lies in memory
    TPair = packed record
      Look: TDxfCT;
      Style: cardinal;
      Sides: TCellSides;
    end;
  private
    fBook: TXlsxBook;
    fStore: TXlsxSheet;
    fLook: TTableLook;
    fArea: TArea;
    fStyles: TDictionary<TPair, cardinal>;
    fLines: TDictionary<cardinal, TCellSides>;
    fAbove: TArray<TCellSides>; // the row above's own lines, as they were
    function LinesOf(aStyle: cardinal): TCellSides;
    // the own lines of a cell beside the table; none beyond the sheet
    function LinesAt(aRow, aColumn: integer): TCellSides;
    function StyleFor(aStyle: cardinal; aLook: TDxfCT; aSides: TCellSides): cardinal;
    procedure WriteRow(aRow: integer);
  public
    constructor Create(aBook: TXlsxBook; aStore: TXlsxSheet; const aTable: TXlsxTable; const aName: string);
    destructor Destroy; override;
    procedure Write;
  end;

constructor TLookWriter.Create(aBook: TXlsxBook; aStore: TXlsxSheet; const aTable: TXlsxTable; const aName: string);
begin
  fBook := aBook;
  fStore := aStore;
  fArea := aTable.Area;
  fStyles := TDictionary<TPair, cardinal>.Create;
  fLines := TDictionary<cardinal, TCellSides>.Create;
  fLook := TTableLook.Create(aBook.Styles, aName, aTable.Table.TableStyleInfo, TableParts(aTable),
    function(aRow: integer): boolean
    begin
      Result := aStore.AxisOf(True, aRow).Hidden;
    end,
    function(aColumn: integer): boolean
    begin
      Result := aStore.AxisOf(False, aColumn).Hidden;
    end);
end;

destructor TLookWriter.Destroy;
begin
  fLook.Free;
  fLines.Free;
  fStyles.Free;
  inherited;
end;

function TLookWriter.LinesOf(aStyle: cardinal): TCellSides;
begin
  if fLines.TryGetValue(aStyle, Result) then
    Exit;
  Result := [];
  var format: TCellFormat := fBook.FormatOf(aStyle);
  for var side: TCellSide in cAllSides do
    if format.Borders[side].LineStyle <> lsNone then
      Include(Result, side);
  fLines.Add(aStyle, Result);
end;

function TLookWriter.LinesAt(aRow, aColumn: integer): TCellSides;
begin
  Result := [];
  if (aRow >= 1) and (aRow <= TUtility.cMaxRow) and (aColumn >= 1) and (aColumn <= TUtility.cMaxColumn) then
    Result := LinesOf(fStore.EffectiveStyle(aRow, aColumn));
end;

function TLookWriter.StyleFor(aStyle: cardinal; aLook: TDxfCT; aSides: TCellSides): cardinal;
var
  pair: TPair;
begin
  pair.Look := aLook;
  pair.Style := aStyle;
  pair.Sides := aSides;
  if fStyles.TryGetValue(pair, Result) then
    Exit;
  Result := aStyle;
  var changed: integer := fBook.StyleWith(aStyle, aLook, True, aSides);
  if changed >= 0 then
    Result := changed;
  fStyles.Add(pair, Result);
end;

// an edge is one line: a cell's own there, on either side of it, keeps the look's away
procedure TLookWriter.WriteRow(aRow: integer);
begin
  var before: TCellSides := LinesAt(aRow, fArea.Left - 1);
  for var column: integer := fArea.Left to fArea.Right do
  begin
    var style: cardinal := fStore.EffectiveStyle(aRow, column);
    var own: TCellSides := LinesOf(style);
    var sides: TCellSides := cAllSides;
    if beBottom in fAbove[column - fArea.Left] then
      Exclude(sides, beTop);
    if beRight in before then
      Exclude(sides, beLeft);
    if (aRow = fArea.Bottom) and (beTop in LinesAt(aRow + 1, column)) then
      Exclude(sides, beBottom);
    if (column = fArea.Right) and (beLeft in LinesAt(aRow, column + 1)) then
      Exclude(sides, beRight);
    var changed: cardinal := StyleFor(style, fLook.At(aRow, column), sides);
    if changed <> style then
      fStore.CellForStyle(aRow, column).S := changed;
    fAbove[column - fArea.Left] := own;
    before := own;
  end;
end;

procedure TLookWriter.Write;
begin
  SetLength(fAbove, fArea.Right - fArea.Left + 1);
  for var column: integer := fArea.Left to fArea.Right do
    fAbove[column - fArea.Left] := LinesAt(fArea.Top - 1, column);
  for var row: integer := fArea.Top to fArea.Bottom do
    WriteRow(row);
end;

// no style, or one the workbook has not: nothing written
procedure WriteLook(aBook: TXlsxBook; aStore: TXlsxSheet; const aTable: TXlsxTable);
begin
  var name: string := aBook.TableStyle(TXlsxTables.StyleOf(aTable));
  if name = '' then
    Exit;
  var writer: TLookWriter := TLookWriter.Create(aBook, aStore, aTable, name);
  try
    writer.Write;
  finally
    writer.Free;
  end;
end;

{$ENDREGION}

// the rows read before anything changes: one at fault tells an issue, and the user's OnIssue may raise
procedure ReadRows(aStore: TXlsxSheet; aTop, aBottom: integer);
begin
  for var at: TGridRow in aStore.RowList(False).Rows(aTop, aBottom) do
    if at.Row = nil then
      Break;
end;

class function TXlsxTables.ConvertToRange(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId: integer): string;
begin
  var store: TXlsxSheet := aSheet.Store;
  var found: TXlsxTable;
  if not store.FindTable(aId, False, found) then
    Exit(cGone);
  Result := SlicerBlocker(aRun.Book, found);
  if Result <> '' then
    Exit;
  var columns: TArray<string>;
  SetLength(columns, found.ColumnCount);
  for var index: integer := 0 to High(columns) do
    columns[index] := found.ColumnName(index);
  aRun.Book.ReadLooks;
  ReadRows(store, found.Area.Top - 1, found.Area.Bottom + 1);
  var cells: TTableCells := TTableCells.Create(aSheet.Name, found.Name, TableParts(found), columns);
  try
    Result := aRun.TableToCells(aSheet, cells);
  finally
    cells.Free;
  end;
  if Result <> '' then
    Exit;
  if found.Table.IsPresent('AutoFilter') then // Excel's: with the filter's buttons every row, one hidden by hand too
    store.ShowRows(found.DataTop, found.DataBottom);
  WriteLook(aRun.Book, store, found);
  store.RemoveTable(found);
end;

class function TXlsxTables.Rename(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId: integer; const aName: string): string;
begin
  Result := '';
  var table: TXlsxTable;
  if not aSheet.Store.FindTable(aId, False, table) then
    Exit(cGone);
  if (aName = table.Name) and (aName = DecodeText(string(table.Table.Name))) then
    Exit;
  Result := NameRefusal(aName, TakenNames(aRun, table.Table));
  if Result = '' then
    Result := aRun.RenameTable(aSheet, table.Name, '', aName);
  if (Result <> '') or not aSheet.Store.FindTable(aId, True, table) then
    Exit;
  table.Table.Name := EncodeText(aName);
  table.Table.DisplayName := EncodeText(aName);
end;

// why Excel would not take aName for column aIndex (from 0), '' when it would
function ColumnNameRefusal(const aTable: TXlsxTable; aIndex: integer; const aName: string): string;
begin
  Result := '';
  if aName = '' then
    Result := 'it is empty'
  else if aName.Length > 255 then
    Result := 'it is longer than 255 characters'
  else
    for var index := 0 to aTable.ColumnCount - 1 do
      if (index <> aIndex) and AnsiSameText(aTable.ColumnName(index), aName) then
        Result := 'another column of the table has it';
  if Result <> '' then
    Result := Format('the name "%s" is not one Excel takes: %s', [aName, Result]);
end;

class function TXlsxTables.RenameColumn(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId, aColumn: integer; const aName: string): string;
begin
  var store: TXlsxSheet := aSheet.Store;
  var table: TXlsxTable;
  if not store.FindTable(aId, False, table) then
    Exit(cGone);
  Result := cColumnGone;
  for var index := 0 to table.ColumnCount - 1 do
    if table.ColumnId(index) = aColumn then
    begin
      if aName = table.ColumnName(index) then
        Exit('');
      Result := ColumnNameRefusal(table, index, aName);
      if Result <> '' then
        Exit;
      ReadRows(store, table.Area.Top, table.Area.Top);
      Result := aRun.RenameTable(aSheet, table.Name, table.ColumnName(index), aName);
      if (Result <> '') or not store.FindTable(aId, True, table) then
        Exit;
      table.Table.TableColumns.TableColumn[index].Name := EncodeText(aName);
      if table.DataTop > table.Area.Top then
        store.PutText(table.Area.Top, table.Area.Left + index, aName, True);
      Exit;
    end;
end;

// the first thing left or right of the table from aRow down, as 'a cell (E17)'; '' when nothing
function Beside(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; const aTable: TXlsxTable; aRow: integer;
  aBottom: integer = TUtility.cMaxRow): string;
begin
  Result := '';
  if aTable.Area.Left > 1 then
    Result := aRun.Standing(aSheet, TArea.Make(aRow, 1, aBottom, aTable.Area.Left - 1), TCellsAct.caMove);
  if (Result = '') and (aTable.Area.Right < TUtility.cMaxColumn) then
    Result := aRun.Standing(aSheet, TArea.Make(aRow, aTable.Area.Right + 1, aBottom, TUtility.cMaxColumn), TCellsAct.caMove);
end;

// the first thing above or under the table from aColumn on, as Beside tells it
function Along(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; const aTable: TXlsxTable; aColumn: integer;
  aRight: integer = TUtility.cMaxColumn): string;
begin
  Result := '';
  if aTable.Area.Top > 1 then
    Result := aRun.Standing(aSheet, TArea.Make(1, aColumn, aTable.Area.Top - 1, aRight), TCellsAct.caMove);
  if (Result = '') and (aTable.Area.Bottom < TUtility.cMaxRow) then
    Result := aRun.Standing(aSheet, TArea.Make(aTable.Area.Bottom + 1, aColumn, TUtility.cMaxRow, aRight), TCellsAct.caMove);
end;

// column aIndex's total cell: its label, or its function's formula in the body's number format (a count: General)
procedure WriteTotal(aBook: TXlsxBook; aStore: TXlsxSheet; const aTable: TXlsxTable; aIndex: integer);
begin
  var column: TTableColumnCT := aTable.Table.TableColumns.TableColumn[aIndex];
  var row: integer := aTable.Area.Bottom;
  var at: integer := aTable.Area.Left + aIndex;
  aStore.ClearValues(TArea.Make(row, at, row, at),
    function(aRow, aColumn: integer): boolean
    begin
      Result := True;
    end);
  var kind: TTotalsRowFunctionST := column.TotalsRowFunction;
  if kind = sttrfNone then
  begin
    if column.TotalsRowLabel <> '' then
      aStore.PutText(row, at, DecodeText(string(column.TotalsRowLabel)), True);
    Exit;
  end;
  if kind = sttrfCustom then
  begin
    if column.IsPresent('TotalsRowFormula') then
      aStore.PutFormula(row, at, DecodeText(column.TotalsRowFormula.XmlValue));
    Exit;
  end;
  aStore.PutFormula(row, at, Format('SUBTOTAL(%d,%s%s)', [cSubtotals[kind], aTable.Name, ColumnBrackets(aTable.ColumnName(aIndex))]));
  var code: string := 'General';
  if not (kind in [sttrfCount, sttrfCountNums]) and (aTable.DataBottom >= aTable.DataTop) then
    code := aBook.FormatOf(aStore.EffectiveStyle(aTable.DataTop, at)).NumberFormat;
  aStore.SetStyles(TArea.Make(row, at, row, at),
    function(aStyle: cardinal): cardinal
    begin
      var format: TCellFormat := aBook.FormatOf(aStyle);
      Result := aStyle;
      if SameText(format.NumberFormat, code) then
        Exit;
      format.NumberFormat := code;
      var changed: integer := aBook.ChangedStyle(aStyle, [asNumberFormat], [], format);
      if changed >= 0 then
        Result := cardinal(changed);
    end, False);
end;

// column aIndex's total cell takes the look the part remembers for it (Excel's totalsRowDxfId): the table's, the column's over it
procedure TotalLook(aBook: TXlsxBook; aStore: TXlsxSheet; const aTable: TXlsxTable; aIndex: integer);
var
  dxfs: TArray<TDxfCT>;

  procedure Add(aIndex: cardinal);
  begin
    var styles: TStyleSheetE := aBook.Styles;
    if (styles <> nil) and styles.IsPresent('Dxfs') and (aIndex < cardinal(styles.Dxfs.Dxf.Count)) then
      dxfs := dxfs + [styles.Dxfs.Dxf[aIndex]];
  end;

begin
  dxfs := nil;
  var table: TTableE := aTable.Table;
  var column: TTableColumnCT := table.TableColumns.TableColumn[aIndex];
  if table.Present[@table.TotalsRowDxfId] then
    Add(table.TotalsRowDxfId);
  if column.Present[@column.TotalsRowDxfId] then
    Add(column.TotalsRowDxfId);
  if dxfs = nil then
    Exit;
  var look: TDxfCT := TTableLook.Joined(dxfs);
  try
    var at: integer := aTable.Area.Left + aIndex;
    var style: cardinal := aStore.EffectiveStyle(aTable.Area.Bottom, at);
    var changed: integer := aBook.StyleWith(style, look, False, cAllSides);
    if (changed >= 0) and (cardinal(changed) <> style) then
      aStore.CellForStyle(aTable.Area.Bottom, at).S := changed;
  finally
    look.Free;
  end;
end;

// a totals row just shown: its cells by what the part holds for them
procedure WriteTotals(aBook: TXlsxBook; aStore: TXlsxSheet; aId: integer);
begin
  var found: TXlsxTable;
  if not aStore.FindTable(aId, True, found) then
    Exit;
  for var index := 0 to found.ColumnCount - 1 do
  begin
    WriteTotal(aBook, aStore, found, index);
    TotalLook(aBook, aStore, found, index);
  end;
end;

// aChange as one of aTable's own: what it inserts joins aPart (a delete: tpNone, or its totals row)
function OfTable(const aTable: TXlsxTable; aPart: TTablePart; const aChange: TSheetChange): TSheetChange;
begin
  Result := aChange;
  Result.Joins := aPart;
  Result.Table := TableParts(aTable);
end;

class function TXlsxTables.ShowTotals(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId: integer; aShow: boolean;
  out aBeside: string): string;
begin
  aBeside := '';
  var store: TXlsxSheet := aSheet.Store;
  var found: TXlsxTable;
  if not store.FindTable(aId, False, found) then
    Exit(cGone);
  Result := '';
  if (found.DataBottom < found.Area.Bottom) = aShow then
    Exit;
  if aShow and (found.Area.Bottom >= TUtility.cMaxRow) then
    Exit('the table reaches the sheet''s last row');
  var totals: TArea := TArea.Make(found.Area.Bottom, found.Area.Left, found.Area.Bottom, found.Area.Right);
  // Excel moves what is under the table in its columns, Calcite the whole sheet rows; with nothing there the row is taken in place
  var under: string := '';
  if found.Area.Bottom < TUtility.cMaxRow then
    under := aRun.Standing(aSheet, TArea.Make(found.Area.Bottom + 1, found.Area.Left, TUtility.cMaxRow, found.Area.Right),
      TCellsAct.caMove);
  if not aShow and (under = '') then
    Result := ClearBlocker(aRun, aSheet, totals)
  else if not aShow then
  begin
    Result := Beside(aRun, aSheet, found, totals.Top, totals.Top);
    if Result <> '' then
      Result := Format('beside its totals row is %s: what is under the table moves up with the whole sheet row, Calcite does ' +
        'not move the table''s columns alone yet', [Result]);
  end;
  if Result <> '' then
    Exit;
  if under <> '' then
    aBeside := Beside(aRun, aSheet, found, found.Area.Bottom + 1);
  var change: TSheetChange := TSheetChange.Delete(True, totals.Top, Ord(under <> ''));
  if aShow then
    change := TSheetChange.Insert(True, totals.Top + 1, Ord(under <> ''));
  Result := aRun.Run(aSheet, OfTable(found, TTablePart.tpTotals, change));
  if Result <> '' then
    aBeside := ''
  else if aShow then
    WriteTotals(aRun.Book, store, aId)
  else if under = '' then
    ClearCells(store, totals);
end;

class function TXlsxTables.InsertRows(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId, aIndex, aCount: integer;
  out aBeside: string): string;
begin
  Result := '';
  aBeside := '';
  var store: TXlsxSheet := aSheet.Store;
  var found: TXlsxTable;
  if not store.FindTable(aId, False, found) then
    Exit(cGone);
  var count: integer := aCount;
  var at: integer := found.DataTop + aIndex - 1;
  var input: TTableInput := Default(TTableInput);
  input.TakesInsertRow := (found.DataTop <= found.DataBottom) and (store.TableRows(found) = 0);
  if input.TakesInsertRow then
  begin
    Dec(count);
    Inc(at);
  end;
  if found.Area.Bottom + count > TUtility.cMaxRow then
    Exit('the table would pass the sheet''s last row');
  if (at = found.Area.Top) and (at <= found.Area.Bottom) then
    Exit('the table shows no header row: Calcite does not insert rows above its first row yet');
  if count > 0 then
    aBeside := Beside(aRun, aSheet, found, at);
  Result := aRun.Run(aSheet, OfTable(found, TTablePart.tpBody, TSheetChange.Insert(True, at, count)), input);
  if Result <> '' then
    aBeside := '';
end;

class function TXlsxTables.DeleteRows(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId, aIndex, aCount: integer;
  out aBeside: string): string;
begin
  aBeside := '';
  var store: TXlsxSheet := aSheet.Store;
  var found: TXlsxTable;
  if not store.FindTable(aId, False, found) then
    Exit(cGone);
  var first: integer := found.DataTop + aIndex - 1;
  var last: integer := first + aCount - 1;
  var gone: integer := first;
  if (first = found.DataTop) and (last = found.DataBottom) then
  begin // the run keeps the first of them, emptied
    if found.DataTop = found.Area.Top then
      Exit('the table shows no header row: with every row deleted nothing of it is left - delete the table');
    Inc(gone);
    for var other: TXlsxTable in store.Tables do // the run would empty its row as it does this table's
      if other.Reads and (other.Id <> aId) and (other.DataTop = first) and (other.DataBottom <= last) and
        (other.DataTop > other.Area.Top) then
        Exit(Format('beside the rows is the table %s, whose rows would go with the whole sheet rows', [other.Name]));
  end;
  var change: TSheetChange := OfTable(found, TTablePart.tpNone, TSheetChange.Delete(True, first, aCount));
  if gone > last then
    Exit(aRun.Run(aSheet, change));
  Result := Beside(aRun, aSheet, found, gone, last);
  if Result <> '' then
    Exit(Format('beside the rows is %s: it would go with the whole sheet rows, Calcite does not delete the table''s ' +
      'columns alone yet', [Result]));
  if last < TUtility.cMaxRow then
    aBeside := Beside(aRun, aSheet, found, last + 1);
  Result := aRun.Run(aSheet, change);
  if Result <> '' then
    aBeside := '';
end;

procedure StyleCells(aStore: TXlsxSheet; const aArea: TArea; aStyle: cardinal);
begin
  aStore.SetStyles(aArea,
    function(aOld: cardinal): cardinal
    begin
      Result := aStyle;
    end, False);
end;

class function TXlsxTables.InsertColumn(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId, aIndex: integer; const aName: string;
  out aBeside: string; out aTaken: boolean): string;
begin
  aBeside := '';
  aTaken := False;
  var store: TXlsxSheet := aSheet.Store;
  var found: TXlsxTable;
  if not store.FindTable(aId, False, found) then
    Exit(cGone);
  if found.Table.TableType = stttQueryTable then
    Exit('the table comes from a query: Calcite does not add columns to one yet');
  if found.Area.Right = TUtility.cMaxColumn then
    Exit('the table would pass the sheet''s last column');
  if aName.Length > 255 then
    Exit('the name is longer than 255 characters');
  for var index := 0 to found.ColumnCount - 1 do
    aTaken := aTaken or (aName <> '') and AnsiSameText(found.ColumnName(index), aName);
  var at: integer := found.Area.Left + aIndex - 1;
  aBeside := Along(aRun, aSheet, found, at);
  var input: TTableInput := Default(TTableInput);
  if not aTaken then
    input.ColumnName := aName;
  Result := aRun.Run(aSheet, OfTable(found, TTablePart.tpBody, TSheetChange.Insert(False, at, 1)), input);
  if Result <> '' then
    aBeside := '';
  if (Result <> '') or (at > found.Area.Left) then
    Exit;
  // Excel: the table's new first column is as its old first one, not as the column left of the table
  for var row := found.Area.Top to found.Area.Bottom do
    StyleCells(store, TArea.Make(row, at, row, at), store.EffectiveStyle(row, at + 1));
end;

class function TXlsxTables.DeleteColumn(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId, aIndex: integer; out aBeside: string): string;
begin
  aBeside := '';
  var store: TXlsxSheet := aSheet.Store;
  var found: TXlsxTable;
  if not store.FindTable(aId, False, found) then
    Exit(cGone);
  if found.Table.TableType = stttQueryTable then
    Exit('the table comes from a query: Calcite does not delete columns of one yet');
  if found.ColumnCount = 1 then
    Exit('it is the table''s only column - delete the table');
  var at: integer := found.Area.Left + aIndex - 1;
  Result := Along(aRun, aSheet, found, at, at);
  if Result <> '' then
    Exit(Format('above or under the column is %s: it would go with the whole sheet column, Calcite does not delete the table''s ' +
      'rows alone yet', [Result]));
  if at < TUtility.cMaxColumn then
    aBeside := Along(aRun, aSheet, found, at + 1);
  Result := aRun.Run(aSheet, OfTable(found, TTablePart.tpNone, TSheetChange.Delete(False, at, 1)));
  if Result <> '' then
    aBeside := '';
end;

class function TXlsxTables.StyleOf(const aTable: TXlsxTable): string;
begin
  Result := '';
  if aTable.Table.IsPresent('TableStyleInfo') then
    Result := DecodeText(string(aTable.Table.TableStyleInfo.Name));
end;

class function TXlsxTables.SetStyle(aBook: TXlsxBook; aStore: TXlsxSheet; aId: integer; const aName: string): string;
begin
  var name: string := '';
  if aName <> '' then
  begin
    name := aBook.TableStyle(aName);
    if name = '' then
      Exit(Format('neither Excel nor the workbook has a table style "%s"', [aName]));
  end;
  var found: TXlsxTable;
  if not aStore.FindTable(aId, True, found) then
    Exit(cGone);
  WriteStyle(found.Table, name);
  Result := '';
end;

class function TXlsxTables.SetTotal(aBook: TXlsxBook; aStore: TXlsxSheet; aId, aColumn: integer; aTotal: TTableTotal;
  const aText: string): string;
begin
  var found: TXlsxTable;
  if not aStore.FindTable(aId, True, found) then
    Exit(cGone);
  Result := cColumnGone;
  for var index := 0 to found.ColumnCount - 1 do
    if found.ColumnId(index) = aColumn then
    begin
      var column: TTableColumnCT := found.Table.TableColumns.TableColumn[index];
      column.Clear('TotalsRowFormula');
      column.Clear(@column.TotalsRowLabel);
      column.TotalsRowFunction := cTotalKinds[aTotal];
      if aTotal = ttNone then
      begin
        column.Clear(@column.TotalsRowFunction);
        if aText <> '' then
          column.TotalsRowLabel := EncodeText(aText);
      end
      else
        column.SetPresent(@column.TotalsRowFunction);
      if found.DataBottom < found.Area.Bottom then
      begin
        WriteTotal(aBook, aStore, found, index);
        aBook.ValueChanged;
        aBook.FormulaChanged;
      end;
      Exit('');
    end;
end;

class function TXlsxTables.TotalOf(const aTable: TXlsxTable; aIndex: integer; out aText: string): TTableTotal;
begin
  var column: TTableColumnCT := aTable.Table.TableColumns.TableColumn[aIndex];
  aText := DecodeText(string(column.TotalsRowLabel));
  Result := ttNone;
  for var total: TTableTotal := Low(TTableTotal) to High(TTableTotal) do
    if cTotalKinds[total] = column.TotalsRowFunction then
      Result := total;
end;

class function TXlsxTables.FormulaOf(const aTable: TXlsxTable; aIndex: integer): string;
begin
  var column: TTableColumnCT := aTable.Table.TableColumns.TableColumn[aIndex];
  if column.IsPresent('CalculatedColumnFormula') then
    Result := DecodeText(column.CalculatedColumnFormula.XmlValue)
  else
    Result := '';
end;

class function TXlsxTables.SetFormula(aStore: TXlsxSheet; aId, aColumn: integer; const aText: string): string;
begin
  var found: TXlsxTable;
  if not aStore.FindTable(aId, True, found) then
    Exit(cGone);
  for var index := 0 to found.ColumnCount - 1 do
    if found.ColumnId(index) = aColumn then
    begin
      var column: TTableColumnCT := found.Table.TableColumns.TableColumn[index];
      column.Clear('CalculatedColumnFormula');
      if aText <> '' then
        column.CalculatedColumnFormula.XmlValue := EncodeText(aText);
      Exit('');
    end;
  Result := cColumnGone;
end;

{$REGION 'the sort'}

type
  TSortKind = (skNumber, skText, skBoolean, skError, skEmpty);

  // a cell as a sort compares it
  TSortValue = record
    Kind: TSortKind;
    Number: Double;
    Text: string;
  end;

  // a row a sort moves: where it is, its keys' cells
  TSortRow = record
    Row: integer;
    Values: TArray<TSortValue>;
  end;

// what stands in the way of sorting the rows of aBody, '' when nothing does
function SortBlocker(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; const aBody: TArea): string;
begin
  Result := '';
  for var merged: TArea in aSheet.Store.AreasOver(akMerge, aBody) do
    Exit(Format('the rows hold a merged area (%s)', [merged.CellsAddress]));
  for var kind: TAreaKind in [akArray, akSpill, akDataTable] do
    for var formula: TArea in aSheet.Store.AreasOver(kind, aBody) do
      Exit(Format('the rows hold an array formula (%s): Calcite does not move one yet', [formula.CellsAddress]));
  Result := aRun.Standing(aSheet, aBody, TCellsAct.caSort);
  if Result <> '' then
    Result := Format('the rows hold %s: Excel moves it with its row, Calcite does not yet', [Result]);
end;

// False: a formula with no result in the file
function SortValue(aStore: TXlsxSheet; aCell: TCellCT; out aValue: TSortValue): boolean;
begin
  aValue := Default(TSortValue);
  var value: Variant;
  case aStore.ValueOf(aCell, value) of
    cvEmpty:
      begin
        aValue.Kind := skEmpty;
        Exit((aCell = nil) or not aCell.IsPresent('F'));
      end;
    cvNumber, cvDate:
      TUtility.TryFloatFromText(string(aCell.V).Trim, aValue.Number);
    cvText:
      begin
        aValue.Kind := skText;
        aValue.Text := string(value);
      end;
    cvBoolean:
      begin
        aValue.Kind := skBoolean;
        aValue.Number := Ord(boolean(value));
      end;
    cvError:
      aValue.Kind := skError;
  end;
  Result := True;
end;

// Excel's order: numbers, texts (no case, the system's linguistic order), FALSE, TRUE, errors; empty cells last either way
function CompareValues(const aLeft, aRight: TSortValue; aDescending: boolean): integer;
begin
  if (aLeft.Kind = skEmpty) or (aRight.Kind = skEmpty) then
    Exit(Ord(aLeft.Kind = skEmpty) - Ord(aRight.Kind = skEmpty));
  Result := Ord(aLeft.Kind) - Ord(aRight.Kind);
  if Result = 0 then
    case aLeft.Kind of
      skNumber, skBoolean:
        Result := CompareValue(aLeft.Number, aRight.Number);
      skText:
        Result := AnsiCompareText(aLeft.Text, aRight.Text);
    end;
  if aDescending then
    Result := -Result;
end;

// the rows a sort moves with their keys' cells: all under a filter (Excel applies it again), else the ones not hidden
function SortRows(aStore: TXlsxSheet; const aTable: TXlsxTable; const aKeys: TArray<TSortKey>; aFiltered: boolean;
  out aRows: TArray<TSortRow>; out aFormulas: boolean): string;
begin
  Result := '';
  aFormulas := False;
  var count: integer := 0;
  SetLength(aRows, aTable.DataBottom - aTable.DataTop + 1);
  for var row := aTable.DataTop to aTable.DataBottom do
  begin
    if not aFiltered and aStore.AxisOf(True, row).Hidden then
      Continue;
    aRows[count].Row := row;
    SetLength(aRows[count].Values, Length(aKeys));
    for var index := 0 to High(aKeys) do
    begin
      var column: integer := aTable.Area.Left + aKeys[index].Column;
      var cell: TCellCT := aStore.FindCell(row, column);
      if not SortValue(aStore, cell, aRows[count].Values[index]) then
        Exit(Format('the key cell %s holds a formula with no result in the file: Calcite does not calculate, Excel does ' +
          'when it opens the file', [TUtility.CellName(row, column)]));
      aFormulas := aFormulas or ((cell <> nil) and cell.IsPresent('F'));
    end;
    Inc(count);
  end;
  SetLength(aRows, count);
end;

// ties keep their order, descending too
procedure SortOrder(var aRows: TArray<TSortRow>; const aKeys: TArray<TSortKey>);
begin
  var keys: TArray<TSortKey> := aKeys;
  TArray.Sort<TSortRow>(aRows, TComparer<TSortRow>.Construct(
    function(const aLeft, aRight: TSortRow): integer
    begin
      for var index := 0 to High(keys) do
      begin
        Result := CompareValues(aLeft.Values[index], aRight.Values[index], keys[index].Descending);
        if Result <> 0 then
          Exit;
      end;
      Result := aLeft.Row - aRight.Row;
    end));
end;

// the area's shared formulas as plain ones: a moved cell takes its own text along. False: one does not read
function UnshareIn(aStore: TXlsxSheet; const aArea: TArea): boolean;
begin
  var shared: TArray<cardinal> := nil;
  for var at: TGridCell in aStore.RowList(False).Cells(aArea) do
    if at.Cell.IsPresent('F') and (at.Cell.F.T = stcftShared) and
      ((shared = nil) or (shared[High(shared)] <> at.Cell.F.Si)) then
      shared := shared + [at.Cell.F.Si];
  for var index: cardinal in shared do
    if not aStore.Unshare(index) then
      Exit(False);
  Result := True;
end;

// a formula moved aRows down with its row, as Excel's sort rewrites it: a copy's, the references with a sheet's name kept
procedure MoveFormula(aCell: TCellCT; aRows: integer);
begin
  if aCell.F.T <> stcftNormal then
    Exit;
  var moved, why: string;
  if FillFormula(DecodeText(aCell.F.XmlValue), aRows, 0, moved, why, True) then
    aCell.F.XmlValue := EncodeText(moved);
end;

// row aTargets[i] takes row aRows[i]'s cells in the area's columns, aHidden: its hidden mark too. True: a formula moved
function MoveRows(aStore: TXlsxSheet; const aArea: TArea; const aRows: TArray<TSortRow>; const aTargets: TArray<integer>;
  aHidden: boolean): boolean;
begin
  Result := False;
  var rows: TXlsxRows := aStore.RowList(True);
  var styles: TArray<TArray<cardinal>>;
  var cells: TArray<TArray<TGridCell>>;
  var hidden: TArray<boolean>;
  SetLength(styles, Length(aRows));
  SetLength(cells, Length(aRows));
  SetLength(hidden, Length(aRows));
  for var index := 0 to High(aRows) do
    if aRows[index].Row <> aTargets[index] then
    begin
      var source: integer := aRows[index].Row;
      hidden[index] := aStore.AxisOf(True, source).Hidden;
      SetLength(styles[index], aArea.Right - aArea.Left + 1);
      for var column := aArea.Left to aArea.Right do
        styles[index][column - aArea.Left] := aStore.EffectiveStyle(source, column);
    end;
  for var index := 0 to High(aRows) do
    if aRows[index].Row <> aTargets[index] then
      cells[index] := rows.TakeCells(TArea.Make(aRows[index].Row, aArea.Left, aRows[index].Row, aArea.Right));
  for var index := 0 to High(aRows) do
  begin
    var target: integer := aTargets[index];
    for var at: TGridCell in cells[index] do
    begin
      if at.Cell.IsPresent('F') then
      begin
        MoveFormula(at.Cell, target - at.Row);
        Result := True;
      end;
      rows.PutCell(target, at.Column, at.Cell);
    end;
    if aRows[index].Row = target then
      Continue;
    for var column := aArea.Left to aArea.Right do
      if aStore.EffectiveStyle(target, column) <> styles[index][column - aArea.Left] then
        aStore.CellForStyle(target, column).S := styles[index][column - aArea.Left];
    if aHidden and (aStore.AxisOf(True, target).Hidden <> hidden[index]) then
    begin
      var change: TAxisChange := Default(TAxisChange);
      change.Aspects := [axHidden];
      change.Value.Hidden := hidden[index];
      aStore.ApplyAxis(True, target, target, change);
    end;
  end;
end;

// the sort as Excel records it in the table: the header's button shows it
procedure WriteSortState(const aTable: TXlsxTable; const aKeys: TArray<TSortKey>);
begin
  var table: TTableE := aTable.Table;
  table.Clear('SortState');
  table.SortState.Ref := TArea.Make(aTable.DataTop, aTable.Area.Left, aTable.DataBottom, aTable.Area.Right).CellsAddress;
  for var key: TSortKey in aKeys do
  begin
    var condition: TSortConditionCT := TSortConditionCT.Create;
    var column: integer := aTable.Area.Left + key.Column;
    condition.Ref := TArea.Make(aTable.DataTop, column, aTable.DataBottom, column).CellsAddress;
    if key.Descending then
      condition.Descending := True;
    table.SortState.SortCondition.Add(condition);
  end;
end;

class function TXlsxTables.Sort(aRun: TXlsxRun; aSheet: TXlsxNamedSheet; aId: integer; const aKeys: TArray<TSortKey>;
  out aStale: boolean): string;
begin
  aStale := False;
  var book: TXlsxBook := aRun.Book;
  var store: TXlsxSheet := aSheet.Store;
  var found: TXlsxTable;
  if not store.FindTable(aId, True, found) then
    Exit(cGone);
  var body: TArea := TArea.Make(found.DataTop, found.Area.Left, found.DataBottom, found.Area.Right);
  Result := SortBlocker(aRun, aSheet, body);
  if Result <> '' then
    Exit;
  var filtered: boolean := found.Table.IsPresent('AutoFilter') and (found.Table.AutoFilter.FilterColumn.Count > 0);
  var rows: TArray<TSortRow>;
  var formulas: boolean;
  Result := SortRows(store, found, aKeys, filtered, rows, formulas);
  if Result <> '' then
    Exit;
  if not UnshareIn(store, body) then
    Exit('a shared formula in the rows does not read');
  aStale := formulas and (book.ValuesChanged or book.FormulasWritten);
  var targets: TArray<integer>;
  SetLength(targets, Length(rows));
  for var index := 0 to High(rows) do
    targets[index] := rows[index].Row;
  SortOrder(rows, aKeys);
  if MoveRows(store, body, rows, targets, filtered) then
    book.FormulaChanged;
  book.ValueChanged;
  WriteSortState(found, aKeys);
end;

{$ENDREGION}

end.
