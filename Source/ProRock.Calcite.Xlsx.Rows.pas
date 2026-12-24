unit ProRock.Calcite.Xlsx.Rows;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Calcite.Utility, ProRock.Calcite.Xlsx.Peek;

type
  TXlsxRows = class;

  // a cell and the place it has now: its own r may tell an older one until a save
  TGridCell = record
    Row, Column: integer;
    Cell: TCellCT;
  end;

  // a row's cells of some columns, from the left; the one just given may be removed
  TGridRowCells = record
  private
    fRow: TRowCT;
    fRight, fIndex: integer;
    fCurrent: TGridCell;
  public
    function GetEnumerator: TGridRowCells;
    function MoveNext: boolean;
    property Current: TGridCell read fCurrent;
  end;

  TGridRow = record
    Number: integer;
    Row: TRowCT;
    function Cells(aLeft: integer = 1; aRight: integer = TUtility.cMaxColumn): TGridRowCells;
  end;

  // the rows a walk reads, the others passed by: with a cell in its columns; that may hold a formula, one naming a cell, an area
  TGridWalk = (gwRows, gwCells, gwFormulas, gwNamingCells, gwAreas);

  // rows from the top; the one just given may be deleted
  TGridRows = record
  private
    fRows: TXlsxRows;
    fWalk: TGridWalk;
    fBottom, fLeft, fRight, fIndex: integer;
    fCurrent: TGridRow;
  public
    function GetEnumerator: TGridRows;
    function MoveNext: boolean;
    property Current: TGridRow read fCurrent;
  end;

  // an area's cells, row by row
  TGridCells = record
  private
    fRows: TGridRows;
    fCells: TGridRowCells;
  public
    function GetEnumerator: TGridCells;
    function MoveNext: boolean;
    property Current: TGridCell read fCells.fCurrent;
  end;

  // a worksheet's rows and cells by their numbers, the only code that touches SheetData.Row; inside, a row is its index in the list
  TXlsxRows = class
  private
    fSheet: TWorksheetE;
    fList: TRowCTList;
    // an entry a row; First, Last and Height hold for an unread row only
    fEntries: TArray<TRowShape>;
    fCount: integer;
    // False: the rows themselves answer - the objects are handed out, or Fill did not end (the user's OnIssue may raise)
    fKept, fHandedOut: boolean;
    // from here on the cells' addresses may tell the row before a Shift (the column is right), until a save; cNone: nowhere
    fStaleFrom: integer;
    // from here on an unread row's text may tell its number before a Shift, its entry the true one; cNone: nowhere
    fTextStale: integer;
    // the row written last, renumbered; fAsked: the sheet asks WriteRow
    fBuffer: string;
    fAsked: boolean;
    // where the last search ended
    fHint: integer;
    // by index, how often Look let the row's text be walked; not moved with the rows: it decides the speed only
    fLooks: TArray<byte>;
    // the column moves the unread rows have not seen: one with Moved in its entry gets them as it is read or written
    fColumns: TColumnMap;
    // an unread row drops its automatic height as it is read or written
    fFit: boolean;
    // where the last look at a row's text stopped; dropped with the objects: another text may stand at the same address
    fPlace: TPeekPlace;
    // where ColumnEntry found the last one
    fColumnAt: integer;
    procedure Fill;
    procedure OpenEntries(aIndex, aCount: integer);
    // the row's object, made with the number its entry tells
    function Read(aIndex: integer): TRowCT;
    procedure SettleRead;
    procedure WriteRow(aList: TObject; aIndex: integer; var aText: PChar; var aLength: integer);
    function GetCount: integer;
    // the index of row aRow, or where it goes
    function Find(aRow: integer; out aIndex: integer): boolean;
    // the rows of aTop..aBottom: for var i := first to last do
    procedure Span(aTop, aBottom: integer; out aFirst, aLast: integer);
    function Number(aIndex: integer): integer;
    // the first and last cell's columns, 0 without cells
    procedure Ends(aIndex: integer; out aFirst, aLast: integer);
    // False: the row has none; True: look
    function MayHoldFormula(aIndex: integer): boolean;
    function MayHoldArea(aIndex: integer): boolean;
    function NoCell(aIndex: integer): boolean;
    function Wanted(aIndex: integer; const aWalk: TGridRows): boolean;
    function Walk(aWalk: TGridWalk; aTop, aBottom: integer): TGridRows;
    function Insert(aIndex, aNumber: integer): TRowCT;
    procedure Delete(aIndex: integer);
    // what an unread row's text tells; False: read already, or not looked into
    function Unread(aIndex: integer; out aShape: TRowShape): boolean;
    // a waiting row's text is not what is written: WriteRow gives that, Read makes the row so
    function Late(aIndex: integer): boolean;
    // an unread row its entry answers for: a column move and new heights reach it as it is read
    function Waits(aIndex: integer): boolean;
    // the column in an unread row's text that stands at aColumn; 0: none, -1: the row's objects answer
    function TextColumn(aIndex, aColumn: integer): integer;
    // an unread row's text; False: the row is read already
    function Text(aIndex: integer; out aText: PChar; out aSize: integer): boolean;
    // Text, to walk it from its start; False too for a row walked often: its objects are faster then
    function Look(aIndex: integer; out aText: PChar; out aSize: integer): boolean;
    // the rows from aFrom on are aDelta further; their cells' addresses wait: take a cell's row from Number
    procedure Shift(aFrom, aDelta: integer);
    // whole columns inserted or deleted (aDelta < 0), the waiting rows' part; aReleased: their deleted cells with a shared string
    procedure ColumnsMoved(aFirst, aDelta: integer; aShown: cardinal; out aReleased: integer);
    procedure MoveColumnEntries(aFirst, aDelta: integer);
    function MayHoldHeight(aIndex: integer): boolean;
    // a waiting row's entry after a column move; False: its text does not tell
    function Shifted(aIndex, aFirst, aDelta: integer; aShown: cardinal; var aEntry: TRowShape; out aReleased: integer): boolean;
    property Count: integer read GetCount;
  public
    // the sheet's rows from now on, a missing r filled; the sheet it has already: only the place kept in a text is dropped
    procedure Attach(aSheet: TWorksheetE);
    // the user may change the objects at any time: the addresses are put right, the entries dropped for good
    procedure HandOut;

    // walks: for var at: TGridCell in rows.Cells(area) do
    function Rows(aTop: integer = 1; aBottom: integer = MaxInt): TGridRows;
    function Cells(const aArea: TArea): TGridCells;
    // the rows that may hold a formula; aNamingCells: without those told by FoundNoCell
    function FormulaRows(aNamingCells: boolean = False): TGridRows;
    // those that may hold an array formula, a data table, a shared formula's first cell
    function AreaRows: TGridRows;

    // nil: not there
    function RowAt(aRow: integer): TRowCT;
    function CellAt(aRow, aColumn: integer): TCellCT;
    // a cell a walk gave before, where it stands now: once handed out the user may have moved it
    function Now(const aCell: TGridCell): TGridCell;
    // the rows aTop..aBottom, made where missing
    function RowsFor(aTop, aBottom: integer): TArray<TGridRow>;
    // the cell, made with aStyle where missing (aMade)
    function CellFor(aRow, aColumn: integer; aStyle: cardinal; out aMade: boolean): TCellCT;
    procedure DeleteRow(aRow: integer);
    // the area's cells out of their rows, the caller's until PutCell; the place must be free
    function TakeCells(const aArea: TArea): TArray<TGridCell>;
    procedure PutCell(aRow, aColumn: integer; aCell: TCellCT);
    // from the first cell to the last, no row read for it; 0 all over: no cells
    function UsedArea: TArea;
    // every formula of the row was looked at: plain ones, none names a cell
    procedure FoundNoCell(aRow: integer);
    // around a save: every cell's address right again, an unread row's text put right as it is written until Saved
    procedure Saving;
    procedure Saved;
    // a formula was put into a cell of the row; aArea: an array formula, a data table, a shared formula's first cell
    procedure FormulaAdded(aRow: integer; aArea: boolean = False);

    // whole rows moved, those of a delete (aDelta < 0) gone; the cells' shared strings that went with them. All are read first
    function MoveRows(aFirst, aDelta: integer): integer;
    // the same for columns, their <col> entries too; an inserted one takes the format of the one left of it
    function MoveColumns(aFirst, aDelta: integer): integer;
    // new rows from row aNumber on, where none stand
    procedure InsertRows(aNumber: integer; const aRows: TArray<TRowCT>);
    // the automatic heights dropped: Excel fits them on open
    procedure FitHeights;

    // the cell from an unread row's text, the row left unread; pkUnknown: aObject is the answer, the row read (nil: no cell)
    function Peek(aRow, aColumn: integer; out aCell: TPeekCell; out aObject: TCellCT): TPeeked;
    // the row's own format; False: it has none
    function RowFormat(aRow: integer; out aStyle: cardinal): boolean;
    // the column's <col>, nil when it has none
    function ColumnEntry(aColumn: integer): TColCT;
    function ColumnStyle(aColumn: integer): cardinal;
    // the <col> entries in one <cols> sorted, as Excel writes them (a <cols> added when there is none)
    function SortedColumns: TColCTList;

    // for the tests: how many rows have no objects yet
    function UnreadCount: integer;
    // for the tests: how many are told by FoundNoCell
    function NoCellCount: integer;
    // for the tests: where the entries and the rows differ, '' when nowhere; aSettled: no address may wait
    function Fault(aSettled: boolean): string;

    property HandedOut: boolean read fHandedOut;
  end;

