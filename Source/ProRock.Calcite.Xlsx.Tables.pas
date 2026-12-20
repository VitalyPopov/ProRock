unit ProRock.Calcite.Xlsx.Tables;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses ProRock.Calcite.Utility, ProRock.Calcite.Aspects, ProRock.Calcite.Xlsx, ProRock.Calcite.Xlsx.Sheet, ProRock.Calcite.Xlsx.Walk,
  ProRock.Calcite.Xlsx.Objects;

type
  // a sort's key: the table's column from 0
  TSortKey = record
    Column: integer;
    Descending: boolean;
  end;

  TXlsxTables = class abstract
  public
    // a table over aArea of aSheet; aName '' - Excel's TableN. The table's id; 0 with aWhy when refused, nothing changed then
    class function Add(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; const aArea: TArea; const aName: string;
      out aWhy: string): integer; static;
    // the table gone, its cells cleared with their formats, what names it #REF!. Why when refused, nothing changed then
    class function Delete(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId: integer): string; static;
    // Excel's ListObject.Resize: aArea the header and data rows, the totals row where it is now not counted. Why when refused
    class function Resize(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId: integer; const aArea: TArea): string; static;
    // the totals row shown or hidden; aBeside the first thing beside the table moved too ('' none). Why when refused, nothing changed then
    class function ShowTotals(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId: integer; aShow: boolean;
      out aBeside: string): string; static;
    // aCount rows before data row aIndex (one past the last: under it); an empty table's first is its insert row; aBeside as ShowTotals'
    class function InsertRows(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId, aIndex, aCount: integer;
      out aBeside: string): string; static;
    // aCount data rows from aIndex deleted, whole sheet rows; all of them: the first stays, emptied, the table's insert row
    class function DeleteRows(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId, aIndex, aCount: integer;
      out aBeside: string): string; static;
    // a column before column aIndex (from 1; one past the last: right of it), a whole sheet column; aName '' or aTaken: Excel's ColumnN
    class function InsertColumn(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId, aIndex: integer; const aName: string;
      out aBeside: string; out aTaken: boolean): string; static;
    // column aIndex deleted with its whole sheet column; aBeside: what stood above or under the table right of it
    class function DeleteColumn(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId, aIndex: integer; out aBeside: string): string; static;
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
    class function Sort(aBook: TXlsxBook; aStore: TXlsxSheet; aId: integer; const aKeys: TArray<TSortKey>;
      out aStale: boolean): string; static;
  end;

implementation

uses System.SysUtils, System.Character, System.Math, System.Generics.Collections, System.Generics.Defaults, ProRock.Xmlite,
  ProRock.Office.Ooxml, ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Calcite.Formats, ProRock.Calcite.Formulas, ProRock.Calcite.Xlsx.Rows;

const
  cTableType = 'application/vnd.openxmlformats-officedocument.spreadsheetml.table+xml';
  cDefaultStyle = 'TableStyleMedium2';
  cGone = 'the table is no longer on the sheet';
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

// what stands in the way of a table over aArea, or ''; aOwn: its id, 0 - a new one, which takes merged areas inside apart
function AreaBlocker(aStore: TXlsxSheet; const aArea: TArea; aOwn: integer; aMerged: boolean): string;
begin
  Result := '';
  for var table: TXlsxTable in aStore.Tables do
    if not table.Reads then
      Exit(Format('a table of the sheet does not read (%s)', [table.Part]))
    else if (table.Id <> aOwn) and table.Area.Overlaps(aArea) then
      Exit('A table can''t overlap another table.');
  if aStore.AreasOver(akPivot, aArea) <> nil then
    Exit('A table cannot overlap a range that contains a PivotTable report, query results, protected cells or another table.');
  for var kind: TAreaKind in [akArray, akSpill, akDataTable] do
    for var formula: TArea in aStore.AreasOver(kind, aArea) do
      if (kind = akDataTable) or (formula.Bottom > formula.Top) or (formula.Right > formula.Left) then
        Exit('Multi-cell array formulas aren''t allowed in tables.');
  for var merged: TArea in aStore.AreasOver(akMerge, aArea) do
    if aMerged then
      Exit(Format('Cannot complete operation: A table cannot overlap with a PivotTable report, query results, a table, ' +
        'merged cells, or an XML mapping. (the merged area %s)', [merged.CellsAddress]))
    else if not aArea.Contains(merged) then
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
  Result := AreaBlocker(aStore, aArea, 0, False);
end;

// a table as Excel makes one: the header row, no totals row, a filter over all of it, Excel's default style; aEmpty: no rows yet
function NewTable(aId: cardinal; const aName: string; const aArea: TArea; const aColumns: TArray<string>; aEmpty: boolean): TTableE;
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

// a free part beside the sheets' folder: its target from the sheet's part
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
  if package.AddPart(store.Part, cTable, NewTarget(package, store.Part), cTableType, NewTable(id, tableName, area, columns,
    aArea.Top = aArea.Bottom), relationship) = '' then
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
  store.ForgetTables;
  store.Forget;
  Result := integer(id);
end;

