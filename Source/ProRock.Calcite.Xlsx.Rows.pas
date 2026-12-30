unit ProRock.Calcite.Xlsx.Rows;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.Generics.Collections, ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Calcite.Utility, ProRock.Calcite.Shift,
  ProRock.Calcite.Formulas, ProRock.Calcite.Xlsx.RawText, ProRock.Calcite.Xlsx.SharedFormulas;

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

  // the rows a walk gives, the others passed by: with a cell in its columns; read ones that may hold a formula, one naming a cell; an area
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
    // over all entries, told by Fill and FormulaAdded; once True it stays
    fAnyFormula, fAnyArea: boolean;
    // False: the rows themselves answer - the objects are handed out, or Fill did not end (the user's OnIssue may raise)
    fKept, fHandedOut: boolean;
    // from this row on a read row's cells may tell the row before a Shift (the column is right), until a save; cNone: nowhere
    fStaleFrom: integer;
    // the row written last, renumbered; fAsked: the sheet asks WriteRow
    fBuffer, fFormulaBuffer: string;
    fAsked: boolean;
    // where the last search ended
    fHint: integer;
    // by index, how often Look let the row's text be walked; not moved with the rows: it decides the speed only
    fLooks: TArray<byte>;
    // every move since the file, the tables' new rows too; kept up when the objects are handed out: formulas anywhere name them
    fLines: TSheetMap;
    // its columns: an unread row gets their moves as it is read or written
    fColumns: TColumnMoves;
    // its rows: an unread row's entry has the file's number, a read one's the number now
    fBands: TBandMap;
    // an unread row drops its automatic height as it is read or written
    fFit: boolean;
    // the workbook's, borrowed
    fFormulas: TWaitingFormulas;
    // LookAtFormulas was here: a row still unread has formulas that may wait
    fLooked: boolean;
    fShared: TSharedFormulas;
    fLoose: TLooseReferences;
    // a row read since the file took a formula that changed: no waiting text tells of it any more
    fSettled: boolean;
    // where the waiting formulas' ranges end at most, on any sheet, in the file's numbers
    fLastRow, fLastColumn: integer;
    // the rows read since a change listed the formulas, theirs without it
    fBehind: TList<TRowCT>;
    // the change that listed them (TWaitingFormulas.Change)
    fListedFor: integer;
    // where the last look at a row's text stopped; dropped with the objects: another text may stand at the same address
    fPlace: TPeekPlace;
    // where ColumnEntry found the last one
    fColumnAt: integer;
    // aAll: every row is read
    procedure Fill(aAll: boolean = False);
    procedure OpenEntries(aIndex, aCount: integer);
    // the row's object, made with the number it has now
    function Read(aIndex: integer): TRowCT;
    procedure SettleRead;
    procedure WriteRow(aList: TObject; aIndex: integer; var aText: PChar; var aLength: integer);
    function GetCount: integer;
    // the index of row aRow, or where it goes
    function Find(aRow: integer; out aIndex: integer): boolean;
    // the rows of aTop..aBottom: for var i := first to last do
    procedure Span(aTop, aBottom: integer; out aFirst, aLast: integer);
    function Number(aIndex: integer): integer;
    // the entry with the number now
    function Entry(aIndex: integer): TRowShape;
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
    // a waiting row that may hold a formula, as the file has it
    function FormulaWaits(aIndex: integer): boolean;
    // a change has listed this sheet's formulas and moved no line yet: a row read now is behind it
    function Listed: boolean;
    // every formula of a waiting row is one that may; aShared: it has a shared one, which the row does not tell of
    function MayWaitOn(aIndex: integer; out aShared: boolean): boolean;
    // the row's shared formulas for the look
    procedure AddShared(aIndex: integer);
    function HoldsShared(aIndex: integer): boolean;
    function StoredNow(const aText: string): string;
    procedure SettleFormulas(aRow: TRowCT);
    // aLines' change into the sheet's own
    procedure TakeLines(aLines: TSheetMap);
    // a waiting row's text is not what is written: WriteRow gives that, Read makes the row so
    function Late(aIndex: integer): boolean;
    // an unread row its entry answers for: column moves and new heights reach it as it is read
    function Waits(aIndex: integer): boolean;
    // a waiting row whose text is not in the columns as they stand now
    function Moved(aIndex: integer): boolean;
    // the column in an unread row's text that stands at aColumn; 0: none, -1: the row's objects answer
    function TextColumn(aIndex, aColumn: integer): integer;
    // an unread row's text; False: the row is read already
    function Text(aIndex: integer; out aText: PChar; out aSize: integer): boolean;
    // Text, to walk it from its start; False too for a row walked often: its objects are faster then
    function Look(aIndex: integer; out aText: PChar; out aSize: integer): boolean;
    // the rows from aIndex on are aDelta further; their cells' addresses wait: take a cell's row from Number
    procedure Shift(aIndex, aDelta: integer);
    // whole columns moved, the waiting rows' part, before the <col> entries': their deleted cells with a shared string
    function ColumnsMoved(aFirst, aDelta: integer): integer;
    procedure MoveColumnEntries(aFirst, aDelta: integer);
    function NewRow(const aChange: TSheetChange; aAbove, aBelow: TRowCT; aNumber: integer): TRowCT;
    // the rows moved, aChange's new ones where none stand
    procedure InsertRows(const aChange: TSheetChange);
    function MayHoldHeight(aIndex: integer): boolean;
    // a waiting row's entry after a column move; False: its text does not tell
    function Shifted(aIndex, aFirst, aDelta: integer; var aEntry: TRowShape; out aReleased: integer): boolean;
    property Count: integer read GetCount;
  public
    constructor Create(aFormulas: TWaitingFormulas);
    destructor Destroy; override;
    // the sheet's rows from now on, a missing r filled; the sheet it has already: only the place kept in a text is dropped
    procedure Attach(aSheet: TWorksheetE);
    // the user may change the objects at any time: the addresses are put right, the entries dropped for good
    procedure HandOut;

    // walks: for var at: TGridCell in rows.Cells(area) do
    function Rows(aTop: integer = 1; aBottom: integer = MaxInt): TGridRows;
    function Cells(const aArea: TArea): TGridCells;
    // the rows that may hold a formula, but those waiting (LookAtFormulas); aNamingCells: without those told by FoundNoCell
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
    // before the formulas are listed: the rows of those that cannot wait are read, the others stay as the file has them
    procedure LookAtFormulas;
    // the waiting ones of which aAsked wants one read, nil: all; TRAP: not the shared ones (SettleShared)
    procedure ReadFormulas(const aAsked: TFormulaTest = nil);
    // the same for those of which aMap, a table's own delete, takes a reference that is not the table's
    procedure ReadLosing(const aMap: TFormulaMap);
    // the end of the shared ones' wait: their rows read, their texts as they are now; False: none changed
    function SettleShared: boolean;
    property Shared: TSharedFormulas read fShared;
    // the last row (column) the waiting ones' ranges end at, in the file's numbers
    function LastNamed(aByRows: boolean): integer;
    // the formulas of the read rows are listed for a change: Behind gives the rows read before the lines move
    procedure FormulasListed;
    function Behind: TArray<TRowCT>;
    // a formula of a waiting row's text as it is now
    function FormulaNow(const aText: string): string;
    // one that waits, or did, is no longer as the file has it: the sheet must be written
    function FormulasChanged: boolean;
    // around a save: every cell's address right again, an unread row's text put right as it is written until Saved
    procedure Saving;
    procedure Saved;
    // a formula was put into a cell of the row; aArea: an array formula, a data table, a shared formula's first cell
    procedure FormulaAdded(aRow: integer; aArea: boolean = False);

    // aLines' change: whole rows inserted, as the one above, or deleted; the cells' shared strings that went with them
    function MoveRows(aLines: TSheetMap): integer;
    // the same for columns, their <col> entries too; an inserted one takes the format of the one left of it
    function MoveColumns(aLines: TSheetMap): integer;
    // before a <col> entry gets another style: the cells of added columns are made by the one they have now
    procedure ReadMoved;
    // the automatic heights dropped: Excel fits them on open
    procedure FitHeights;

    // the cell from an unread row's text, the row left unread; pkUnknown: aObject is the answer, the row read (nil: no cell)
    function Peek(aRow, aColumn: integer; out aCell: TPeekCell; out aObject: TCellCT): TPeeked;
    // the row's own format; False: it has none
    function RowFormat(aRow: integer; out aStyle: cardinal): boolean;
    // the column's <col>, nil when it has none
    function ColumnEntry(aColumn: integer): TColCT;
    function ColumnStyle(aColumn: integer): cardinal;
    // the cell's style, or the one a new cell takes there, as in Excel: a formatted row's, else its column's
    function StyleAt(aRow, aColumn: integer): cardinal;
    // the <col> entries in one <cols> sorted, as Excel writes them (a <cols> added when there is none)
    function SortedColumns: TColCTList;

    // False: no row has a formula (of AreaRows' kinds), nothing to walk for; True: look
    function AnyFormula: boolean;
    function AnyArea: boolean;

    // for the tests: how many rows have no objects yet
    function UnreadCount: integer;
    // for the tests: how many are told by FoundNoCell
    function NoCellCount: integer;
    // for the tests: where the entries and the rows differ, '' when nowhere; aSettled: no address may wait
    function Fault(aSettled: boolean): string;

    property HandedOut: boolean read fHandedOut;
    // where the file's rows and columns stand now, borrowed
    property Lines: TSheetMap read fLines;
  end;