// the <col> entry across aAt split there: ...aAt-1 and aAt...
procedure SplitColumns(aColumns: TColCTList; aAt: cardinal);
// the row's cells where aMap puts them; False: none changed; aTouched: spans is rewritten even so
function MoveCells(aRow: TRowCT; const aMap: TColumnMap; aTouched: boolean = False): boolean;

implementation

uses System.SysUtils, System.Math, System.Generics.Defaults, ProRock.Calcite.Formulas, ProRock.Calcite.Xlsx;

const
  cNone = MaxInt;
  // a row read costs about as much as ten walks to the middle of it
  cMaxLooks = 20;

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

function HasArea(aRow: TRowCT): boolean;
begin
  for var cell: TCellCT in aRow.C do
    if cell.IsPresent('F') and (cell.F.T <> stcftNormal) and ((cell.F.T <> stcftShared) or (cell.F.Ref <> '')) then
      Exit(True);
  Result := False;
end;

// for Fault: a formula that is no plain one, or names a cell
function NamesCell(aRow: TRowCT): boolean;
begin
  Result := True;
  for var cell: TCellCT in aRow.C do
    if cell.IsPresent('F') then
      if (cell.F.T <> stcftNormal) or MayNameCell(DecodeText(cell.F.XmlValue)) then
        Exit;
  Result := False;
end;

procedure SetAddresses(aRow: TRowCT);
begin
  for var cell: TCellCT in aRow.C do
    cell.R := TUtility.CellName(aRow.R, TUtility.ColumnOf(cell.R));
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