// a hyperlink, a note or (aFormats) a conditional format in aArea: what it is and where; False when there is none
function Attached(aBook: TXlsxBook; aStore: TXlsxSheet; const aArea: TArea; aFormats: boolean; out aWhat, aWhere: string): boolean;

  function Found(const aKind, aAddress: string): boolean;
  begin
    var area: TArea;
    Result := TArea.TryParse(aAddress, area) and area.Overlaps(aArea);
    if Result then
    begin
      aWhat := aKind;
      aWhere := aAddress;
    end;
  end;

begin
  var sheet: TWorksheetE := aStore.Objects(False);
  if sheet.IsPresent('Hyperlinks') then
    for var link: THyperlinkCT in sheet.Hyperlinks.Hyperlink do
      if Found('a hyperlink', link.Ref) then
        Exit(True);
  if aFormats then
    for var formatting: TConditionalFormattingCT in sheet.ConditionalFormatting do
      for var address: string in string(formatting.Sqref).Split([' ']) do
        if Found('a conditional format', address) then
          Exit(True);
  for var relationship: TRelationshipOoxml in aBook.Package.Relationships(aStore.Part, cComments) do
  begin
    var comments: TCommentsE := aBook.Package.Part<TCommentsE>(relationship.Part);
    if comments <> nil then
      for var comment: TCommentCT in comments.CommentList.Comment do
        if Found('a note', comment.Ref) then
          Exit(True);
  end;
  Result := False;
end;

// what Excel clears with the table's cells and Calcite cannot clear yet, '' when there is none
function ClearBlocker(aBook: TXlsxBook; aStore: TXlsxSheet; const aArea: TArea): string;
begin
  var what, where: string;
  if Attached(aBook, aStore, aArea, True, what, where) then
    Result := Format('the table''s cells hold %s (%s): Excel clears it with them, Calcite does not yet', [what, where])
  else
    Result := '';
end;

// the area's cells as Excel's Clear leaves them: no value, the default format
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
  var found: TXlsxTable;
  if not store.FindTable(aId, False, found) then
    Exit(cGone);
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

// the first thing in aStrip a moved row would carry: what and where; aOwn: the table's own area not counted
function ThingIn(aBook: TXlsxBook; aStore: TXlsxSheet; const aStrip: TArea; aOwn: boolean; out aWhat, aWhere: string): boolean;
const
  cKinds: array[TAreaKind] of string = ('an array formula', 'an array formula', 'a data table', 'a table', '', 'a pivot table',
    'a merged area');
begin
  Result := True;
  var row, column: integer;
  if aStore.FirstValue(aStrip, row, column) <> nil then
  begin
    aWhat := 'a cell';
    aWhere := TUtility.CellName(row, column);
    Exit;
  end;
  for var kind: TAreaKind := Low(TAreaKind) to High(TAreaKind) do
    if (cKinds[kind] <> '') and not (aOwn and (kind = akTable)) then
      for var area: TArea in aStore.AreasOver(kind, aStrip) do
      begin
        aWhat := cKinds[kind];
        aWhere := area.CellsAddress;
        Exit;
      end;
  if Attached(aBook, aStore, aStrip, True, aWhat, aWhere) then
    Exit;
  var sheet: TWorksheetE := aStore.Objects(False);
  var valid: TArea;
  if sheet.IsPresent('DataValidations') then
    for var validation: TDataValidationCT in sheet.DataValidations.DataValidation do
      for var address: string in string(validation.Sqref).Split([' ']) do
        if TArea.TryParse(address, valid) and valid.Overlaps(aStrip) then
        begin
          aWhat := 'a validation';
          aWhere := address;
          Exit;
        end;
  Result := False;
end;

// the first thing in aStrip a totals row would move, told by aNotYet (what, where), or ''; aOwn: the table's own rows
function StripBlocker(aBook: TXlsxBook; aStore: TXlsxSheet; const aStrip: TArea; const aNotYet: string; aOwn: boolean): string;
begin
  var what, where: string;
  if ThingIn(aBook, aStore, aStrip, aOwn, what, where) then
    Result := Format(aNotYet, [what, where])
  else
    Result := '';
end;

// the first thing left or right of the table from aRow down, as 'a cell (E17)'; '' when nothing
function Beside(aBook: TXlsxBook; aStore: TXlsxSheet; const aTable: TXlsxTable; aRow: integer;
  aBottom: integer = TUtility.cMaxRow): string;
begin
  var what, where: string;
  if (aTable.Area.Left > 1) and ThingIn(aBook, aStore, TArea.Make(aRow, 1, aBottom, aTable.Area.Left - 1), False, what, where) or
    (aTable.Area.Right < TUtility.cMaxColumn) and ThingIn(aBook, aStore, TArea.Make(aRow, aTable.Area.Right + 1, aBottom,
    TUtility.cMaxColumn), False, what, where) then
    Result := Format('%s (%s)', [what, where])
  else
    Result := '';
end;

// the first thing above or under the table from aColumn on, as Beside tells it
function Along(aBook: TXlsxBook; aStore: TXlsxSheet; const aTable: TXlsxTable; aColumn: integer;
  aRight: integer = TUtility.cMaxColumn): string;