// the <col> entry across aAt split there: ...aAt-1 and aAt...
procedure SplitColumns(aColumns: TColCTList; aAt: cardinal);
// the row's cells where aColumns puts them; False: none changed; aTouched: spans is rewritten even so
function MoveCells(aRow: TRowCT; const aColumns: TColumnMoves; aTouched: boolean = False): boolean;

implementation

uses System.SysUtils, System.Math, System.Types, System.Generics.Defaults, ProRock.Calcite.Xlsx;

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

function MoveCells(aRow: TRowCT; const aColumns: TColumnMoves; aTouched: boolean): boolean;
begin
  Result := False;
  var moves: TCellMoves;
  moves.Start(aColumns, aRow.CustomFormat, aRow.S);
  var cells: TCellCTList := aRow.C;
  var index: integer;
  FindInRow(aRow, aColumns.Bands.Still, index);
  while index < cells.Count do
  begin
    var column: integer := TUtility.ColumnOf(cells[index].R);
    var stands: integer := moves.Take(column, cells[index].S);
    if stands = 0 then
      cells.Delete(index)
    else
    begin
      if stands <> column then
        cells[index].R := TUtility.CellName(aRow.R, stands);
      Inc(index);
    end;
    Result := Result or (stands <> column);
    stands := moves.Added;
    while stands > 0 do
    begin
      var cell: TCellCT := TCellCT.Create;
      cell.R := TUtility.CellName(aRow.R, stands);
      cell.S := moves.Style;
      cells.Insert(index, cell);
      Inc(index);
      Result := True;
      stands := moves.Added;
    end;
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
    if (fBottom < MaxInt) and (fRows.Number(fIndex) > fBottom) then
      Exit(False);
    if fRows.Wanted(fIndex, Self) then
    begin
      fCurrent.Number := fRows.Number(fIndex);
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
  if (aWalk in [gwFormulas, gwNamingCells]) and not AnyFormula or (aWalk = gwAreas) and not AnyArea then
    Result.fIndex := Count;