// binary search: the cells of a row by column
function FindInRow(aRow: TRowCT; aColumn: integer; out aIndex: integer): boolean;
begin
  var cells: TCellCTList := aRow.C;
  var low: integer := 0;
  var high: integer := cells.Count - 1;
  if (high >= 0) and (TUtility.ColumnOf(cells[high].R) < aColumn) then // a row is mostly written left to right
    low := high + 1;
  while low <= high do
  begin
    var middle: integer := (low + high) shr 1;
    var column: integer := TUtility.ColumnOf(cells[middle].R);
    if column = aColumn then
    begin
      aIndex := middle;
      Exit(True);
    end;
    if column < aColumn then
      low := middle + 1
    else
      high := middle - 1;
  end;
  aIndex := low;
  Result := False;
end;

function MoveCells(aRow: TRowCT; const aMap: TColumnMap; aTouched: boolean): boolean;
begin
  Result := False;
  var cells: TCellCTList := aRow.C;
  // before anything moves: the cells left of the added columns are found where the row has them now
  var fresh: TArray<TCellCT> := nil;
  var asked: integer := 0;
  var found: boolean := False;
  var source: integer := 0;
  for var added: TAddedColumn in aMap.Added do
  begin
    if added.Source <> asked then // the columns of one insert share it
    begin
      asked := added.Source;
      found := (asked > 0) and FindInRow(aRow, asked, source);
    end;
    if not found then
      Continue;
    var shown: cardinal := added.Shown;
    if aRow.CustomFormat then
      shown := aRow.S;
    if cells[source].S = shown then
      Continue;
    var cell: TCellCT := TCellCT.Create;
    cell.R := TUtility.CellName(aRow.R, added.Column);
    cell.S := cells[source].S;
    fresh := fresh + [cell];
  end;
  var index: integer := cells.Count;
  if aMap.First > 0 then
    FindInRow(aRow, aMap.First, index);
  for var i := cells.Count - 1 downto index do
  begin
    var column: integer := TUtility.ColumnOf(cells[i].R);
    var moved: integer := aMap.Moved(column);
    if moved = column then
      Continue;
    Result := True;
    if moved = 0 then
      cells.Delete(i)
    else
      cells[i].R := TUtility.CellName(aRow.R, moved);
  end;
  for var cell: TCellCT in fresh do
  begin
    FindInRow(aRow, TUtility.ColumnOf(cell.R), index);
    cells.Insert(index, cell);
    Result := True;
  end;
  if not Result and not aTouched or not aRow.Present[@aRow.Spans] then
    Exit;
  if cells.Count = 0 then
    aRow.Clear(@aRow.Spans)
  else
    aRow.Spans := Format('%d:%d', [TUtility.ColumnOf(cells[0].R), TUtility.ColumnOf(cells[cells.Count - 1].R)]);
end;

// the shared strings of the row's cells in aLeft..aRight
function StringsIn(aRow: TRowCT; aLeft, aRight: integer): integer;
begin
  Result := 0;
  var cells: TCellCTList := aRow.C;
  var index: integer;
  FindInRow(aRow, aLeft, index);
  while (index < cells.Count) and (TUtility.ColumnOf(cells[index].R) <= aRight) do
  begin
    if (cells[index].T = stctS) and cells[index].Present[@cells[index].V] then
      Inc(Result);
    Inc(index);
  end;
end;

{ the walks }

function TGridRowCells.GetEnumerator: TGridRowCells;
begin
  Result := Self;
end;

function TGridRowCells.MoveNext: boolean;
begin
  if fRow = nil then
    Exit(False);
  var cells: TCellCTList := fRow.C;
  if fCurrent.Cell <> nil then
    if (fIndex < cells.Count) and (cells[fIndex] = fCurrent.Cell) then
      Inc(fIndex)
    else // removed
      FindInRow(fRow, fCurrent.Column + 1, fIndex);
  if fIndex >= cells.Count then
    Exit(False);
  fCurrent.Cell := cells[fIndex];
  fCurrent.Column := TUtility.ColumnOf(fCurrent.Cell.R);
  Result := fCurrent.Column <= fRight;
end;

function TGridRow.Cells(aLeft, aRight: integer): TGridRowCells;
begin
  Result.fRow := Row;
  Result.fRight := aRight;
  Result.fCurrent.Row := Number;
  Result.fCurrent.Cell := nil;
  Result.fIndex := 0;
  if aLeft > 1 then
    FindInRow(Row, aLeft, Result.fIndex);
end;

function TGridRows.GetEnumerator: TGridRows;
begin
  Result := Self;
end;

function TGridRows.MoveNext: boolean;
begin
  if fCurrent.Row <> nil then
    if (fIndex < fRows.Count) and not fRows.fList.IsUnread(fIndex) and (fRows.fList[fIndex] = fCurrent.Row) then
      Inc(fIndex)
    else // deleted
      fRows.Find(fCurrent.Number + 1, fIndex);
  while fIndex < fRows.Count do
  begin
    var number: integer := fRows.Number(fIndex);
    if number > fBottom then
      Exit(False);
    if fRows.Wanted(fIndex, Self) then
    begin
      fCurrent.Number := number;
      fCurrent.Row := fRows.Read(fIndex);
      Exit(True);
    end;
    Inc(fIndex);
  end;
  Result := False;
end;

function TGridCells.GetEnumerator: TGridCells;
begin
  Result := Self;
end;

function TGridCells.MoveNext: boolean;
begin
  Result := fCells.MoveNext;
  while not Result and fRows.MoveNext do
  begin
    fCells := fRows.fCurrent.Cells(fRows.fLeft, fRows.fRight);
    Result := fCells.MoveNext;
  end;
