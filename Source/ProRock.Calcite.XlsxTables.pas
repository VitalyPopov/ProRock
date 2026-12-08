unit ProRock.Calcite.XlsxTables;

// the xlsx backend's tables made and deleted as Excel does (internal)

interface

uses ProRock.Calcite.Utility, ProRock.Calcite.XlsxWalk, ProRock.Calcite.XlsxObjects;

type
  TXlsxTables = class abstract
  public
    // Excel's ListObjects.Add over aArea of aSheet, its first row the header (one row alone takes the empty row under it);
    // aName '' - Excel's TableN. The table's id; 0 with aWhy when refused, nothing changed then
    class function Add(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; const aArea: TArea; const aName: string;
      out aWhy: string): integer; static;
    // Excel's ListObject.Delete: the table gone, its cells cleared with their formats, what names it #REF!. Why when
    // refused, nothing changed then
    class function Delete(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId: integer): string; static;
  end;

implementation

uses System.SysUtils, System.Character, ProRock.Xmlite, ProRock.Office.Ooxml, ProRock.Xmlite.Schema.Ooxml.Sml,
  ProRock.Calcite.Aspects, ProRock.Calcite.Formats, ProRock.Calcite.Xlsx, ProRock.Calcite.XlsxSheet;

const
  cTableType = 'application/vnd.openxmlformats-officedocument.spreadsheetml.table+xml';
  cDefaultStyle = 'TableStyleMedium2';

function IsTaken(const aNames: TArray<string>; const aName: string): boolean;
begin
  for var taken: string in aNames do
    if AnsiSameText(taken, aName) then
      Exit(True);
  Result := False;
end;

// the workbook's tables' names and its defined names: a table's name is none of them
function TakenNames(aRun: TXlsxRun): TArray<string>;
begin
  Result := nil;
  for var sheet: TXlsxWalkSheet in aRun.Sheets do
    for var table: TXlsxTable in sheet.Store.Tables do
      if table.Table <> nil then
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

// the columns' names from the header row, as Excel makes them: an empty cell is Column and a counter, a text met before
// (case ignored) gets the same counter after it; the counter skips what would repeat a header. Why, or ''
function HeaderNames(aBook: TXlsxBook; aStore: TXlsxSheet; const aArea: TArea; out aNames: TArray<string>): string;
begin
  SetLength(aNames, aArea.Right - aArea.Left + 1);
  for var index := 0 to High(aNames) do
    if not HeaderText(aBook, aStore, aArea.Top, aArea.Left + index, aNames[index], Result) then
      Exit;
  Result := '';
  var taken: TArray<string> := Copy(aNames);
  var counter: integer := 0;
  for var index := 0 to High(aNames) do
  begin
    var stem: string := aNames[index];
    if stem = '' then
      stem := 'Column'
    else
    begin
      var met: boolean := False;
      for var before := 0 to index - 1 do
        met := met or AnsiSameText(aNames[before], stem);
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

// what stands in the way of a table over aArea, '' when nothing does; one row alone: aArea with the row under it
function AddBlocker(aStore: TXlsxSheet; var aArea: TArea): string;
begin
  Result := '';
  for var table: TXlsxTable in aStore.Tables do
    if not table.Reads then
      Exit(Format('a table of the sheet does not read (%s)', [table.Part]));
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
  for var other: TArea in aStore.Areas(akTable) do
    if other.Overlaps(aArea) then
      Exit('A table can''t overlap another table.');
  for var pivot: TArea in aStore.Areas(akPivot) do
    if pivot.Overlaps(aArea) then
      Exit('A table cannot overlap a range that contains a PivotTable report, query results, protected cells or another ' +
        'table.');
  for var kind: TAreaKind in [akArray, akSpill, akDataTable] do
    for var formula: TArea in aStore.Areas(kind) do
      if formula.Overlaps(aArea) and ((kind = akDataTable) or (formula.Bottom > formula.Top) or (formula.Right > formula.Left)) then
        Exit('Multi-cell array formulas aren''t allowed in tables.');
  for var merged: TArea in aStore.Areas(akMerge) do
    if merged.Overlaps(aArea) and not aArea.Contains(merged) then
      Exit(Format('the merged area %s crosses the table''s edge: Excel grows the table over it, Calcite does not',
        [merged.CellsAddress]));
  var sheet: TWorksheetE := aStore.Objects(False);
  var filter: TArea;
  if sheet.IsPresent('AutoFilter') and TArea.TryParse(sheet.AutoFilter.Ref, filter) and filter.Overlaps(aArea) then
    Result := Format('the sheet''s own filter (%s) is under the table: Excel removes it, Calcite does not yet',
      [filter.CellsAddress]);
end;

// a table as Excel makes one: the header row, no totals row, a filter over all of it, Excel's default style
function NewTable(aId: cardinal; const aName: string; const aArea: TArea; const aColumns: TArray<string>): TTableE;
begin
  Result := TTableE.Create;
  Result.Id := aId;
  Result.Name := EncodeText(aName);
  Result.DisplayName := EncodeText(aName);
  Result.Ref := aArea.CellsAddress;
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
  var style: TTableStyleInfoCT := Result.TableStyleInfo;
  style.Name := cDefaultStyle;
  style.ShowFirstColumn := False;
  style.SetPresent(@style.ShowFirstColumn);
  style.ShowLastColumn := False;
  style.SetPresent(@style.ShowLastColumn);
  style.ShowRowStripes := True;
  style.SetPresent(@style.ShowRowStripes);
  style.ShowColumnStripes := False;
  style.SetPresent(@style.ShowColumnStripes);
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
  Result := NameError(aName);
  if (Result = '') and IsTaken(taken, aName) then
    Result := 'a table or a defined name of the workbook has it';
  if Result <> '' then
    Result := Format('the name "%s" is not one Excel takes: %s', [aName, Result]);