end;

function TXlsxRows.Wanted(aIndex: integer; const aWalk: TGridRows): boolean;
begin
  Result := True;
  var shape: TRowShape;
  case aWalk.fWalk of
    gwCells:
      Result := not Unread(aIndex, shape) or (shape.Last >= aWalk.fLeft) and (shape.First <= aWalk.fRight);
    gwFormulas:
      Result := MayHoldFormula(aIndex) and not Waits(aIndex);
    gwNamingCells:
      Result := MayHoldFormula(aIndex) and not Waits(aIndex) and not NoCell(aIndex);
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
  var top: integer := -1;
  var bottom: integer := -1;
  var left: integer := MaxInt;
  var right: integer := 0;
  for var index: integer := 0 to Count - 1 do
  begin
    var first, last: integer;
    Ends(index, first, last);
    if last = 0 then
      Continue;
    if top < 0 then
      top := index;
    bottom := index;
    left := Min(left, first);
    right := Max(right, last);
  end;
  if top >= 0 then
    Result := TArea.Make(Number(top), left, Number(bottom), right);
end;

constructor TXlsxRows.Create(aFormulas: TWaitingFormulas);
begin
  inherited Create;
  fFormulas := aFormulas;
  fBehind := TList<TRowCT>.Create;
  fListedFor := cNone;
  fLines := TSheetMap.Create;
  fLoose := TLooseReferences.Create;
  fColumns.Bands := fLines.Columns;
  fColumns.StyleOf := ColumnStyle;
  fBands := fLines.Rows;
  fShared := TSharedFormulas.Create(fLines, FormulaNow);
end;

destructor TXlsxRows.Destroy;
begin
  fShared.Free;
  fBehind.Free;
  fLoose.Free;
  fLines.Free;
  inherited;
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
  fHandedOut := False;
  fKept := False;
  fLines.Clear;
  fFit := False;
  fLooked := False;
  fLoose.Clear;
  fLastRow := 0;
  fLastColumn := 0;
  fShared.Clear;
  fSettled := False;
  fBehind.Clear;
  Fill;
end;

// r is optional (other writers leave it out): the next row, the next column - the part stays unchanged
procedure TXlsxRows.Fill(aAll: boolean);
begin
  var entries: TArray<TRowShape>;
  SetLength(entries, fList.Count);
  var number: cardinal := 0;
  for var index: integer := 0 to High(entries) do
  begin
    var text: PChar;
    var size: integer;
    // one below the sheet is read: the bands would lose it
    if not aAll and fList.UnreadText(index, text, size) and RowNumbered(text, size, entries[index]) and
      (entries[index].Number <= TUtility.cMaxRow) then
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
  // rows out of order go by their place in the list, the bands go by number: none is left unread
  if not aAll then
    for var index: integer := 1 to High(entries) do
      if entries[index].Number <= entries[index - 1].Number then
      begin
        Fill(True);
        Exit;
      end;
  fEntries := entries;
  fCount := Length(entries);
  fAnyFormula := False;
  fAnyArea := False;
  for var index: integer := 0 to High(entries) do
  begin
    fAnyFormula := fAnyFormula or entries[index].MayHoldFormula;
    fAnyArea := fAnyArea or entries[index].MayHoldArea;
  end;
  fKept := True;
end;