end;

{ TXlsxRows }

function TXlsxRows.Walk(aWalk: TGridWalk; aTop, aBottom: integer): TGridRows;
begin
  Result.fRows := Self;
  Result.fWalk := aWalk;
  Result.fBottom := aBottom;
  Result.fLeft := 1;
  Result.fRight := TUtility.cMaxColumn;
  Result.fCurrent.Row := nil;
  Result.fIndex := 0;
  if aTop > 1 then
    Find(aTop, Result.fIndex);
end;

function TXlsxRows.Wanted(aIndex: integer; const aWalk: TGridRows): boolean;
begin
  Result := True;
  var shape: TRowShape;
  case aWalk.fWalk of
    gwCells:
      Result := not Unread(aIndex, shape) or (shape.Last >= aWalk.fLeft) and (shape.First <= aWalk.fRight);
    gwFormulas:
      Result := MayHoldFormula(aIndex);
    gwNamingCells:
      Result := MayHoldFormula(aIndex) and not NoCell(aIndex);
    gwAreas:
      Result := MayHoldArea(aIndex);
  end;
end;

function TXlsxRows.Rows(aTop, aBottom: integer): TGridRows;
begin
  Result := Walk(gwRows, aTop, aBottom);
end;

function TXlsxRows.Cells(const aArea: TArea): TGridCells;
begin
  Result.fRows := Walk(gwCells, aArea.Top, aArea.Bottom);
  Result.fRows.fLeft := aArea.Left;
  Result.fRows.fRight := aArea.Right;
  Result.fCells.fRow := nil;
end;

function TXlsxRows.FormulaRows(aNamingCells: boolean): TGridRows;
begin
  if aNamingCells then
    Result := Walk(gwNamingCells, 1, MaxInt)
  else
    Result := Walk(gwFormulas, 1, MaxInt);
end;

function TXlsxRows.AreaRows: TGridRows;
begin
  Result := Walk(gwAreas, 1, MaxInt);
end;

function TXlsxRows.RowAt(aRow: integer): TRowCT;
begin
  var index: integer;
  if Find(aRow, index) then
    Result := Read(index)
  else
    Result := nil;
end;

function TXlsxRows.CellAt(aRow, aColumn: integer): TCellCT;
begin
  var row: TRowCT := RowAt(aRow);
  var index: integer;
  if (row <> nil) and FindInRow(row, aColumn, index) then
    Result := row.C[index]
  else
    Result := nil;
end;

function TXlsxRows.Now(const aCell: TGridCell): TGridCell;
begin
  Result := aCell;
  var place: TArea;
  if not fHandedOut or not TArea.TryParse(aCell.Cell.R, place) then
    Exit;
  Result.Row := place.Top;
  Result.Column := place.Left;
end;

function TXlsxRows.RowsFor(aTop, aBottom: integer): TArray<TGridRow>;
begin
  SetLength(Result, aBottom - aTop + 1);
  var index: integer;
  Find(aTop, index);
  for var number: integer := aTop to aBottom do
  begin
    Result[number - aTop].Number := number;
    if (index < Count) and (Self.Number(index) = number) then
      Result[number - aTop].Row := Read(index)
    else
      Result[number - aTop].Row := Insert(index, number);
    Inc(index);
  end;
end;

// the row's spans (optional, a hint for readers) cover the new cell
procedure WidenSpans(aRow: TRowCT; aColumn: integer);
begin
  if aRow.Spans = '' then
    Exit;
  var first: integer := MaxInt;
  var last: integer := 0;
  for var span: string in string(aRow.Spans).Split([' ']) do
  begin
    var ends: TArray<string> := span.Split([':']);
    if Length(ends) = 2 then
    begin
      first := Min(first, StrToIntDef(ends[0], first));
      last := Max(last, StrToIntDef(ends[1], last));
    end;
  end;
  if (aColumn < first) or (aColumn > last) then
    aRow.Spans := Format('%d:%d', [Min(first, aColumn), Max(last, aColumn)]);
end;

function TXlsxRows.CellFor(aRow, aColumn: integer; aStyle: cardinal; out aMade: boolean): TCellCT;
begin
  var row: TRowCT;
  var index: integer;
  if Find(aRow, index) then
    row := Read(index)
  else
    row := Insert(index, aRow);
  aMade := not FindInRow(row, aColumn, index);
  if not aMade then
    Exit(row.C[index]);
  Result := TCellCT.Create;
  Result.R := TUtility.CellName(aRow, aColumn);
  Result.S := aStyle;
  row.C.Insert(index, Result);
  WidenSpans(row, aColumn);
end;

procedure TXlsxRows.DeleteRow(aRow: integer);
begin
  var index: integer;
  if Find(aRow, index) then
    Delete(index);
end;

function TXlsxRows.TakeCells(const aArea: TArea): TArray<TGridCell>;
begin
  Result := nil;
  for var row: TGridRow in Rows(aArea.Top, aArea.Bottom) do
    for var at: TGridCell in row.Cells(aArea.Left, aArea.Right) do
    begin
      row.Row.C.Extract(at.Cell);
      Result := Result + [at];
    end;
end;

procedure TXlsxRows.PutCell(aRow, aColumn: integer; aCell: TCellCT);
begin
  var row: TRowCT := RowsFor(aRow, aRow)[0].Row;
  row.Clear(@row.Spans); // a hint for readers, no longer true
  aCell.R := TUtility.CellName(aRow, aColumn);
  var index: integer;
  FindInRow(row, aColumn, index);
  row.C.Insert(index, aCell);
  if aCell.IsPresent('F') then
    FormulaAdded(aRow);