end;

// a free part beside the sheets' folder, as Excel places them (xl/tables/table1.xml from xl/worksheets/sheet1.xml): its
// target from the sheet's part
function NewTarget(aPackage: TPackageOoxml; const aSheetPart: string): string;
begin
  var levels: TArray<string> := aSheetPart.Split(['/']);
  var folder: string := '';
  for var index := 0 to Length(levels) - 3 do
    folder := folder + levels[index] + '/';
  var number: integer := 0;
  repeat
    Inc(number);
    Result := Format('tables/table%d.xml', [number]);
  until not aPackage.HasPart(folder + Result);
  if Length(levels) >= 2 then
    Result := '../' + Result;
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

class function TXlsxTables.Add(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; const aArea: TArea; const aName: string;
  out aWhy: string): integer;
begin
  Result := 0;
  var store: TXlsxSheet := aSheet.Store;
  var package: TPackageOoxml := aRun.Book.Package;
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
  for var sheet: TXlsxWalkSheet in aRun.Sheets do
    for var table: TXlsxTable in sheet.Store.Tables do
      if (table.Table <> nil) and (table.Table.Id > id) then
        id := table.Table.Id;
  Inc(id);
  var relationship: string;
  if package.AddPart(store.Part, cTable, NewTarget(package, store.Part), cTableType, NewTable(id, tableName, area, columns),
    relationship) = '' then
  begin
    aWhy := 'the package does not take the table''s part';
    Exit;
  end;
  store.RemoveMerges(area);
  WriteHeaders(store, area, columns);
  var sheet: TWorksheetE := store.Objects(True);
  var listed: TTablePartCT := TTablePartCT.Create;
  listed.Id := relationship;
  sheet.TableParts.TablePart.Add(listed);
  sheet.TableParts.Count := sheet.TableParts.TablePart.Count;
  sheet.TableParts.SetPresent(@sheet.TableParts.Count);
  store.Forget;
  Result := integer(id);
end;

// what Excel clears with the table's cells and Calcite cannot clear yet, '' when there is none
function ClearBlocker(aBook: TXlsxBook; aStore: TXlsxSheet; const aArea: TArea): string;
const
  cNotYet = 'the table''s cells hold %s (%s): Excel clears it with them, Calcite does not yet';
begin
  Result := '';
  var sheet: TWorksheetE := aStore.Objects(False);
  var area: TArea;
  if sheet.IsPresent('Hyperlinks') then
    for var link: THyperlinkCT in sheet.Hyperlinks.Hyperlink do
      if TArea.TryParse(link.Ref, area) and area.Overlaps(aArea) then
        Exit(Format(cNotYet, ['a hyperlink', string(link.Ref)]));
  for var formatting: TConditionalFormattingCT in sheet.ConditionalFormatting do
    for var address: string in string(formatting.Sqref).Split([' ']) do
      if TArea.TryParse(address, area) and area.Overlaps(aArea) then
        Exit(Format(cNotYet, ['a conditional format', address]));
  for var relationship: TRelationshipOoxml in aBook.Package.Relationships(aStore.Part, cComments) do
  begin
    var comments: TCommentsE := aBook.Package.Part<TCommentsE>(relationship.Part);
    if comments <> nil then
      for var comment: TCommentCT in comments.CommentList.Comment do
        if TArea.TryParse(comment.Ref, area) and area.Overlaps(aArea) then
          Exit(Format(cNotYet, ['a note', string(comment.Ref)]));
  end;
end;

// the area's cells as Excel's Clear leaves them: no value, the default format - under a formatted row or column an empty
// cell of its own says so
procedure ClearCells(aStore: TXlsxSheet; const aArea: TArea);
begin
  aStore.Objects(True);
  for var row: TRowCT in aStore.RowEntries(aArea.Top, aArea.Bottom) do
    for var cell: TCellCT in row.C do
      if aArea.Holds(row.R, TUtility.ColumnOf(cell.R)) then
        cell.Clear(@cell.S);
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

class function TXlsxTables.Delete(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId: integer): string;
begin
  var store: TXlsxSheet := aSheet.Store;
  var found: TXlsxTable := Default(TXlsxTable);
  for var table: TXlsxTable in store.Tables do
    if table.Reads and (table.Id = aId) then
      found := table;
  if found.Table = nil then
    Exit('the table is no longer on the sheet');
  Result := ClearBlocker(aRun.Book, store, found.Area);
  if Result <> '' then
    Exit;
  var gone: TArray<string> := [found.Name];
  var stored: string := DecodeText(string(found.Table.Name));
  if not AnsiSameText(stored, found.Name) then
    gone := gone + [stored];
  Result := aRun.DropTables(aSheet, TReferenceMap.TablesDeleted(aSheet.Name, gone));
  if Result <> '' then
    Exit;
  store.RemoveTable(found);
  ClearCells(store, found.Area);
  store.Forget;
end;

end.
