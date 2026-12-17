unit ProRock.Calcite.Xlsx.Rows;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Calcite.Utility, ProRock.Calcite.Xlsx.Peek;

type
  // a worksheet's rows by their index in the list: the only code that touches SheetData.Row
  TXlsxRows = class
  private
    fSheet: TWorksheetE;
    fList: TRowCTList;
    // an entry a row; First, Last and Height hold for an unread row only
    fEntries: TArray<TRowShape>;
    fCount: integer;
    // False: the rows themselves answer - the objects are handed out, or Fill did not end (the user's OnIssue may raise)
    fKept, fHandedOut: boolean;
    // where the last search ended
    fHint: integer;
    procedure Fill;
    procedure OpenEntries(aIndex, aCount: integer);
    function GetCount: integer;
    // what an unread row's text tells; False: read already, or not looked into
    function Unread(aIndex: integer; out aShape: TRowShape): boolean;
  public
    // the sheet's rows from now on, a missing r filled; nothing is done for the sheet it has already
    procedure Attach(aSheet: TWorksheetE);
    // the user may change the objects at any time: the entries are dropped for good
    procedure HandOut;

    // the index of row aRow, or where it goes
    function Find(aRow: integer; out aIndex: integer): boolean;
    // the rows of aTop..aBottom: for var i := first to last do
    procedure Span(aTop, aBottom: integer; out aFirst, aLast: integer);
    function Number(aIndex: integer): integer;
    // the first and last cell's columns, 0 without cells
    procedure Ends(aIndex: integer; out aFirst, aLast: integer);
    // False: the row has none; True: look
    function MayHoldFormula(aIndex: integer): boolean;
    function MayHoldHeight(aIndex: integer): boolean;
    // an unread row's text; False: the row is read already
    function Text(aIndex: integer; out aText: PChar; out aSize: integer): boolean;
    // the row's object: reads it
    function Row(aIndex: integer): TRowCT;

    function Insert(aIndex, aNumber: integer): TRowCT; overload;
    procedure Insert(aIndex: integer; const aRows: TArray<TRowCT>); overload;
    procedure Delete(aIndex: integer);
    // the rows from aFrom on are aDelta further, their cells' addresses too
    procedure Shift(aFrom, aDelta: integer);
    // a formula was put into a cell of the row
    procedure FormulaAdded(aIndex: integer);

    // for the tests: where the entries and the rows differ, '' when nowhere
    function Fault: string;

    property Count: integer read GetCount;
  end;

implementation

uses System.SysUtils, System.Math;

function NumberOf(aRow: TRowCT): integer;
begin
  Result := Min(aRow.R, cardinal(MaxInt div 2));
end;

function HasFormula(aRow: TRowCT): boolean;
begin
  for var cell: TCellCT in aRow.C do
    if cell.IsPresent('F') then
      Exit(True);
  Result := False;
end;

{ TXlsxRows }

procedure TXlsxRows.Attach(aSheet: TWorksheetE);
begin
  if aSheet = fSheet then
  begin
    if not fKept then
      fList := aSheet.SheetData.Row; // the user may have put another one there
    Exit;
  end;
  fSheet := aSheet;
  fList := aSheet.SheetData.Row;
  fHint := 0;
  fHandedOut := False;
  fKept := False;
  Fill;
end;

// r is optional (other writers leave it out): the next row, the next column - the part stays unchanged
procedure TXlsxRows.Fill;
begin
  var entries: TArray<TRowShape>;
  SetLength(entries, fList.Count);
  var number: cardinal := 0;
  for var index: integer := 0 to High(entries) do
  begin
    var text: PChar;
    var size: integer;
    if fList.UnreadText(index, text, size) and RowNumbered(text, size, entries[index]) then
    begin
      number := entries[index].Number;
      Continue;
    end;
    var row: TRowCT := fList[index];
    if row.R = 0 then
      row.R := number + 1;
    number := row.R;
    var column: integer := 0;
    for var cell: TCellCT in row.C do
    begin
      var cellColumn: integer := TUtility.ColumnOf(cell.R);
      if cellColumn = 0 then
      begin
        cellColumn := column + 1;
        cell.R := TUtility.CellName(number, cellColumn);
      end;
      column := cellColumn;
    end;
    entries[index].Number := NumberOf(row);
    entries[index].MayHoldFormula := HasFormula(row);
  end;
  if fHandedOut then
    Exit;
  fEntries := entries;
  fCount := Length(entries);
  fKept := True;