end;

function TXlsxRows.UsedArea: TArea;
begin
  Result := Default(TArea);
  for var index: integer := 0 to Count - 1 do
  begin
    var first, last: integer;
    Ends(index, first, last);
    if last = 0 then
      Continue;
    var row: integer := Number(index);
    if Result.Bottom = 0 then
      Result := TArea.Make(row, first, row, last)
    else
      Result := TArea.Make(Min(Result.Top, row), Min(Result.Left, first), Max(Result.Bottom, row), Max(Result.Right, last));
  end;
end;

procedure TXlsxRows.Attach(aSheet: TWorksheetE);
begin
  fPlace.Text := nil;
  if aSheet = fSheet then
    Exit;
  fSheet := aSheet;
  fList := aSheet.SheetData.Row;
  fHint := 0;
  fLooks := nil;
  fStaleFrom := cNone;
  fTextStale := cNone;
  fHandedOut := False;
  fKept := False;
  fColumns.Clear;
  fFit := False;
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
    entries[index].MayHoldArea := HasArea(row);
  end;
  if fHandedOut then
    Exit;
  fEntries := entries;
  fCount := Length(entries);
  fKept := True;
end;

procedure TXlsxRows.HandOut;
begin
  fPlace.Text := nil;
  SettleRead;
  for var index: integer := 0 to fCount - 1 do
    if (index >= fTextStale) or Late(index) then
      Read(index);
  fTextStale := cNone;
  fColumns.Clear;
  fFit := False;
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
    Result := NumberOf(Read(aIndex));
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
  var cells: TCellCTList := Read(aIndex).C;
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

function TXlsxRows.MayHoldArea(aIndex: integer): boolean;
begin
  if fKept then
    Exit(fEntries[aIndex].MayHoldFormula and fEntries[aIndex].MayHoldArea);
  var shape: TRowShape;
  Result := not Unread(aIndex, shape) or shape.MayHoldArea;
end;

function TXlsxRows.NoCell(aIndex: integer): boolean;
begin
  Result := fKept and fEntries[aIndex].NoCell;
end;

procedure TXlsxRows.FoundNoCell(aRow: integer);
begin
  var index: integer;
  if fKept and Find(aRow, index) then
    fEntries[index].NoCell := True;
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

function TXlsxRows.Look(aIndex: integer; out aText: PChar; out aSize: integer): boolean;
begin
  Result := Text(aIndex, aText, aSize);
  if not Result then
    Exit;
  if aIndex >= Length(fLooks) then
    SetLength(fLooks, Count);
  Result := fLooks[aIndex] < cMaxLooks;
  if Result then
    Inc(fLooks[aIndex]);
end;

function TXlsxRows.Read(aIndex: integer): TRowCT;
begin
  if not Waits(aIndex) then
    Exit(fList[aIndex]);
  // taken before the row is read: a handler called in there may hand the objects out
  var entry: TRowShape := fEntries[aIndex];
  var stale: boolean := aIndex >= fTextStale;
  var columns: TColumnMap := fColumns;
  var fit: boolean := fFit;
  Result := fList[aIndex];
  if stale and (NumberOf(Result) <> entry.Number) then
  begin
    Result.R := entry.Number;
    SetAddresses(Result);
  end;
  if entry.Moved then
    MoveCells(Result, columns, True);
  if fit and Result.Present[@Result.Ht] and not Result.CustomHeight then
    Result.Clear(@Result.Ht);
end;

function TXlsxRows.Waits(aIndex: integer): boolean;
begin
  Result := fKept and fList.IsUnread(aIndex);
end;

function TXlsxRows.Late(aIndex: integer): boolean;
begin
  Result := Waits(aIndex) and (fEntries[aIndex].Moved or fFit and fEntries[aIndex].Height);
end;

procedure TXlsxRows.FitHeights;
begin
  fFit := fKept;
  for var index: integer := 0 to Count - 1 do
  begin
    if Waits(index) or not MayHoldHeight(index) then
      Continue;
    var row: TRowCT := Read(index);
    if row.Present[@row.Ht] and not row.CustomHeight then
      row.Clear(@row.Ht);
  end;
end;

function TXlsxRows.TextColumn(aIndex, aColumn: integer): integer;
begin
  Result := aColumn;
  if (aColumn >= 1) and (aColumn <= TUtility.cMaxColumn) and Waits(aIndex) and fEntries[aIndex].Moved then
    Result := fColumns.Was(aColumn);
end;