procedure TXlsxRows.HandOut;
begin
  fPlace.Text := nil;
  SettleRead;
  if fFormulas.Moved or Listed then
    SettleShared;
  fShared.Clear;
  for var index: integer := 0 to fCount - 1 do
    if Late(index) or Waits(index) and (Number(index) <> fEntries[index].Number) or
      FormulaWaits(index) and (fFormulas.Moved or Listed) then
      Read(index);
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
  begin
    Result := fEntries[aIndex].Number;
    if (Result > fBands.Still) and fList.IsUnread(aIndex) then
      Result := fBands.Now(Result);
    Exit;
  end;
  Result := 0;
  var text: PChar;
  var size: integer;
  var walk: TRowPeek;
  if fList.UnreadText(aIndex, text, size) then
    Result := walk.Start(text, size);
  if Result = 0 then
    Result := NumberOf(Read(aIndex));
end;

function TXlsxRows.Entry(aIndex: integer): TRowShape;
begin
  Result := fEntries[aIndex];
  Result.Number := Number(aIndex);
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

function TXlsxRows.AnyFormula: boolean;
begin
  Result := not fKept or fAnyFormula;
end;

function TXlsxRows.AnyArea: boolean;
begin
  Result := not fKept or fAnyArea;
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
  var number: integer := Self.Number(aIndex);
  var stale: boolean := number <> fEntries[aIndex].Number;
  var moved: boolean := Self.Moved(aIndex);
  var fit: boolean := fFit;
  var formulas: boolean := FormulaWaits(aIndex);
  Result := fList[aIndex];
  if fKept then
    fEntries[aIndex].Number := number;
  if stale then
  begin
    Result.R := number;
    SetAddresses(Result);
  end;
  if moved then
    MoveCells(Result, fColumns, True);
  if fit and Result.Present[@Result.Ht] and not Result.CustomHeight then
    Result.Clear(@Result.Ht);
  if formulas then
    SettleFormulas(Result);
end;

function TXlsxRows.Waits(aIndex: integer): boolean;
begin
  Result := fKept and fList.IsUnread(aIndex);
end;

function TXlsxRows.FormulaWaits(aIndex: integer): boolean;
begin
  Result := Waits(aIndex) and fEntries[aIndex].MayHoldFormula;
end;

function TXlsxRows.FormulaNow(const aText: string): string;
begin
  Result := fFormulas.Now(aText, fLines);
end;

function TXlsxRows.StoredNow(const aText: string): string;
begin
  var text: string := DecodeText(aText);
  Result := FormulaNow(text);
  if Result = text then
    Result := aText
  else
    Result := EncodeText(Result);
end;

procedure TXlsxRows.SettleFormulas(aRow: TRowCT);
begin
  if Listed then
    fBehind.Add(aRow);
  if not fFormulas.Moved then
    Exit;
  for var cell: TCellCT in aRow.C do
    if cell.IsPresent('F') and (cell.F.T = stcftNormal) then
    begin
      var now: string := StoredNow(cell.F.XmlValue);
      if now = cell.F.XmlValue then
        Continue;
      cell.F.XmlValue := now;
      fSettled := True;
    end;
end;