end;

procedure TXlsxRows.HandOut;
begin
  fHandedOut := True;
  fKept := False;
  fEntries := nil;
  fCount := 0;
end;

function TXlsxRows.GetCount: integer;
begin
  Result := fList.Count;
end;

function TXlsxRows.Unread(aIndex: integer; out aShape: TRowShape): boolean;
begin
  var text: PChar;
  var size: integer;
  Result := fList.UnreadText(aIndex, text, size);
  if Result then
    if fKept then
      aShape := fEntries[aIndex]
    else
      Result := RowNumbered(text, size, aShape);
end;

function TXlsxRows.Number(aIndex: integer): integer;
begin
  if fKept then
    Exit(fEntries[aIndex].Number);
  Result := 0;
  var text: PChar;
  var size: integer;
  var walk: TRowPeek;
  if fList.UnreadText(aIndex, text, size) then
    Result := walk.Start(text, size);
  if Result = 0 then
    Result := NumberOf(fList[aIndex]);
end;

function TXlsxRows.Find(aRow: integer; out aIndex: integer): boolean;
begin
  var low: integer := 0;
  var high: integer := Count - 1;
  // rows are mostly asked for in order: the last one found, the one after it, the end
  for var near: integer := fHint to Min(fHint + 1, high) do
    if Number(near) = aRow then
    begin
      fHint := near;
      aIndex := near;
      Exit(True);
    end;
  if (high >= 0) and (Number(high) < aRow) then
    low := high + 1;
  Result := False;
  while (low <= high) and not Result do
  begin
    var middle: integer := (low + high) shr 1;
    var there: integer := Number(middle);
    if there < aRow then
      low := middle + 1
    else if there > aRow then
      high := middle - 1
    else
    begin
      low := middle;
      Result := True;
    end;
  end;
  aIndex := low;
  fHint := low;
end;

procedure TXlsxRows.Span(aTop, aBottom: integer; out aFirst, aLast: integer);
begin
  if not Find(aBottom, aLast) then
    Dec(aLast);
  Find(aTop, aFirst);
end;

procedure TXlsxRows.Ends(aIndex: integer; out aFirst, aLast: integer);
begin
  var shape: TRowShape;
  if Unread(aIndex, shape) then
  begin
    aFirst := shape.First;
    aLast := shape.Last;
    Exit;
  end;
  aFirst := 0;
  aLast := 0;
  var cells: TCellCTList := fList[aIndex].C;
  if cells.Count = 0 then
    Exit;
  aFirst := TUtility.ColumnOf(cells.First.R);
  aLast := TUtility.ColumnOf(cells.Last.R);
end;

function TXlsxRows.MayHoldFormula(aIndex: integer): boolean;
begin
  if fKept then
    Exit(fEntries[aIndex].MayHoldFormula);
  var shape: TRowShape;
  Result := not Unread(aIndex, shape) or shape.MayHoldFormula;
end;

function TXlsxRows.MayHoldHeight(aIndex: integer): boolean;
begin
  var shape: TRowShape;
  Result := not Unread(aIndex, shape) or shape.Height;
end;

function TXlsxRows.Text(aIndex: integer; out aText: PChar; out aSize: integer): boolean;
begin
  Result := fList.UnreadText(aIndex, aText, aSize);
end;

function TXlsxRows.Row(aIndex: integer): TRowCT;
begin
  Result := fList[aIndex];
end;