function TXlsxRows.Shifted(aIndex, aFirst, aDelta: integer; aShown: cardinal; var aEntry: TRowShape; out aReleased: integer): boolean;
begin
  Result := False;
  aReleased := 0;
  var last: integer := aFirst - aDelta - 1;
  if (aDelta > 0) and (aEntry.Last + aDelta > TUtility.cMaxColumn) then
    Exit;
  if (aDelta > 0) and (aEntry.Last >= aFirst) or (aDelta < 0) and (aEntry.First > last) then
  begin
    if aEntry.First >= aFirst then
      aEntry.First := aEntry.First + aDelta;
    aEntry.Last := aEntry.Last + aDelta;
    aEntry.Moved := True;
    Exit(True);
  end;
  var text: PChar;
  var size: integer;
  var walk: TMovedPeek;
  if not fList.UnreadText(aIndex, text, size) or not walk.Start(text, size, fColumns) then
    Exit;
  var cell, final: TPeekCell;
  var added, finalAdded: boolean;
  var left: integer := 0;
  var right: integer := 0;
  finalAdded := False;
  final := Default(TPeekCell);
  var state: TPeeked := walk.Next(cell, added);
  while state = pkCell do
  begin
    final := cell;
    finalAdded := added;
    var column: integer := cell.Column;
    if (aDelta < 0) and (column >= aFirst) and (column <= last) then
    begin
      if not added and (cell.Kind = stctS) and (cell.ValueSize >= 0) then
        Inc(aReleased);
    end
    else
    begin
      if column > last then
        Inc(column, aDelta);
      if left = 0 then
        left := column;
      right := column;
    end;
    state := walk.Next(cell, added);
  end;
  if state <> pkEnd then
    Exit;
  Result := True;
  if aDelta < 0 then
  begin
    aEntry.First := left;
    aEntry.Last := right;
    aEntry.Moved := True;
  end
  // a column inserted right of the row's last cell: it has a cell there when that one's style is not shown anyway
  else if (final.Column > 0) and (final.Column = aFirst - 1) and (finalAdded or (final.Style <> walk.Shown(aShown))) then
  begin
    aEntry.Last := aFirst + aDelta - 1;
    aEntry.Moved := True;
  end;
end;

procedure TXlsxRows.ColumnsMoved(aFirst, aDelta: integer; aShown: cardinal; out aReleased: integer);
begin
  aReleased := 0;
  if not fKept then
    Exit;
  if (aDelta > 0) and not fColumns.CanInsert(aFirst, aShown) then
  begin
    for var index: integer := 0 to fCount - 1 do
      if Waits(index) and fEntries[index].Moved then
        Read(index);
    fColumns.Clear;
  end;
  if not fKept then
    Exit;
  // every row that has to be read is read before the first entry changes: the user's OnIssue may raise
  var entries: TArray<TRowShape> := Copy(fEntries, 0, fCount);
  for var index: integer := 0 to fCount - 1 do
  begin
    var entry: TRowShape := entries[index];
    if not fList.IsUnread(index) or (entry.Last < aFirst - Ord(aDelta > 0)) then
      Continue;
    var released: integer;
    if entry.MayHoldFormula or not Shifted(index, aFirst, aDelta, aShown, entry, released) then
    begin
      Read(index);
      Continue;
    end;
    entries[index] := entry;
    Inc(aReleased, released);
  end;
  if not fKept then // a handler took the objects as a row was read: the rows themselves are moved
  begin
    aReleased := 0;
    Exit;
  end;
  fEntries := entries;
  if aDelta < 0 then
    fColumns.Delete(aFirst, aFirst - aDelta - 1)
  else
    fColumns.Insert(aFirst, aDelta, aShown);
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
  if (aIndex <= fStaleFrom) and (fStaleFrom <> cNone) then
    Inc(fStaleFrom, aCount);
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

procedure TXlsxRows.InsertRows(aNumber: integer; const aRows: TArray<TRowCT>);
begin
  var at: integer;
  Find(aNumber, at);
  for var index: integer := High(aRows) downto 0 do
    fList.Insert(at, aRows[index]);
  if not fKept then
    Exit;
  OpenEntries(at, Length(aRows));
  for var index: integer := 0 to High(aRows) do
  begin
    fEntries[at + index].Number := NumberOf(aRows[index]);
    fEntries[at + index].MayHoldFormula := HasFormula(aRows[index]);
    fEntries[at + index].MayHoldArea := HasArea(aRows[index]);
  end;
end;

procedure TXlsxRows.Delete(aIndex: integer);
begin
  fList.Delete(aIndex);
  if not fKept then
    Exit;
  Dec(fCount);
  if (aIndex < fStaleFrom) and (fStaleFrom <> cNone) then
    Dec(fStaleFrom);
  if (aIndex < fTextStale) and (fTextStale <> cNone) then
    Dec(fTextStale);
  if aIndex < fCount then
    Move(fEntries[aIndex + 1], fEntries[aIndex], (fCount - aIndex) * SizeOf(TRowShape));
end;

procedure TXlsxRows.Shift(aFrom, aDelta: integer);
begin
  if not fKept then
  begin
    // all read before the first changes: the user's OnIssue may raise, or take the objects
    for var index: integer := aFrom to Count - 1 do
      fList[index];
    for var index: integer := aFrom to Count - 1 do
    begin
      var moved: TRowCT := fList[index];
      moved.R := integer(moved.R) + aDelta;
      SetAddresses(moved);
    end;
    Exit;
  end;
  // an unread row stays so: its entry tells the number, its text gets it as it is written or read
  for var index: integer := aFrom to fCount - 1 do
  begin
    Inc(fEntries[index].Number, aDelta);
    if fList.IsUnread(index) then
      fTextStale := Min(fTextStale, index)
    else
      fList[index].R := fEntries[index].Number;
  end;
  fStaleFrom := Min(fStaleFrom, aFrom);
end;

function TXlsxRows.MoveRows(aFirst, aDelta: integer): integer;
begin
  Result := 0;
  var first, last: integer;
  if aDelta < 0 then
  begin
    Span(aFirst, aFirst - aDelta - 1, first, last);
    for var index: integer := first to last do
      Inc(Result, StringsIn(Read(index), 1, TUtility.cMaxColumn));
    for var index: integer := last downto first do
      Delete(index);
  end
  else
  begin
    Find(aFirst, first);
    for var index: integer := Count - 1 downto first do
      if Number(index) + aDelta > TUtility.cMaxRow then // only formats there: the caller has looked
        Delete(index);
  end;
  Shift(first, aDelta);