function TXlsxRows.MayWaitOn(aIndex: integer; out aShared: boolean): boolean;
begin
  aShared := False;
  var text: PChar;
  var size: integer;
  if not Self.Text(aIndex, text, size) then
    Exit(False);
  var row: integer := fLastRow;
  var column: integer := fLastColumn;
  var walk: TFormulaPeek;
  var formula: TPeekFormula;
  walk.Start(text, size);
  var state: TPeeked := walk.Next(formula);
  while state = pkCell do
  begin
    // a line end is spelled anew as its row is written
    if formula.Kind = stcftShared then
      aShared := True
    else if (formula.Kind <> stcftNormal) or (formula.Text.IndexOf(#13) >= 0) or
      not MayWait(DecodeText(formula.Text), row, column) then
      Exit(False);
    state := walk.Next(formula);
  end;
  Result := state = pkEnd;
  if not Result then
    Exit;
  fLastRow := row;
  fLastColumn := column;
end;

procedure TXlsxRows.AddShared(aIndex: integer);
begin
  var number: integer := Self.Number(aIndex);
  var text: PChar;
  var size: integer;
  if not Self.Text(aIndex, text, size) then
  begin
    for var cell: TCellCT in fList[aIndex].C do
      if cell.IsPresent('F') and (cell.F.T = stcftShared) then
        fShared.Add(cell.F.Si, DecodeText(cell.F.XmlValue), cell.F.Ref, number, TUtility.ColumnOf(cell.R));
    Exit;
  end;
  var walk: TRowPeek;
  walk.Start(text, size);
  var cell: TPeekCell;
  var state: TPeeked := walk.Next(cell);
  while state = pkCell do
  begin
    var formula: TPeekFormula;
    if cell.Formula <> nil then
      if not FormulaIn(cell, formula) then
        fShared.Refuse
      else if formula.Kind = stcftShared then
        fShared.Add(formula.Index, DecodeText(formula.Text), formula.Ref, number, cell.Column);
    state := walk.Next(cell);
  end;
  if state = pkUnknown then
    fShared.Refuse;
end;

function TXlsxRows.HoldsShared(aIndex: integer): boolean;
begin
  Result := False;
  if not MayHoldFormula(aIndex) then
    Exit;
  var text: PChar;
  var size: integer;
  if not Self.Text(aIndex, text, size) then
  begin
    for var cell: TCellCT in fList[aIndex].C do
      if cell.IsPresent('F') and (cell.F.T = stcftShared) then
        Exit(True);
    Exit;
  end;
  var walk: TFormulaPeek;
  var formula: TPeekFormula;
  walk.Start(text, size);
  while not Result and (walk.Next(formula) = pkCell) do
    Result := formula.Kind = stcftShared;
end;

procedure TXlsxRows.LookAtFormulas;
begin
  if fLooked or not fKept then
    Exit;
  fShared.Clear;
  if fFormulas.Moved then // a sheet made since: its texts are later than the lines
    fShared.Refuse;
  for var index: integer := 0 to Count - 1 do
  begin
    var shared: boolean := True;
    if FormulaWaits(index) and not MayWaitOn(index, shared) then
      Read(index);
    if not fKept then // a handler has the objects now
      Exit;
    if MayHoldFormula(index) and (shared or not Waits(index)) then
      AddShared(index);
  end;
  if not fShared.Looked(fLastRow, fLastColumn) then
    for var index: integer := 0 to Count - 1 do
      if FormulaWaits(index) and HoldsShared(index) then
        Read(index);
  fLooked := fKept;
end;

function TXlsxRows.SettleShared: boolean;
begin
  Result := fShared.Wait;
  if not Result then
    Exit;
  var cells: TList<TSharedCell> := TList<TSharedCell>.Create;
  try
    for var index: integer := 0 to Count - 1 do
      if HoldsShared(index) then
      begin
        var passed: boolean := Listed and not Waits(index); // the change passed its shared ones by
        var row: TRowCT := Read(index);
        if not fShared.Wait then // a handler settled them
          Exit;
        if passed and not fBehind.Contains(row) then
          fBehind.Add(row);
        var member: TSharedCell;
        member.Row := Number(index);
        for var cell: TCellCT in row.C do
          if cell.IsPresent('F') and (cell.F.T = stcftShared) then
          begin
            member.Cell := cell;
            member.Column := TUtility.ColumnOf(cell.R);
            cells.Add(member);
          end;
      end;
    var firsts: TArray<integer>;
    Result := fShared.Settle(cells.ToArray, not Listed, firsts);
    for var row: integer in firsts do
      FormulaAdded(row, True);
  finally
    cells.Free;
  end;
end;

procedure TXlsxRows.ReadFormulas(const aAsked: TFormulaTest);

  function Asked(aIndex: integer): boolean;
  begin
    var text: PChar;
    var size: integer;
    Result := not Assigned(aAsked);
    if Result or not Self.Text(aIndex, text, size) then
      Exit;
    var walk: TFormulaPeek;
    var formula: TPeekFormula;
    walk.Start(text, size);
    while not Result and (walk.Next(formula) = pkCell) do
      Result := aAsked(DecodeText(formula.Text));
  end;

begin
  for var index: integer := 0 to Count - 1 do
    if FormulaWaits(index) and Asked(index) then
      Read(index);
end;

procedure TXlsxRows.ReadLosing(const aMap: TFormulaMap);

  // the plain formulas of a waiting row: added to fLoose; aAsk: one loses a reference
  function Told(aIndex: integer; aAsk: boolean): boolean;
  begin
    Result := False;
    var text: PChar;
    var size: integer;
    if not FormulaWaits(aIndex) or not Self.Text(aIndex, text, size) then
      Exit;
    var walk: TFormulaPeek;
    var formula: TPeekFormula;
    walk.Start(text, size);
    while not Result and (walk.Next(formula) = pkCell) do
      if formula.Kind = stcftNormal then
        if aAsk then
        begin
          var now: string := FormulaNow(DecodeText(formula.Text));
          Result := MayLose(now, now, aMap);
        end
        else
          fLoose.Add(fFormulas.Named(DecodeText(formula.Text)), aMap);
  end;

begin
  var lines: TSheetMap := fLines;
  if not aMap.OnSheet then
    lines := fFormulas.LinesFor(aMap.Sheet);
  if lines = nil then
    Exit;
  if not fLoose.Found(aMap, lines) then
    for var index: integer := 0 to Count - 1 do
      Told(index, False);
  if fLoose.MayGo(aMap, lines) then
    for var index: integer := 0 to Count - 1 do
      if Told(index, True) then
        Read(index);
end;

function TXlsxRows.LastNamed(aByRows: boolean): integer;
begin
  LookAtFormulas;
  if aByRows then
    Result := fLastRow
  else
    Result := fLastColumn;
end;

procedure TXlsxRows.FormulasListed;
begin
  fBehind.Clear;
  fListedFor := fFormulas.Change;
end;

function TXlsxRows.Listed: boolean;
begin
  Result := fListedFor = fFormulas.Change;
end;

function TXlsxRows.Behind: TArray<TRowCT>;
begin
  Result := fBehind.ToArray;
end;

function TXlsxRows.FormulasChanged: boolean;
begin
  Result := fSettled;
  if Result or not fKept or not fFormulas.Moved then
    Exit;
  for var index: integer := 0 to fCount - 1 do
  begin
    var text: PChar;
    var size: integer;
    if FormulaWaits(index) and Self.Text(index, text, size) and Reformulated(text, size, StoredNow, True, fBuffer, size) then
      Exit(True);
  end;
end;

procedure TXlsxRows.TakeLines(aLines: TSheetMap);
begin
  fLines.TakeFrom(aLines);
  fFormulas.Taken;
end;

function TXlsxRows.Moved(aIndex: integer): boolean;
begin
  Result := Waits(aIndex) and fEntries[aIndex].Moved(fColumns.Bands);
end;

function TXlsxRows.Late(aIndex: integer): boolean;
begin
  Result := Waits(aIndex) and (fEntries[aIndex].Moved(fColumns.Bands) or fFit and fEntries[aIndex].Height);
end;

procedure TXlsxRows.ReadMoved;
begin
  for var index: integer := 0 to Count - 1 do
    if Moved(index) then
      Read(index);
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
  if not Moved(aIndex) then
    Exit(aColumn);
  if (aColumn < fEntries[aIndex].First) or (aColumn > fEntries[aIndex].Last) then
    Exit(0);
  Result := fColumns.Bands.InFile(aColumn);
  if Result = 0 then // an added column: only the walk from the row's start tells whether it has a cell there
    Result := -1;
end;

function TXlsxRows.Shifted(aIndex, aFirst, aDelta: integer; var aEntry: TRowShape; out aReleased: integer): boolean;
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
    Exit(True);
  end;
  var text: PChar;
  var size: integer;
  var walk: TMovedPeek;
  if not fList.UnreadText(aIndex, text, size) or not walk.Start(text, size, fColumns) then
    Exit;
  var cell, final: TPeekCell;
  var added: boolean;
  var left: integer := 0;
  var right: integer := 0;
  final := Default(TPeekCell);
  var state: TPeeked := walk.Next(cell, added);
  while state = pkCell do
  begin
    final := cell;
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
  end
  // a column inserted right of the row's last cell: it has a cell there when that one's style is not shown anyway
  else if (final.Column > 0) and (final.Column = aFirst - 1) and (final.Style <> walk.Shown(ColumnStyle(aFirst - 1))) then
    aEntry.Last := aFirst + aDelta - 1;
end;

function TXlsxRows.ColumnsMoved(aFirst, aDelta: integer): integer;
begin
  Result := 0;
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
    if not Shifted(index, aFirst, aDelta, entry, released) then
    begin
      Read(index);
      Continue;
    end;
    entries[index] := entry;
    Inc(Result, released);
  end;
  if not fKept then // a handler took the objects as a row was read: the rows themselves are moved
    Exit(0);
  // the rest of an entry may have changed as rows were read
  for var index: integer := 0 to fCount - 1 do
  begin
    fEntries[index].First := entries[index].First;
    fEntries[index].Last := entries[index].Last;
  end;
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

// a row inserted as the row above; in the columns of the table it joins as the change says; nil when there is nothing to copy
function TXlsxRows.NewRow(const aChange: TSheetChange; aAbove, aBelow: TRowCT; aNumber: integer): TRowCT;
var
  made: TRowCT;

  procedure Add(aColumn: integer; aStyle: cardinal);
  begin
    var shown: cardinal := ColumnStyle(aColumn);
    if made.CustomFormat then
      shown := made.S;
    if aStyle = shown then
      Exit;
    var added: TCellCT := TCellCT.Create;
    added.R := TUtility.CellName(aNumber, aColumn);
    added.S := aStyle;
    made.C.Add(added);
  end;

  // the row above's cells in aLeft..aRight
  procedure CopyAbove(aLeft, aRight: integer);
  begin
    for var at: TGridCell in Cells(TArea.Make(aChange.First - 1, aLeft, aChange.First - 1, aRight)) do
      Add(at.Column, at.Cell.S);
  end;

begin
  made := TRowCT.Create;
  Result := made;
  made.R := aNumber;
  var totals: boolean := aChange.Joins = TTablePart.tpTotals;
  if (aAbove <> nil) and aAbove.CustomFormat and not totals then
  begin
    made.S := aAbove.S;
    made.CustomFormat := True;
  end;
  var sized: TRowCT := aAbove;
  if aChange.LeadsBody then // the row above is the table's header
    sized := aBelow;
  if (sized <> nil) and sized.CustomHeight and not totals then
  begin
    made.Ht := sized.Ht;
    made.CustomHeight := True;
  end;
  if (aAbove <> nil) and aAbove.Present[@aAbove.Spans] then
    made.Spans := aAbove.Spans;
  if totals or aChange.LeadsBody then
  begin
    CopyAbove(1, aChange.Table.Left - 1);
    if aChange.LeadsBody then
      for var column: integer := aChange.Table.Left to aChange.Table.Right do
        Add(column, StyleAt(aChange.First + aChange.Delta, column));
    CopyAbove(aChange.Table.Right + 1, TUtility.cMaxColumn);
  end
  else
    CopyAbove(1, TUtility.cMaxColumn);
  if (made.C.Count = 0) and not made.CustomFormat and not made.CustomHeight then
    FreeAndNil(Result);
end;

procedure TXlsxRows.InsertRows(const aChange: TSheetChange);
begin
  var above: TRowCT := RowAt(aChange.First - 1);
  var below: TRowCT := nil;
  if aChange.LeadsBody then
    below := RowAt(aChange.First + aChange.Count);
  if (above = nil) and (below = nil) then
    Exit;
  var made: TArray<TRowCT>;
  SetLength(made, aChange.Count);
  for var index: integer := 0 to High(made) do
    made[index] := NewRow(aChange, above, below, aChange.First + index);
  if made[0] = nil then // all are
    Exit;
  var at: integer;
  Find(aChange.First, at);
  for var index: integer := High(made) downto 0 do
    fList.Insert(at, made[index]);
  if not fKept then
    Exit;
  OpenEntries(at, Length(made)); // cells with a format alone: no formula, no area
  for var index: integer := 0 to High(made) do
    fEntries[at + index].Number := aChange.First + index;
end;

procedure TXlsxRows.Delete(aIndex: integer);
begin
  if (fBehind.Count > 0) and not fList.IsUnread(aIndex) then
    fBehind.RemoveItem(fList[aIndex], TDirection.FromEnd); // several go from the last to the first, as they were read
  fList.Delete(aIndex);
  if not fKept then
    Exit;
  Dec(fCount);
  if aIndex < fCount then
    Move(fEntries[aIndex + 1], fEntries[aIndex], (fCount - aIndex) * SizeOf(TRowShape));
end;

procedure TXlsxRows.Shift(aIndex, aDelta: integer);
begin
  if not fKept then
  begin
    for var index: integer := aIndex to Count - 1 do
    begin
      var moved: TRowCT := fList[index];
      moved.R := integer(moved.R) + aDelta;
      SetAddresses(moved);
    end;
    Exit;
  end;
  // an unread row stays so: the bands tell its number, its text gets it as it is written or read
  for var index: integer := aIndex to fCount - 1 do
    if not fList.IsUnread(index) then
    begin
      Inc(fEntries[index].Number, aDelta);
      fList[index].R := fEntries[index].Number;
      fStaleFrom := Min(fStaleFrom, fEntries[index].Number);
    end;
end;

function TXlsxRows.MoveRows(aLines: TSheetMap): integer;
begin
  Result := 0;
  var change: TSheetChange := aLines.Change;
  var first, last: integer;
  // all read before the first changes: the user's OnIssue may raise, or take the objects
  if change.Inserted then
  begin
    RowAt(change.First - 1);
    if change.LeadsBody then
      RowAt(change.First);
    Find(change.First, first);
  end
  else
  begin
    Span(change.First, change.Last, first, last);
    for var index: integer := first to last do
      Inc(Result, StringsIn(Read(index), 1, TUtility.cMaxColumn));
  end;
  if not fKept then
    for var index: integer := first to Count - 1 do
      fList[index];
  if not change.Inserted then
    for var index: integer := last downto first do
      Delete(index)
  else
    for var index: integer := Count - 1 downto first do
      if Number(index) + change.Count > TUtility.cMaxRow then // only formats there: the caller has looked
        Delete(index)
      else
        Break;
  Shift(first, change.Delta);
  TakeLines(aLines);
  if change.Inserted then
    InsertRows(change);
end;

function TXlsxRows.MoveColumns(aLines: TSheetMap): integer;
begin
  var change: TSheetChange := aLines.Change;
  Result := ColumnsMoved(change.First, change.Delta);
  if not fKept then // all read before the first changes, as in MoveRows
    for var index: integer := 0 to Count - 1 do
      fList[index];
  TakeLines(aLines);
  MoveColumnEntries(change.First, change.Delta);
  var move: TColumnMoves := fColumns;
  move.Bands := aLines.Columns;
  for var index: integer := 0 to Count - 1 do
  begin
    if Waits(index) then
      Continue;
    var leftmost, rightmost: integer;
    Ends(index, leftmost, rightmost);
    if rightmost < change.First - Ord(change.Inserted) then // a column inserted takes the format left of it
      Continue;
    var row: TRowCT := Read(index);
    if not change.Inserted then
      Inc(Result, StringsIn(row, change.First, change.Last));
    MoveCells(row, move);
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
  for var index: integer := 0 to fCount - 1 do
    if (fEntries[index].Number >= fStaleFrom) and not fList.IsUnread(index) then
      SetAddresses(fList[index]);
  fStaleFrom := cNone;
end;

procedure TXlsxRows.Saving;
begin
  SettleRead;
  // a late row that WriteRow could not give is read before anything is written
  var moved: boolean := fColumns.Bands.Still < MaxInt;
  if moved or fFit then
    for var index: integer := 0 to fCount - 1 do
    begin
      var text: PChar;
      var size: integer;
      if Late(index) and not (fList.UnreadText(index, text, size) and
        Rewritten(text, size, Entry(index), fColumns, fFit, True, fBuffer, size)) then
        Read(index);
    end;
  fAsked := (fSheet <> nil) and ((fBands.Still < MaxInt) or moved or fFit or fKept and fFormulas.Moved);
  if fAsked then
    fSheet.XmlOnWriteUnread := WriteRow;
end;

procedure TXlsxRows.Saved;
begin
  if fAsked then
    fSheet.XmlOnWriteUnread := nil;
  fAsked := False;
  fBuffer := '';
  fFormulaBuffer := '';
end;

procedure TXlsxRows.WriteRow(aList: TObject; aIndex: integer; var aText: PChar; var aLength: integer);
begin
  var size: integer;
  if (aList <> fList) or not fKept then
    Exit;
  var number: integer := Self.Number(aIndex);
  if Late(aIndex) then
  begin
    if not Rewritten(aText, aLength, Entry(aIndex), fColumns, fFit, False, fBuffer, size) then
      raise EInvalidOpException.CreateFmt('Row %d cannot be written', [number]);
    aText := PChar(Pointer(fBuffer));
    aLength := size;
  end
  else if (number <> fEntries[aIndex].Number) and Renumbered(aText, aLength, number, fBuffer, size) then
  begin
    aText := PChar(Pointer(fBuffer));
    aLength := size;
  end;
  if not fFormulas.Moved or not FormulaWaits(aIndex) or
    not Reformulated(aText, aLength, StoredNow, False, fFormulaBuffer, size) then
    Exit;
  aText := PChar(Pointer(fFormulaBuffer));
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

function TXlsxRows.StyleAt(aRow, aColumn: integer): cardinal;
begin
  var cell: TPeekCell;
  var cellObject: TCellCT;
  if Peek(aRow, aColumn, cell, cellObject) = pkCell then
    Exit(cell.Style);
  if cellObject <> nil then
    Exit(cellObject.S);
  if not RowFormat(aRow, Result) then
    Result := ColumnStyle(aColumn);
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
  fAnyFormula := True;
  fAnyArea := fAnyArea or aArea;
  fEntries[index].NoCell := False;
end;

function TXlsxRows.Fault(aSettled: boolean): string;
begin
  Result := '';
  if not fKept then
    Exit;
  if aSettled and (fStaleFrom <> cNone) then
    Exit(Format('the addresses from row %d on are not put right', [fStaleFrom]));
  if fCount <> Count then
    Exit(Format('%d entries, %d rows', [fCount, Count]));
  var before: integer := 0;
  for var index: integer := 0 to fCount - 1 do
  begin
    var entry: TRowShape := Self.Entry(index);
    if entry.Number <= before then
      Exit(Format('row %d stands after row %d', [entry.Number, before]));
    before := entry.Number;
    if entry.MayHoldFormula and not fAnyFormula or entry.MayHoldArea and not fAnyArea then
      Exit(Format('row %d may hold a formula or an area, the sheet is told to have none', [entry.Number]));
    var source: PChar;
    var size: integer;
    var shape: TRowShape;
    if fList.UnreadText(index, source, size) then
    begin
      if not RowNumbered(source, size, shape) or (shape.Number <> fEntries[index].Number) or (shape.Height <> entry.Height) or
        (shape.MayHoldArea <> entry.MayHoldArea) or
        (shape.FileLast <> entry.FileLast) or shape.MayHoldFormula and not entry.MayHoldFormula or entry.NoCell then
        Exit(Format('the unread row at %d is not as its entry tells (row %d)', [index, entry.Number]));
      var shared: boolean := False;
      if fLooked and entry.MayHoldFormula and (not MayWaitOn(index, shared) or shared and not fShared.Wait) then
        Exit(Format('the unread row at %d has a formula that cannot wait (row %d)', [index, entry.Number]));
      var walk: TMovedPeek;
      var cell: TPeekCell;
      var added: boolean;
      var state: TPeeked := pkUnknown;
      var left: integer := 0;
      var right: integer := 0;
      if walk.Start(source, size, fColumns) then
      begin
        state := walk.Next(cell, added);
        while state = pkCell do
        begin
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
      if ((state = pkEnd) or not Moved(index)) and ((left <> entry.First) or (right <> entry.Last)) then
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
    if fShared.Wait then
      for var cell: TCellCT in there.C do
        if cell.IsPresent('F') and (cell.F.T = stcftShared) and
          not fShared.Holds(cell.F.Si, entry.Number, TUtility.ColumnOf(cell.R)) then
          Exit(Format('a shared formula of row %d is not where the file has it', [entry.Number]));
    for var cell: TCellCT in there.C do
      if (entry.Number < fStaleFrom) and not SameText(cell.R, TUtility.CellName(entry.Number, TUtility.ColumnOf(cell.R))) then
        Exit(Format('the cell %s is in row %d', [cell.R, entry.Number]));
  end;
end;

end.