begin
  var what, where: string;
  if (aTable.Area.Top > 1) and ThingIn(aBook, aStore, TArea.Make(1, aColumn, aTable.Area.Top - 1, aRight), False, what,
    where) or (aTable.Area.Bottom < TUtility.cMaxRow) and ThingIn(aBook, aStore, TArea.Make(aTable.Area.Bottom + 1, aColumn,
    TUtility.cMaxRow, aRight), False, what, where) then
    Result := Format('%s (%s)', [what, where])
  else
    Result := '';
end;

// a column's name inside a structured reference's brackets, as the file holds it
function Bracketed(const aName: string): string;
begin
  Result := '';
  for var c: char in aName do
    if CharInSet(c, ['[', ']', '#', '''']) then
      Result := Result + '''' + c
    else
      Result := Result + c;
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
  aStore.PutFormula(row, at, Format('SUBTOTAL(%d,%s[%s])', [cSubtotals[kind], aTable.Name, Bracketed(aTable.ColumnName(aIndex))]));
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
  format: TCellFormat;
  sides: TCellSides;
  aspects: TAspects;
begin
  var table: TTableE := aTable.Table;
  var column: TTableColumnCT := table.TableColumns.TableColumn[aIndex];
  format := Default(TCellFormat);
  sides := [];
  aspects := [];
  if table.Present[@table.TotalsRowDxfId] then
    aBook.DxfOver(table.TotalsRowDxfId, format, sides, aspects);
  if column.Present[@column.TotalsRowDxfId] then
    aBook.DxfOver(column.TotalsRowDxfId, format, sides, aspects);
  if aspects = [] then
    Exit;
  aStore.SetStyles(TArea.Make(aTable.Area.Bottom, aTable.Area.Left + aIndex, aTable.Area.Bottom, aTable.Area.Left + aIndex),
    function(aStyle: cardinal): cardinal
    begin
      Result := aStyle;
      var changed: integer := aBook.ChangedStyle(aStyle, aspects, sides, format);
      if changed >= 0 then
        Result := cardinal(changed);
    end, False);
end;

// the sheet row inserted under aTable for its totals row, or its totals row deleted
function TotalsMap(const aSheet: string; const aTable: TXlsxTable; aShow: boolean): TReferenceMap;
begin
  if aShow then
    Result := TReferenceMap.Inserted(aSheet, True, aTable.Area.Bottom + 1, 1)
  else
    Result := TReferenceMap.Deleted(aSheet, True, aTable.Area.Bottom, 1);
  Result.Totals := aTable.Part;
  Result.TotalsLeft := aTable.Area.Left;
  Result.TotalsRight := aTable.Area.Right;
end;

class function TXlsxTables.ShowTotals(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId: integer; aShow: boolean;
  out aBeside: string): string;
begin
  aBeside := '';
  var book: TXlsxBook := aRun.Book;
  var store: TXlsxSheet := aSheet.Store;
  var found: TXlsxTable;
  if not store.FindTable(aId, False, found) then
    Exit(cGone);
  if (found.DataBottom < found.Area.Bottom) = aShow then
    Exit('');
  if aShow and (found.Area.Bottom >= TUtility.cMaxRow) then
    Exit('the table reaches the sheet''s last row');
  var totals: TArea := TArea.Make(found.Area.Bottom, found.Area.Left, found.Area.Bottom, found.Area.Right);
  var what, where: string;
  var moves: boolean := (found.Area.Bottom < TUtility.cMaxRow) and ThingIn(book, store, TArea.Make(found.Area.Bottom + 1,
    found.Area.Left, TUtility.cMaxRow, found.Area.Right), False, what, where);
  if moves then
  begin // Excel moves what is under the table in its columns; Calcite the whole sheet rows
    if not aShow then
    begin
      Result := Beside(book, store, found, totals.Top, totals.Top);
      if Result <> '' then
        Exit(Format('beside its totals row is %s: what is under the table moves up with the whole sheet row, Calcite does ' +
          'not move the table''s columns alone yet', [Result]));
    end;
    aBeside := Beside(book, store, found, found.Area.Bottom + 1);
    Result := aRun.Run(aSheet, TotalsMap(aSheet.Name, found, aShow));
    if Result <> '' then
    begin
      aBeside := '';
      Exit;
    end;
    if not aShow then
      Exit;
    store.FindTable(aId, True, found);
  end
  else
  begin
    if not aShow then
    begin
      Result := ClearBlocker(book, store, totals);
      if Result <> '' then
        Exit;
    end;
    store.FindTable(aId, True, found);
    var table: TTableE := found.Table;
    if aShow then
    begin
      Inc(found.Area.Bottom);
      table.TotalsRowCount := 1;
      table.SetPresent(@table.TotalsRowCount);
    end
    else
    begin
      ClearCells(store, totals);
      Dec(found.Area.Bottom);
      table.Clear(@table.TotalsRowCount);
    end;
    table.Clear(@table.TotalsRowShown);
    table.Ref := found.Area.CellsAddress;
    store.Forget;
  end;
  if aShow then
  begin
    store.FindTable(aId, True, found);
    for var index := 0 to found.ColumnCount - 1 do
    begin
      WriteTotal(book, store, found, index);
      TotalLook(book, store, found, index);
    end;
    store.Forget;
  end;
  book.ValueChanged;
  book.FormulaChanged;
end;

// the calculated columns' formulas into data row aRow, as the run fills the rows it inserts
procedure FillRow(aStore: TXlsxSheet; const aTable: TXlsxTable; aRow: integer);
begin
  for var index := 0 to aTable.ColumnCount - 1 do
  begin
    var column: TTableColumnCT := aTable.Table.TableColumns.TableColumn[index];
    var filled, why: string;
    if column.IsPresent('CalculatedColumnFormula') and not column.CalculatedColumnFormula.&Array and
      ShiftFormula(DecodeText(column.CalculatedColumnFormula.XmlValue), TReferenceMap.Fill(aRow - aTable.DataTop, 0), filled, why) then
      aStore.PutFormula(aRow, aTable.Area.Left + index, filled);
  end;
end;

class function TXlsxTables.InsertRows(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId, aIndex, aCount: integer;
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
  var taken: boolean := (found.DataTop <= found.DataBottom) and (store.TableRows(found) = 0); // the insert row is the first
  if taken then
  begin
    Dec(count);
    Inc(at);
  end;
  if count > 0 then
  begin
    if found.Area.Bottom + count > TUtility.cMaxRow then
      Exit('the table would pass the sheet''s last row');
    var map: TReferenceMap := TReferenceMap.Inserted(aSheet.Name, True, at, count);
    if (at > found.DataBottom) and (found.DataBottom = found.Area.Bottom) then
      map.Grown := found.Part
    else if at = found.DataTop then
    begin
      if found.DataTop = found.Area.Top then
        Exit('the table shows no header row: Calcite does not insert rows above its first row yet');
      map.LikeBelow := True;
    end;
    var moved: string := Beside(aRun.Book, store, found, at);
    Result := aRun.Run(aSheet, map);
    if Result <> '' then
      Exit;
    aBeside := moved;
  end;
  if not taken then
    Exit;
  store.FindTable(aId, True, found);
  found.Table.Clear(@found.Table.InsertRow);
  FillRow(store, found, found.DataTop);
  store.Forget;
  aRun.Book.ValueChanged;
  aRun.Book.FormulaChanged;
end;

class function TXlsxTables.DeleteRows(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId, aIndex, aCount: integer;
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
  if gone > last then
    Exit(aRun.Run(aSheet, TReferenceMap.Deleted(aSheet.Name, True, first, aCount)));
  Result := Beside(aRun.Book, store, found, gone, last);
  if Result <> '' then
    Exit(Format('beside the rows is %s: it would go with the whole sheet rows, Calcite does not delete the table''s ' +
      'columns alone yet', [Result]));
  if last < TUtility.cMaxRow then
    aBeside := Beside(aRun.Book, store, found, last + 1);
  Result := aRun.Run(aSheet, TReferenceMap.Deleted(aSheet.Name, True, first, aCount));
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

class function TXlsxTables.InsertColumn(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId, aIndex: integer; const aName: string;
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
  var first: boolean := at = found.Area.Left;
  var map: TReferenceMap := TReferenceMap.Inserted(aSheet.Name, False, at, 1);
  if first or (at > found.Area.Right) then
    map.Grown := found.Part;
  map.LikeBelow := first;
  var moved: string := Along(aRun.Book, store, found, at);
  Result := aRun.Run(aSheet, map);
  if Result <> '' then
    Exit;
  aBeside := moved;
  store.FindTable(aId, True, found);
  if first then // Excel: the table's new first column is as its old first one, not as the column left of the table
    for var row := found.Area.Top to found.Area.Bottom do
      StyleCells(store, TArea.Make(row, at, row, at), store.EffectiveStyle(row, at + 1));
  if (aName <> '') and not aTaken then
  begin
    found.Table.TableColumns.TableColumn[aIndex - 1].Name := EncodeText(aName);
    if found.DataTop > found.Area.Top then
      store.PutText(found.Area.Top, at, aName, True);
  end;
  store.Forget;
  aRun.Book.ValueChanged;
end;

class function TXlsxTables.DeleteColumn(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId, aIndex: integer; out aBeside: string): string;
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
  Result := Along(aRun.Book, store, found, at, at);
  if Result <> '' then
    Exit(Format('above or under the column is %s: it would go with the whole sheet column, Calcite does not delete the table''s ' +
      'rows alone yet', [Result]));
  if at < TUtility.cMaxColumn then
    aBeside := Along(aRun.Book, store, found, at + 1);
  Result := aRun.Run(aSheet, TReferenceMap.Deleted(aSheet.Name, False, at, 1));
  if Result <> '' then
    aBeside := '';
end;

class function TXlsxTables.SetTotal(aBook: TXlsxBook; aStore: TXlsxSheet; aId, aColumn: integer; aTotal: TTableTotal;
  const aText: string): string;
begin
  var found: TXlsxTable;
  if not aStore.FindTable(aId, True, found) then
    Exit(cGone);
  Result := 'the column is no longer in the table';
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
      aStore.Forget;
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
  Result := 'the column is no longer in the table';
end;

{$REGION 'the resize'}

type
  // a resize worked out: the table's place before and after, its first data row, its last one before and after
  TResizePlan = record
    Was, Area: TArea;
    DataTop, WasData, Data: integer;
    Totals: boolean;
    function Kept(aColumn: integer): boolean;
  end;

function TResizePlan.Kept(aColumn: integer): boolean;
begin
  Result := (aColumn >= Was.Left) and (aColumn <= Was.Right);
end;

// Excel's reading of aArea: the header and the data rows, the totals row where it is now not counted. Why, or ''
function PlanResize(const aTable: TXlsxTable; const aArea: TArea; out aPlan: TResizePlan): string;
begin
  aPlan := Default(TResizePlan);
  aPlan.Was := aTable.Area;
  aPlan.DataTop := aTable.DataTop;
  aPlan.WasData := aTable.DataBottom;
  aPlan.Totals := aTable.DataBottom < aTable.Area.Bottom;
  aPlan.Data := aArea.Bottom;
  if aPlan.Totals and (aArea.Bottom >= aTable.Area.Bottom) then
    Dec(aPlan.Data);
  if (aArea.Top <> aTable.Area.Top) or (aArea.Left > aTable.Area.Right) or (aArea.Right < aTable.Area.Left) or
    (aPlan.Data < aPlan.DataTop) then
    Exit('This range won''t work because it doesn''t align with the existing table. The table requires headers to remain ' +
      'in the same row and include at least one row of data, and the new range should overlap the existing table.');
  aPlan.Area := TArea.Make(aArea.Top, aArea.Left, aPlan.Data + Ord(aPlan.Totals), aArea.Right);
  if aPlan.Area.Bottom > TUtility.cMaxRow then
    Exit('the totals row would be past the sheet''s last row');
  Result := '';
end;

// what stands in the way of the resize, '' when nothing does
function ResizeBlocker(aBook: TXlsxBook; aStore: TXlsxSheet; const aTable: TXlsxTable; const aPlan: TResizePlan): string;
const
  cInTheWay = 'in the totals row''s way is %s (%s): Excel moves those cells past the row, Calcite does not yet';
begin
  if aTable.Table.TableType <> stttWorksheet then
    Exit('the table is fed by a query or an XML map: Calcite does not resize one yet');
  Result := AreaBlocker(aStore, aPlan.Area, aTable.Id, True);
  if Result <> '' then
    Exit;
  if aTable.Table.IsPresent('AutoFilter') then
  begin
    var leaving, staying: boolean;
    leaving := False;
    staying := False;
    for var filtered: TFilterColumnCT in aTable.Table.AutoFilter.FilterColumn do
      if (aPlan.Was.Left + integer(filtered.ColId) >= aPlan.Area.Left) and
        (aPlan.Was.Left + integer(filtered.ColId) <= aPlan.Area.Right) then
        staying := True
      else
        leaving := True;
    if leaving and staying then
      Exit('a filtered column would leave the table while another one filters: clear the filter first');
  end;
  if not aPlan.Totals then
    Exit;
  var left: integer := Min(aPlan.Was.Left, aPlan.Area.Left);
  var right: integer := Max(aPlan.Was.Right, aPlan.Area.Right);
  if aPlan.Data > aPlan.WasData then
    Exit(StripBlocker(aBook, aStore, TArea.Make(aPlan.Was.Bottom + 1, left, aPlan.Area.Bottom, right), cInTheWay, False));
  if aPlan.Data < aPlan.WasData then
    Exit(StripBlocker(aBook, aStore, TArea.Make(aPlan.Data + 1, left, aPlan.WasData, right), cInTheWay, True));
  for var column := aPlan.Area.Left to aPlan.Area.Right do
  begin
    var cell: TCellCT := aStore.FindCell(aPlan.Area.Bottom, column);
    if not aPlan.Kept(column) and (cell <> nil) and HasValue(cell) then
      Exit(Format('%s is not empty where a new column meets the totals row: Excel keeps it as the total, Calcite does not yet',
        [TUtility.CellName(aPlan.Area.Bottom, column)]));
  end;
end;

// the resized table's columns' names: the kept ones', the new ones' from their header cells as Excel names them. Why, or ''
function ResizedNames(aBook: TXlsxBook; aStore: TXlsxSheet; const aTable: TXlsxTable; const aPlan: TResizePlan;
  out aNames: TArray<string>): string;
begin
  Result := '';
  var kept: TArray<boolean>;
  SetLength(aNames, aPlan.Area.Right - aPlan.Area.Left + 1);
  SetLength(kept, Length(aNames));
  for var index := 0 to High(aNames) do
  begin
    var column: integer := aPlan.Area.Left + index;
    kept[index] := aPlan.Kept(column);
    if kept[index] then
      aNames[index] := aTable.ColumnName(column - aPlan.Was.Left)
    else if (aPlan.DataTop > aPlan.Area.Top) and not HeaderText(aBook, aStore, aPlan.Area.Top, column, aNames[index], Result) then
      Exit;
  end;
  UniqueNames(aNames, kept);
end;

// the columns leaving the table as a reference map names them: Sales[Q1]
function GoneColumns(const aTable: TXlsxTable; const aPlan: TResizePlan): TArray<string>;
begin
  Result := nil;
  var stored: string := DecodeText(string(aTable.Table.Name));
  for var index := 0 to aTable.ColumnCount - 1 do
    if (aPlan.Was.Left + index < aPlan.Area.Left) or (aPlan.Was.Left + index > aPlan.Area.Right) then
    begin
      Result := Result + [Format('%s[%s]', [aTable.Name, aTable.ColumnName(index)])];
      if not AnsiSameText(stored, aTable.Name) then
        Result := Result + [Format('%s[%s]', [stored, aTable.ColumnName(index)])];
    end;
end;

// the table's columns over its new place: the kept ones as they are, the new ones aNames' with the next ids, as Excel gives
procedure ResizeColumns(const aTable: TXlsxTable; const aPlan: TResizePlan; const aNames: TArray<string>);
begin
  var columns: TTableColumnCTList := aTable.Table.TableColumns.TableColumn;
  var id: cardinal := 0;
  for var column: TTableColumnCT in columns do
    if column.Id > id then
      id := column.Id;
  for var index := columns.Count - 1 downto 0 do
    if (aPlan.Was.Left + index < aPlan.Area.Left) or (aPlan.Was.Left + index > aPlan.Area.Right) then
      columns.Delete(index);
  for var index := 0 to High(aNames) do
    if not aPlan.Kept(aPlan.Area.Left + index) then
    begin
      var column: TTableColumnCT := TTableColumnCT.Create;
      Inc(id);
      column.Id := id;
      column.Name := EncodeText(aNames[index]);
      columns.Insert(index, column);
    end;
  aTable.Table.TableColumns.Count := columns.Count;
  aTable.Table.TableColumns.SetPresent(@aTable.Table.TableColumns.Count);
end;

procedure ShowRows(aStore: TXlsxSheet; aTop, aBottom: integer);
begin
  if aTop > aBottom then
    Exit;
  var change: TAxisChange := Default(TAxisChange);
  change.Aspects := [axHidden];
  change.Value.Hidden := False;
  aStore.ApplyAxis(True, aTop, aBottom, change);
end;

// the autofilter over the new rows and columns; rows leaving a filtered table are shown. Excel filters again, Calcite not
procedure ResizeFilter(aStore: TXlsxSheet; const aTable: TXlsxTable; const aPlan: TResizePlan);
begin
  if not aTable.Table.IsPresent('AutoFilter') then
    Exit;
  var filter: TAutoFilterCT := aTable.Table.AutoFilter;
  filter.Ref := TArea.Make(aPlan.Area.Top, aPlan.Area.Left, aPlan.Data, aPlan.Area.Right).CellsAddress;
  if filter.FilterColumn.Count = 0 then
    Exit;
  for var index := filter.FilterColumn.Count - 1 downto 0 do
  begin
    var column: integer := aPlan.Was.Left + integer(filter.FilterColumn[index].ColId);
    if (column < aPlan.Area.Left) or (column > aPlan.Area.Right) then
      filter.FilterColumn.Delete(index)
    else
      filter.FilterColumn[index].ColId := column - aPlan.Area.Left;
  end;
  if filter.FilterColumn.Count = 0 then
    ShowRows(aStore, aPlan.DataTop, Max(aPlan.Data, aPlan.WasData))
  else
    ShowRows(aStore, aPlan.Data + 1, aPlan.WasData);
end;

// the recorded sort over the new data rows; a key whose column left is gone. Excel sorts again, Calcite does not
procedure ResizeSort(const aTable: TXlsxTable; const aPlan: TResizePlan);
begin
  if not aTable.Table.IsPresent('SortState') then
    Exit;
  var sort: TSortStateCT := aTable.Table.SortState;
  sort.Ref := TArea.Make(aPlan.DataTop, aPlan.Area.Left, aPlan.Data, aPlan.Area.Right).CellsAddress;
  for var index := sort.SortCondition.Count - 1 downto 0 do
  begin
    var key: TArea;
    if TArea.TryParse(sort.SortCondition[index].Ref, key) and (key.Left = key.Right) and (key.Left >= aPlan.Area.Left) and
      (key.Left <= aPlan.Area.Right) then
      sort.SortCondition[index].Ref := TArea.Make(aPlan.DataTop, key.Left, aPlan.Data, key.Left).CellsAddress
    else
      sort.SortCondition.Delete(index);
  end;
  if sort.SortCondition.Count = 0 then
    aTable.Table.Clear('SortState');
end;

// the new data rows: a column in one format all the way down gives it to them, a calculated one its formula to empty cells
procedure FillNewRows(aStore: TXlsxSheet; const aTable: TXlsxTable; const aPlan: TResizePlan);
begin
  for var column := Max(aPlan.Was.Left, aPlan.Area.Left) to Min(aPlan.Was.Right, aPlan.Area.Right) do
  begin
    var style: cardinal := aStore.EffectiveStyle(aPlan.DataTop, column);
    var same: boolean := style <> 0;
    for var row := aPlan.DataTop + 1 to aPlan.WasData do
      same := same and (aStore.EffectiveStyle(row, column) = style);
    if same then
      StyleCells(aStore, TArea.Make(aPlan.WasData + 1, column, aPlan.Data, column), style);
    var entry: TTableColumnCT := aTable.Table.TableColumns.TableColumn[column - aPlan.Area.Left];
    if not entry.IsPresent('CalculatedColumnFormula') or entry.CalculatedColumnFormula.&Array then
      Continue;
    var text: string := DecodeText(entry.CalculatedColumnFormula.XmlValue);
    for var row := aPlan.WasData + 1 to aPlan.Data do
    begin
      var value: Variant;
      var filled, why: string;
      if (aStore.ValueAt(row, column, value) = cvEmpty) and not aStore.FormulaText(row, column, filled) and
        ShiftFormula(text, TReferenceMap.Fill(row - aPlan.DataTop, 0), filled, why) then
        aStore.PutFormula(row, column, filled);
    end;
  end;
end;

// the sheet's conditional formats and validations over the table's data rows follow them, as in Excel
procedure ResizeAreas(aStore: TXlsxSheet; const aMap: TReferenceMap);

  function Moved(const aSqref: string): string;
  begin
    Result := '';
    for var item: string in aSqref.Split([' '], TStringSplitOptions.ExcludeEmpty) do
    begin
      var area: TArea;
      var text: string := item;
      if TArea.TryParse(item, area) and aMap.ResizedRows(area.Left, area.Right, True, area.Top, area.Bottom) then
        text := area.CellsAddress;
      if Result <> '' then
        Result := Result + ' ';
      Result := Result + text;
    end;
  end;

begin
  var sheet: TWorksheetE := aStore.Objects(True);
  for var formatting: TConditionalFormattingCT in sheet.ConditionalFormatting do
    formatting.Sqref := Moved(formatting.Sqref);
  if sheet.IsPresent('DataValidations') then
    for var validation: TDataValidationCT in sheet.DataValidations.DataValidation do
      validation.Sqref := Moved(validation.Sqref);
end;

// the totals row from its old place to the new one, a kept column's cell in its format; the old row is a plain one then
procedure MoveTotals(aBook: TXlsxBook; aStore: TXlsxSheet; const aTable: TXlsxTable; const aPlan: TResizePlan;
  const aStyles: TArray<cardinal>);
begin
  for var index := 0 to aTable.ColumnCount - 1 do
  begin
    var column: integer := aPlan.Area.Left + index;
    if aPlan.Kept(column) and (aStore.EffectiveStyle(aPlan.Area.Bottom, column) <> aStyles[column - aPlan.Was.Left]) then
      StyleCells(aStore, TArea.Make(aPlan.Area.Bottom, column, aPlan.Area.Bottom, column), aStyles[column - aPlan.Was.Left]);
    WriteTotal(aBook, aStore, aTable, index);
  end;
end;

class function TXlsxTables.Resize(aRun: TXlsxRun; aSheet: TXlsxWalkSheet; aId: integer; const aArea: TArea): string;
begin
  var store: TXlsxSheet := aSheet.Store;
  var found: TXlsxTable;
  if not store.FindTable(aId, False, found) then
    Exit(cGone);
  var plan: TResizePlan;
  var names: TArray<string>;
  Result := PlanResize(found, aArea, plan);
  if (Result <> '') or (plan.Area.CellsAddress = plan.Was.CellsAddress) then
    Exit;
  Result := ResizeBlocker(aRun.Book, store, found, plan);
  if Result = '' then
    Result := ResizedNames(aRun.Book, store, found, plan, names);
  if Result <> '' then
    Exit;
  var moved: boolean := plan.Totals and (plan.Data <> plan.WasData);
  var map: TReferenceMap := TReferenceMap.TableResized(aSheet.Name, found.Body, plan.Data, plan.Area.Bottom,
    GoneColumns(found, plan));
  Result := aRun.DropTables(aSheet, map);
  if Result <> '' then
    Exit;
  store.FindTable(aId, True, found);
  found.Table.Clear(@found.Table.InsertRow);
  var totals: TArray<cardinal> := nil;
  if moved then
  begin
    SetLength(totals, plan.Was.Right - plan.Was.Left + 1);
    for var column := plan.Was.Left to plan.Was.Right do
      totals[column - plan.Was.Left] := store.EffectiveStyle(plan.Was.Bottom, column);
    ClearCells(store, TArea.Make(plan.Was.Bottom, plan.Was.Left, plan.Was.Bottom, plan.Was.Right));
  end;
  ResizeColumns(found, plan, names);
  if plan.DataTop > plan.Area.Top then
    WriteHeaders(store, plan.Area, names);
  found.Table.Ref := plan.Area.CellsAddress;
  found.Area := plan.Area;
  found.DataBottom := plan.Data;
  ResizeFilter(store, found, plan);
  ResizeSort(found, plan);
  if plan.Data > plan.WasData then
    FillNewRows(store, found, plan);
  if moved then
    MoveTotals(aRun.Book, store, found, plan, totals);
  ResizeAreas(store, map);
  store.Forget;
  aRun.Book.ValueChanged;
  aRun.Book.FormulaChanged;
end;

{$ENDREGION}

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
function SortBlocker(aBook: TXlsxBook; aStore: TXlsxSheet; const aBody: TArea): string;
begin
  Result := '';
  for var merged: TArea in aStore.AreasOver(akMerge, aBody) do
    Exit(Format('the rows hold a merged area (%s)', [merged.CellsAddress]));
  for var kind: TAreaKind in [akArray, akSpill, akDataTable] do
    for var formula: TArea in aStore.AreasOver(kind, aBody) do
      Exit(Format('the rows hold an array formula (%s): Calcite does not move one yet', [formula.CellsAddress]));
  var what, where: string;
  if Attached(aBook, aStore, aBody, False, what, where) then
    Result := Format('the rows hold %s (%s): Excel moves it with its row, Calcite does not yet', [what, where]);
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
  var rows: TXlsxRows := aStore.RowList(False);
  var first, last: integer;
  rows.Span(aArea.Top, aArea.Bottom, first, last);
  for var rowIndex: integer := first to last do
    for var cell: TCellCT in rows.Row(rowIndex).C do
      if cell.IsPresent('F') and (cell.F.T = stcftShared) and aArea.Holds(aArea.Top, TUtility.ColumnOf(cell.R)) and
        ((shared = nil) or (shared[High(shared)] <> cell.F.Si)) then
        shared := shared + [cell.F.Si];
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
  var map: TReferenceMap := TReferenceMap.Fill(aRows, 0);
  map.Unnamed := True;
  var moved, why: string;
  if ShiftFormula(DecodeText(aCell.F.XmlValue), map, moved, why) then
    aCell.F.XmlValue := EncodeText(moved);
end;

// row aTargets[i] takes row aRows[i]'s cells in the area's columns, aHidden: its hidden mark too. True: a formula moved
function MoveRows(aStore: TXlsxSheet; const aArea: TArea; const aRows: TArray<TSortRow>; const aTargets: TArray<integer>;
  aHidden: boolean): boolean;
begin
  Result := False;
  var rows: TXlsxRows := aStore.RowList(True);
  var styles: TArray<TArray<cardinal>>;
  var cells: TArray<TArray<TCellCT>>;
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
  begin
    var rowIndex, first: integer;
    if (aRows[index].Row = aTargets[index]) or not rows.Find(aRows[index].Row, rowIndex) then
      Continue;
    var row: TRowCT := rows.Row(rowIndex);
    FindInRow(row, aArea.Left, first);
    while (first < row.C.Count) and (TUtility.ColumnOf(row.C[first].R) <= aArea.Right) do
      cells[index] := cells[index] + [row.C.Extract(row.C[first])];
  end;
  for var index := 0 to High(aRows) do
  begin
    var target: integer := aTargets[index];
    if cells[index] <> nil then
    begin
      var row: TRowCT := aStore.RowEntries(target, target)[0];
      row.Clear('Spans'); // a hint for readers, no longer true
      for var cell: TCellCT in cells[index] do
      begin
        var column: integer := TUtility.ColumnOf(cell.R);
        var at: integer;
        cell.R := TUtility.CellName(target, column);
        if cell.IsPresent('F') then
        begin
          MoveFormula(cell, target - aRows[index].Row);
          if rows.Find(target, at) then
            rows.FormulaAdded(at);
          Result := True;
        end;
        FindInRow(row, column, at);
        row.C.Insert(at, cell);
      end;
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
  aStore.Forget;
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

class function TXlsxTables.Sort(aBook: TXlsxBook; aStore: TXlsxSheet; aId: integer; const aKeys: TArray<TSortKey>;
  out aStale: boolean): string;
begin
  aStale := False;
  var found: TXlsxTable;
  if not aStore.FindTable(aId, True, found) then
    Exit(cGone);
  var body: TArea := TArea.Make(found.DataTop, found.Area.Left, found.DataBottom, found.Area.Right);
  Result := SortBlocker(aBook, aStore, body);
  if Result <> '' then
    Exit;
  var filtered: boolean := found.Table.IsPresent('AutoFilter') and (found.Table.AutoFilter.FilterColumn.Count > 0);
  var rows: TArray<TSortRow>;
  var formulas: boolean;
  Result := SortRows(aStore, found, aKeys, filtered, rows, formulas);
  if Result <> '' then
    Exit;
  if not UnshareIn(aStore, body) then
    Exit('a shared formula in the rows does not read');
  aStale := formulas and (aBook.ValuesChanged or aBook.FormulasWritten);
  var targets: TArray<integer>;
  SetLength(targets, Length(rows));
  for var index := 0 to High(rows) do
    targets[index] := rows[index].Row;
  SortOrder(rows, aKeys);
  if MoveRows(aStore, body, rows, targets, filtered) then
    aBook.FormulaChanged;
  aBook.ValueChanged;
  WriteSortState(found, aKeys);
end;

{$ENDREGION}

end.