end;

function TXlsxRows.MoveColumns(aFirst, aDelta: integer): integer;
var
  map: TColumnMap;
begin
  MoveColumnEntries(aFirst, aDelta);
  ColumnsMoved(aFirst, aDelta, ColumnStyle(aFirst), Result);
  var last: integer := aFirst - aDelta - 1;
  map.Clear;
  if aDelta < 0 then
    map.Delete(aFirst, last)
  else
    map.Insert(aFirst, aDelta, ColumnStyle(aFirst));
  for var index: integer := 0 to Count - 1 do
  begin
    if Waits(index) then
      Continue;
    var leftmost, rightmost: integer;
    Ends(index, leftmost, rightmost);
    if rightmost < aFirst - Ord(aDelta > 0) then // a column inserted takes the format left of it
      Continue;
    var row: TRowCT := Read(index);
    if aDelta < 0 then
      Inc(Result, StringsIn(row, aFirst, last));
    MoveCells(row, map);
  end;
end;

procedure TXlsxRows.MoveColumnEntries(aFirst, aDelta: integer);
begin
  if fSheet.Cols.Count = 0 then
    Exit;
  var columns: TColCTList := SortedColumns;
  var last: integer := aFirst - aDelta - 1;
  SplitColumns(columns, aFirst);
  if aDelta < 0 then
  begin
    if last < TUtility.cMaxColumn then
      SplitColumns(columns, last + 1);
    for var i := columns.Count - 1 downto 0 do
      if (integer(columns[i].Min) >= aFirst) and (integer(columns[i].Max) <= last) then
        columns.Delete(i)
      else if integer(columns[i].Min) > last then
      begin
        columns[i].Min := integer(columns[i].Min) + aDelta;
        columns[i].Max := integer(columns[i].Max) + aDelta;
      end;
  end
  else
  begin
    var source: integer := -1;
    for var i := columns.Count - 1 downto 0 do
      if integer(columns[i].Min) >= aFirst then
      begin
        if integer(columns[i].Min) + aDelta > TUtility.cMaxColumn then
          columns.Delete(i)
        else
        begin
          columns[i].Min := integer(columns[i].Min) + aDelta;
          columns[i].Max := Min(integer(columns[i].Max) + aDelta, TUtility.cMaxColumn);
        end;
      end
      else if integer(columns[i].Max) = aFirst - 1 then
        source := i;
    if source >= 0 then
      if not columns[source].Hidden and (columns[source].Width > 0) then
        columns[source].Max := integer(columns[source].Max) + aDelta
      else
      begin
        var copy: TColCT := columns[source].Clone<TColCT>;
        copy.Min := aFirst;
        copy.Max := aFirst + aDelta - 1;
        copy.Clear(@copy.Hidden);
        copy.Clear(@copy.Collapsed);
        if copy.Width = 0 then
        begin
          copy.Clear(@copy.Width);
          copy.Clear(@copy.CustomWidth);
        end;
        if copy.Present[@copy.Width] or (copy.Style <> 0) then
          columns.Insert(source + 1, copy)
        else
          copy.Free;
      end;
  end;
  if columns.Count = 0 then
    fSheet.Cols.Clear;
end;

procedure TXlsxRows.SettleRead;
begin
  if fStaleFrom = cNone then
    Exit;
  for var index: integer := fStaleFrom to fCount - 1 do
    if not fList.IsUnread(index) then
      SetAddresses(fList[index]);
  fStaleFrom := cNone;
end;

procedure TXlsxRows.Saving;
begin
  SettleRead;
  // a late row that WriteRow could not give is read before anything is written
  if fColumns.Any or fFit then
    for var index: integer := 0 to fCount - 1 do
    begin
      var text: PChar;
      var size: integer;
      if Late(index) and not (fList.UnreadText(index, text, size) and
        Rewritten(text, size, fEntries[index], fColumns, fFit, True, fBuffer, size)) then
        Read(index);
    end;
  fAsked := (fSheet <> nil) and ((fTextStale <> cNone) or fColumns.Any or fFit);
  if fAsked then
    fSheet.XmlOnWriteUnread := WriteRow;
end;

procedure TXlsxRows.Saved;
begin
  if fAsked then
    fSheet.XmlOnWriteUnread := nil;
  fAsked := False;
  fBuffer := '';
end;

procedure TXlsxRows.WriteRow(aList: TObject; aIndex: integer; var aText: PChar; var aLength: integer);
begin
  var size: integer;
  if aList <> fList then
    Exit;
  if Late(aIndex) then
  begin
    if not Rewritten(aText, aLength, fEntries[aIndex], fColumns, fFit, False, fBuffer, size) then
      raise EInvalidOpException.CreateFmt('Row %d cannot be written', [fEntries[aIndex].Number]);
  end
  else if (aIndex < fTextStale) or not Renumbered(aText, aLength, fEntries[aIndex].Number, fBuffer, size) then
    Exit;
  aText := PChar(Pointer(fBuffer));
  aLength := size;
end;

function TXlsxRows.Peek(aRow, aColumn: integer; out aCell: TPeekCell; out aObject: TCellCT): TPeeked;
begin
  aObject := nil;
  var text: PChar;
  var size: integer;
  var index: integer := fPlace.Index;
  var kept: boolean := (fPlace.Text <> nil) and (index < Count) and (Number(index) = aRow) and
    Self.Text(index, text, size) and (text = fPlace.Text);
  if not kept and not Find(aRow, index) then
    Exit(pkEnd);
  // the text is in the file's columns, whatever moved since
  var column: integer := TextColumn(index, aColumn);
  Result := pkUnknown;
  if column >= 0 then
  begin
    if not kept or fPlace.Passed(column) then
    begin
      // a row read already leaves the place kept: an array's cells ask its first one in between
      kept := Look(index, text, size);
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
  var row: TRowCT := Read(index);
  if FindInRow(row, aColumn, cellIndex) then
    aObject := row.C[cellIndex];