// aCount empty entries at aIndex
procedure TXlsxRows.OpenEntries(aIndex, aCount: integer);
begin
  if fCount + aCount > Length(fEntries) then
    SetLength(fEntries, (fCount + aCount) * 3 div 2 + 16);
  if aIndex < fCount then
    Move(fEntries[aIndex], fEntries[aIndex + aCount], (fCount - aIndex) * SizeOf(TRowShape));
  FillChar(fEntries[aIndex], aCount * SizeOf(TRowShape), 0);
  Inc(fCount, aCount);
end;

function TXlsxRows.Insert(aIndex, aNumber: integer): TRowCT;
begin
  Result := TRowCT.Create;
  Result.R := aNumber;
  fList.Insert(aIndex, Result);
  if not fKept then
    Exit;
  OpenEntries(aIndex, 1);
  fEntries[aIndex].Number := aNumber;
end;

procedure TXlsxRows.Insert(aIndex: integer; const aRows: TArray<TRowCT>);
begin
  if aRows = nil then
    Exit;
  for var index: integer := High(aRows) downto 0 do
    fList.Insert(aIndex, aRows[index]);
  if not fKept then
    Exit;
  OpenEntries(aIndex, Length(aRows));
  for var index: integer := 0 to High(aRows) do
  begin
    fEntries[aIndex + index].Number := NumberOf(aRows[index]);
    fEntries[aIndex + index].MayHoldFormula := HasFormula(aRows[index]);
  end;
end;

procedure TXlsxRows.Delete(aIndex: integer);
begin
  fList.Delete(aIndex);
  if not fKept then
    Exit;
  Dec(fCount);
  if aIndex < fCount then
    Move(fEntries[aIndex + 1], fEntries[aIndex], (fCount - aIndex) * SizeOf(TRowShape));
end;

procedure TXlsxRows.Shift(aFrom, aDelta: integer);
begin
  for var index: integer := aFrom to Count - 1 do
  begin
    var moved: TRowCT := fList[index];
    moved.R := integer(moved.R) + aDelta;
    for var cell: TCellCT in moved.C do
      cell.R := TUtility.CellName(moved.R, TUtility.ColumnOf(cell.R));
    if fKept then
      fEntries[index].Number := NumberOf(moved);
  end;
end;

procedure TXlsxRows.FormulaAdded(aIndex: integer);
begin
  if fKept then
    fEntries[aIndex].MayHoldFormula := True;
end;

function TXlsxRows.Fault: string;
begin
  Result := '';
  if not fKept then
    Exit;
  if fCount <> Count then
    Exit(Format('%d entries, %d rows', [fCount, Count]));
  for var index: integer := 0 to fCount - 1 do
  begin
    var entry: TRowShape := fEntries[index];
    if (index > 0) and (entry.Number <= fEntries[index - 1].Number) then
      Exit(Format('row %d stands after row %d', [entry.Number, fEntries[index - 1].Number]));
    var source: PChar;
    var size: integer;
    var shape: TRowShape;
    if fList.UnreadText(index, source, size) then
    begin
      if not RowNumbered(source, size, shape) or (shape.Number <> entry.Number) or (shape.First <> entry.First) or
        (shape.Last <> entry.Last) or (shape.Height <> entry.Height) or
        shape.MayHoldFormula and not entry.MayHoldFormula then
        Exit(Format('the unread row at %d is not as its entry tells (row %d)', [index, entry.Number]));
      Continue;
    end;
    var there: TRowCT := fList[index];
    if NumberOf(there) <> entry.Number then
      Exit(Format('the row at %d is %d, its entry''s number %d', [index, NumberOf(there), entry.Number]));
    if HasFormula(there) and not entry.MayHoldFormula then
      Exit(Format('row %d holds a formula, its entry none', [entry.Number]));
    for var cell: TCellCT in there.C do
      if not SameText(cell.R, TUtility.CellName(entry.Number, TUtility.ColumnOf(cell.R))) then
        Exit(Format('the cell %s is in row %d', [cell.R, entry.Number]));
  end;
end;

end.