end;

function TXlsxRows.RowFormat(aRow: integer; out aStyle: cardinal): boolean;
begin
  var index, size: integer;
  if not Find(aRow, index) then
    Exit(False);
  var text: PChar;
  if Self.Text(index, text, size) and RowStyle(text, size, Result, aStyle) then
    Exit;
  Result := Read(index).CustomFormat;
  aStyle := Read(index).S;
end;

function TXlsxRows.ColumnEntry(aColumn: integer): TColCT;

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
  for var columns: TColsCT in fSheet.Cols do
  begin
    Result := Found(columns.Col, fColumnAt, fColumnAt + 1); // columns are mostly asked for in order
    if Result = nil then
      Result := Found(columns.Col, 0, MaxInt);
    if Result <> nil then
      Exit;
  end;
end;

function TXlsxRows.ColumnStyle(aColumn: integer): cardinal;
begin
  var column: TColCT := ColumnEntry(aColumn);
  if column = nil then
    Result := 0
  else
    Result := column.Style;
end;

function TXlsxRows.SortedColumns: TColCTList;
begin
  if fSheet.Cols.Count = 0 then
    fSheet.Cols.Add(TColsCT.Create);
  Result := fSheet.Cols[0].Col;
  while fSheet.Cols.Count > 1 do
  begin
    var other: TColCTList := fSheet.Cols[1].Col;
    while other.Count > 0 do
      Result.Add(other.Extract(other[0]));
    fSheet.Cols.Delete(1);
  end;
  Result.Sort(TComparer<TColCT>.Construct(
    function(const aLeftColumn, aRightColumn: TColCT): integer
    begin
      Result := CompareValue(int64(aLeftColumn.Min), int64(aRightColumn.Min));
    end));
end;

function TXlsxRows.UnreadCount: integer;
begin
  Result := 0;
  for var index: integer := 0 to Count - 1 do
    if fList.IsUnread(index) then
      Inc(Result);
end;

function TXlsxRows.NoCellCount: integer;
begin
  Result := 0;
  for var index: integer := 0 to Count - 1 do
    if NoCell(index) then
      Inc(Result);
end;

procedure TXlsxRows.FormulaAdded(aRow: integer; aArea: boolean = False);
begin
  var index: integer;
  if not fKept or not Find(aRow, index) then
    Exit;
  fEntries[index].MayHoldFormula := True;
  fEntries[index].MayHoldArea := fEntries[index].MayHoldArea or aArea;
  fEntries[index].NoCell := False;
end;

function TXlsxRows.Fault(aSettled: boolean): string;
begin
  Result := '';
  if not fKept then
    Exit;
  if aSettled and (fStaleFrom <> cNone) then
    Exit(Format('the addresses from the row at %d on are not put right', [fStaleFrom]));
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
      var count: integer;
      if (index >= fTextStale) and Renumbered(source, size, entry.Number, fBuffer, count) then
      begin
        source := PChar(Pointer(fBuffer));
        size := count;
      end;
      if not RowNumbered(source, size, shape) or (shape.Number <> entry.Number) or (shape.Height <> entry.Height) or
        (shape.MayHoldArea <> entry.MayHoldArea) or
        shape.MayHoldFormula and not entry.MayHoldFormula or entry.NoCell then
        Exit(Format('the unread row at %d is not as its entry tells (row %d)', [index, entry.Number]));
      var walk: TMovedPeek;
      var cell: TPeekCell;
      var added: boolean;
      var changed: boolean := False;
      var state: TPeeked := pkUnknown;
      var left: integer := 0;
      var right: integer := 0;
      if walk.Start(source, size, fColumns) then
      begin
        state := walk.Next(cell, added);
        while state = pkCell do
        begin
          changed := changed or added or (cell.Column <> walk.Source);
          if left = 0 then
            left := cell.Column;
          right := cell.Column;
          state := walk.Next(cell, added);
        end;
      end;
      if state <> pkEnd then
      begin
        left := shape.First;
        right := shape.Last;
      end;
      if (state = pkEnd) or not entry.Moved then
        if (left <> entry.First) or (right <> entry.Last) or (state = pkEnd) and changed and not entry.Moved then
          Exit(Format('the unread row at %d has other cells than its entry tells (row %d)', [index, entry.Number]));
      Continue;
    end;
    var there: TRowCT := Read(index);
    if NumberOf(there) <> entry.Number then
      Exit(Format('the row at %d is %d, its entry''s number %d', [index, NumberOf(there), entry.Number]));
    if HasFormula(there) and not entry.MayHoldFormula then
      Exit(Format('row %d holds a formula, its entry none', [entry.Number]));
    if HasArea(there) and not entry.MayHoldArea then
      Exit(Format('row %d holds an array or shared formula, its entry none', [entry.Number]));
    if entry.NoCell and NamesCell(there) then
      Exit(Format('row %d holds a formula that names a cell, its entry none', [entry.Number]));
    for var cell: TCellCT in there.C do
      if (index < fStaleFrom) and not SameText(cell.R, TUtility.CellName(entry.Number, TUtility.ColumnOf(cell.R))) then
        Exit(Format('the cell %s is in row %d', [cell.R, entry.Number]));
  end;
end;

end.
