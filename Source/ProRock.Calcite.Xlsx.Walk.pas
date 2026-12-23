unit ProRock.Calcite.Xlsx.Walk;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.SysUtils, System.Generics.Collections, ProRock.Xmlite, ProRock.Office.Ooxml,
  ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Calcite.Utility, ProRock.Calcite.Bands, ProRock.Calcite.Aspects,
  ProRock.Calcite.Xlsx, ProRock.Calcite.Xlsx.Rows, ProRock.Calcite.Xlsx.Sheet;

type
  TXlsxWalk = class;

  // a worksheet as the walk sees it: its name, its storage
  TXlsxWalkSheet = class
  private
    fBook: TXlsxBook;
    fName: string;
    fStore: TXlsxSheet;
  public
    constructor Create(aWalk: TXlsxWalk; const aName: string; aStore: TXlsxSheet);
    property Name: string read fName;
    property Store: TXlsxSheet read fStore;
  end;

  // one kind of what a change moves: Plan gives why it refuses ('' when nothing does) and keeps its moves, Apply never refuses
  TXlsxHandler = class
  protected
    fWalk: TXlsxWalk;
    fChange: TSheetChange; // the walk's; empty when a sheet or tables alone are deleted
    fLines: TSheetMap; // where the change leaves the sheet's rows and columns, borrowed; nil then too
    // the sheet whose rows or columns move, or which is deleted: its book, storage and name
    fSheet: TXlsxWalkSheet;
    fBook: TXlsxBook;
    fStore: TXlsxSheet;
    fName: string;
  public
    constructor Create(aWalk: TXlsxWalk); virtual;
    function Plan: string; virtual;
    procedure Apply; virtual;
  end;

  TXlsxHandlerClass = class of TXlsxHandler;

  // the workbook's worksheets in order, for one insert, delete or sheet delete
  TXlsxWalk = class
  protected
    fBook: TXlsxBook;
    fSheets: TObjectList<TXlsxWalkSheet>;
    fSheet: TXlsxWalkSheet; // the one whose rows or columns move, or which is deleted
    fChange: TSheetChange;
    fHandlers: TObjectList<TXlsxHandler>; // the run's, in the order they plan
    fUnknownExtensions: TUnknownExtensions;
    fNotes: TList<string>;
    function Planned: string;
    // the change and where it leaves the sheet's lines to every handler
    procedure Mapped(aLines: TSheetMap);
  public
    constructor Create(aBook: TXlsxBook);
    destructor Destroy; override;
    // the next worksheet: its name and its storage (borrowed)
    function Add(const aName: string; aStore: TXlsxSheet): TXlsxWalkSheet;
    property Book: TXlsxBook read fBook;
    property Sheets: TObjectList<TXlsxWalkSheet> read fSheets;
    // what the run does with an extension it does not know on the sheet it changes
    property UnknownExtensions: TUnknownExtensions read fUnknownExtensions write fUnknownExtensions;
    // what the run did that its caller warns of (an extension kept or dropped), once it applied
    property Notes: TList<string> read fNotes;
  end;

  // the cells, the rows' and columns' entries, the spills
  TCellsHandler = class(TXlsxHandler)
  private type
    // a dynamic array's spilled value, lifted while rows or columns move: its place from the formula's cell
    TSpillValue = record
      Row, Column: integer;
      Typed: boolean;
      T: TCellTypeST;
      V: string;
    end;
    // a dynamic array through rows or columns moved: its area before, its spilled values
    TSpill = record
      Area: TArea;
      Values: TArray<TSpillValue>;
    end;
  private
    // where the row (column) stands after the change, 0: gone
    function LineNow(aLine: integer): integer;
    function ShownStyle(aRow: TRowCT; aColumn: integer): cardinal;
    function NewRow(aAbove, aBelow: TRowCT; aNumber: integer): TRowCT;
    procedure ShiftColumnEntries;
    procedure ShiftCells;
    function LiftSpills: TArray<TSpill>;
    procedure PlaceSpills(const aSpills: TArray<TSpill>);
    procedure FitAgain;
  public
    function Plan: string; override;
    procedure Apply; override;
  end;

  // a sheet deleted: the sheet itself, its entry, its parts and those only they lead to
  TSheetHandler = class(TXlsxHandler)
  private
    fIndex: integer; // the sheet's in the workbook
    procedure ShowAnother;
    procedure ListCaches(aTo: TList<string>);
    procedure Unlist(aCaches: TList<string>);
    procedure RemoveParts(aCaches: TList<string>);
  public
    function Plan: string; override;
    procedure Apply; override;
  end;

const
  // Excel's words
  cPushedOff = 'Microsoft Excel can''t insert new cells because it would push non-empty cells off the end of the ' +
    'worksheet. These non-empty cells might appear empty but have blank values, some formatting, or a formula. Delete ' +
    'enough rows or columns to make room for what you want to insert and then try again.';

implementation

uses System.StrUtils, System.Math, System.Generics.Defaults;

constructor TXlsxWalk.Create(aBook: TXlsxBook);
begin
  inherited Create;
  fBook := aBook;
  fSheets := TObjectList<TXlsxWalkSheet>.Create;
  fNotes := TList<string>.Create;
end;

destructor TXlsxWalk.Destroy;
begin
  fNotes.Free;
  fSheets.Free;
  inherited;
end;

function TXlsxWalk.Add(const aName: string; aStore: TXlsxSheet): TXlsxWalkSheet;
begin
  Result := TXlsxWalkSheet.Create(Self, aName, aStore);
  fSheets.Add(Result);
end;

constructor TXlsxWalkSheet.Create(aWalk: TXlsxWalk; const aName: string; aStore: TXlsxSheet);
begin
  inherited Create;
  fBook := aWalk.fBook;
  fName := aName;
  fStore := aStore;
end;

constructor TXlsxHandler.Create(aWalk: TXlsxWalk);
begin
  inherited Create;
  fWalk := aWalk;
  fSheet := aWalk.fSheet;
  fBook := fSheet.fBook;
  fStore := fSheet.fStore;
  fName := fSheet.fName;
end;

function TXlsxHandler.Plan: string;
begin
  Result := '';
end;

procedure TXlsxHandler.Apply;
begin
end;

function TCellsHandler.LineNow(aLine: integer): integer;
begin
  if fChange.ByRows then
    Result := fLines.Rows.Now(aLine)
  else
    Result := fLines.Columns.Now(aLine);
end;

// why Excel or Calcite does not move the cells so: arrays, spills, data tables, cells pushed off; '' when nothing does
function TCellsHandler.Plan: string;
const
  cLater = ', which Calcite does not move yet';
  cNotYet = ', which Calcite does not do yet';

  function IsSpill(const aArea: TArea): boolean;
  begin
    for var spill: TArea in fStore.Areas(akSpill) do
      if (spill.Top = aArea.Top) and (spill.Left = aArea.Left) then
        Exit(True);
    Result := False;
  end;

begin
  var rows: TXlsxRows := fStore.RowList(False);
  var last: integer := fChange.Last;
  var limit: integer := fChange.Limit;
  for var area: TArea in fStore.Areas(akArray) do
  begin
    var low: integer := IfThen(fChange.ByRows, area.Top, area.Left);
    var high: integer := IfThen(fChange.ByRows, area.Bottom, area.Right);
    if IsSpill(area) then
    begin // Excel moves the formula's cell and spills it again from there; with that cell it goes whole
      var moved: integer := LineNow(low);
      if moved = 0 then
        Continue;
      var anchor: string := TUtility.CellName(area.Top, area.Left);
      if moved + high - low > limit then
        Exit(Format('the dynamic array at %s spilled past the end of the worksheet (Excel shows #SPILL!)', [anchor]) +
          cNotYet);
      for var index: integer := 0 to rows.Count - 1 do
      begin
        var number: integer := rows.Number(index);
        if fChange.ByRows and ((LineNow(number) < moved) or (LineNow(number) > moved + high - low)) or
          not fChange.ByRows and ((number < area.Top) or (number > area.Bottom)) then
          Continue;
        for var cell: TCellCT in rows.Row(index).C do
          if HasValue(cell) and not area.Holds(number, TUtility.ColumnOf(cell.R)) then
          begin
            var along: integer := IfThen(fChange.ByRows, number, TUtility.ColumnOf(cell.R));
            var across: integer := IfThen(fChange.ByRows, TUtility.ColumnOf(cell.R), number);
            var place: integer := LineNow(along);
            if (place >= moved) and (place <= moved + high - low) and (across >= IfThen(fChange.ByRows, area.Left, area.Top)) and
              (across <= IfThen(fChange.ByRows, area.Right, area.Bottom)) then
              Exit(Format('cells moved into the spill of the dynamic array at %s (Excel shows #SPILL!)', [anchor]) +
                cNotYet);
          end;
      end;
      Continue;
    end;
    if (fChange.Delta > 0) and (fChange.First > low) and (fChange.First <= high) or
      (fChange.Delta < 0) and (fChange.First <= high) and (last >= low) and ((fChange.First > low) or (last < high)) then
      Exit('You can''t change part of an array.');
  end;
  if Length(fStore.Areas(akDataTable)) > 0 then
    Exit('a data table' + cLater);
  if fChange.Delta > 0 then // a cell with only a format there is dropped, as Excel drops it
    for var index: integer := 0 to rows.Count - 1 do
    begin
      var left: integer;
      var furthest: integer := rows.Number(index);
      if not fChange.ByRows then
        rows.Ends(index, left, furthest);
      if furthest <= limit - fChange.Delta then
        Continue;
      for var cell: TCellCT in rows.Row(index).C do
        if HasValue(cell) and (fChange.ByRows or (TUtility.ColumnOf(cell.R) > limit - fChange.Delta)) then
          Exit(cPushedOff);
    end;
  Result := '';
end;

// the style aRow (nil: none) shows in the column
function TCellsHandler.ShownStyle(aRow: TRowCT; aColumn: integer): cardinal;
begin
  var index: integer;
  if (aRow <> nil) and FindInRow(aRow, aColumn, index) then
    Exit(aRow.C[index].S);
  if (aRow <> nil) and aRow.CustomFormat then
    Exit(aRow.S);
  Result := fStore.ColumnStyle(aColumn);
end;

// a row inserted as the row above; in the columns of the table it joins as the change says; nil when there is nothing to copy
function TCellsHandler.NewRow(aAbove, aBelow: TRowCT; aNumber: integer): TRowCT;
var
  made: TRowCT;

  procedure Add(aColumn: integer; aStyle: cardinal);
  begin
    var shown: cardinal := fStore.ColumnStyle(aColumn);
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
    if aAbove = nil then
      Exit;
    for var cell: TCellCT in aAbove.C do
    begin
      var column: integer := TUtility.ColumnOf(cell.R);
      if (column >= aLeft) and (column <= aRight) then
        Add(column, cell.S);
    end;
  end;

begin
  made := TRowCT.Create;
  Result := made;
  made.R := aNumber;
  var totals: boolean := fChange.Joins = TTablePart.tpTotals;
  if (aAbove <> nil) and aAbove.CustomFormat and not totals then
  begin
    made.S := aAbove.S;
    made.CustomFormat := True;
  end;
  var sized: TRowCT := aAbove;
  if fChange.LeadsBody then // the row above is the table's header
    sized := aBelow;
  if (sized <> nil) and sized.CustomHeight and not totals then
  begin
    made.Ht := sized.Ht;
    made.CustomHeight := True;
  end;
  if (aAbove <> nil) and aAbove.Present[@aAbove.Spans] then
    made.Spans := aAbove.Spans;
  if totals or fChange.LeadsBody then
  begin
    CopyAbove(1, fChange.Table.Left - 1);
    if fChange.LeadsBody then
      for var column: integer := fChange.Table.Left to fChange.Table.Right do
        Add(column, ShownStyle(aBelow, column));
    CopyAbove(fChange.Table.Right + 1, TUtility.cMaxColumn);
  end
  else
    CopyAbove(1, TUtility.cMaxColumn);
  if (made.C.Count = 0) and not made.CustomFormat and not made.CustomHeight then
    FreeAndNil(Result);
end;

// the <col> entries moved
procedure TCellsHandler.ShiftColumnEntries;
begin
  var sheet: TWorksheetE := fStore.Objects(True);
  if sheet.Cols.Count = 0 then
    Exit;
  var columns: TColCTList := fStore.SortedColumns;
  var last: integer := fChange.Last;
  SplitColumns(columns, fChange.First);
  if fChange.Delta < 0 then
  begin
    if last < TUtility.cMaxColumn then
      SplitColumns(columns, last + 1);
    for var i := columns.Count - 1 downto 0 do
      if (integer(columns[i].Min) >= fChange.First) and (integer(columns[i].Max) <= last) then
        columns.Delete(i)
      else if integer(columns[i].Min) > last then
      begin
        columns[i].Min := integer(columns[i].Min) + fChange.Delta;
        columns[i].Max := integer(columns[i].Max) + fChange.Delta;
      end;
  end
  else
  begin
    var source: integer := -1;
    for var i := columns.Count - 1 downto 0 do
      if integer(columns[i].Min) >= fChange.First then
      begin
        if integer(columns[i].Min) + fChange.Delta > TUtility.cMaxColumn then
          columns.Delete(i)
        else
        begin
          columns[i].Min := integer(columns[i].Min) + fChange.Delta;
          columns[i].Max := Min(integer(columns[i].Max) + fChange.Delta, TUtility.cMaxColumn);
        end;
      end
      else if integer(columns[i].Max) = fChange.First - 1 then
        source := i;
    if source >= 0 then
      if not columns[source].Hidden and (columns[source].Width > 0) then
        columns[source].Max := integer(columns[source].Max) + fChange.Delta
      else
      begin
        var copy: TColCT := columns[source].Clone<TColCT>;
        copy.Min := fChange.First;
        copy.Max := fChange.First + fChange.Delta - 1;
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
    sheet.Cols.Clear;
end;

// the rows or columns moved, those deleted gone (their values released), new ones as the row above or the column left
procedure TCellsHandler.ShiftCells;
var
  map: TColumnMap;
begin
  var rows: TXlsxRows := fStore.RowList(True);
  var last: integer := fChange.Last;
  if fChange.ByRows then
  begin
    var index: integer;
    rows.Find(fChange.First, index);
    if fChange.Delta < 0 then
      while (index < rows.Count) and (rows.Number(index) <= last) do
      begin
        for var cell: TCellCT in rows.Row(index).C do
          fStore.RemoveValue(cell);
        rows.Delete(index);
      end
    else
      for var i := rows.Count - 1 downto index do
        if rows.Number(i) + fChange.Delta > TUtility.cMaxRow then // only formats there (Plan)
          rows.Delete(i);
    rows.Shift(index, fChange.Delta);
    if fChange.Delta < 0 then
      Exit;
    var source: integer;
    var above: TRowCT := nil;
    if (fChange.First > 1) and rows.Find(fChange.First - 1, source) then
      above := rows.Row(source);
    var below: TRowCT := nil;
    if fChange.LeadsBody and rows.Find(fChange.First + fChange.Delta, source) then
      below := rows.Row(source);
    if (above <> nil) or (below <> nil) then
    begin
      var copies: TArray<TRowCT>;
      SetLength(copies, fChange.Delta);
      for var i := 0 to High(copies) do
        copies[i] := NewRow(above, below, fChange.First + i);
      if copies[0] <> nil then // nil: all are
        rows.Insert(index, copies);
    end;
    Exit;
  end;
  ShiftColumnEntries;
  var released: integer;
  rows.ColumnsMoved(fChange.First, fChange.Delta, fStore.ColumnStyle(fChange.First), released);
  for var i := 1 to released do
    fBook.SharedStringReleased;
  map.Clear;
  if fChange.Delta < 0 then
    map.Delete(fChange.First, last)
  else
    map.Insert(fChange.First, fChange.Delta, fStore.ColumnStyle(fChange.First));
  for var rowIndex: integer := 0 to rows.Count - 1 do
  begin
    if rows.Waits(rowIndex) then
      Continue;
    var leftmost, rightmost: integer;
    rows.Ends(rowIndex, leftmost, rightmost);
    if rightmost < fChange.First - Ord(fChange.Delta > 0) then // a column inserted takes the format left of it
      Continue;
    var row: TRowCT := rows.Row(rowIndex);
    if fChange.Delta < 0 then
    begin
      var index: integer;
      FindInRow(row, fChange.First, index);
      while (index < row.C.Count) and (TUtility.ColumnOf(row.C[index].R) <= last) do
      begin
        fStore.RemoveValue(row.C[index]);
        Inc(index);
      end;
    end;
    MoveCells(row, map);
  end;
end;

// the dynamic arrays' spilled values taken out before rows or columns move (Plan let them)
function TCellsHandler.LiftSpills: TArray<TSpill>;
begin
  Result := nil;
  var rows: TXlsxRows := fStore.RowList(False);
  for var area: TArea in fStore.Areas(akSpill) do
  begin
    var spill: TSpill;
    spill.Area := area;
    spill.Values := nil;
    var first, last: integer;
    rows.Span(area.Top, area.Bottom, first, last);
    for var index: integer := first to last do
    begin
      var row: TRowCT := rows.Row(index);
      for var i := row.C.Count - 1 downto 0 do
      begin
        var cell: TCellCT := row.C[i];
        var column: integer := TUtility.ColumnOf(cell.R);
        if (column < area.Left) or (column > area.Right) or (integer(row.R) = area.Top) and (column = area.Left) or
          not cell.Present[@cell.V] or cell.IsPresent('F') or cell.IsPresent('Is') then
          Continue;
        fStore.Objects(True);
        var value: TSpillValue;
        value.Row := integer(row.R) - area.Top;
        value.Column := column - area.Left;
        value.Typed := cell.Present[@cell.T];
        value.T := cell.T;
        value.V := cell.V;
        spill.Values := spill.Values + [value];
        cell.Clear(@cell.V);
        cell.Clear(@cell.T);
        if not cell.Present[@cell.S] and not cell.Present[@cell.Cm] and not cell.Present[@cell.Vm] and
          ((cell.XmlAttributes = nil) or (cell.XmlAttributes.Count = 0)) then
          row.C.Delete(i);
      end;
    end;
    Result := Result + [spill];
  end;
end;

// the spilled values back, from where the formula's cell went; gone with it
procedure TCellsHandler.PlaceSpills(const aSpills: TArray<TSpill>);
begin
  for var spill: TSpill in aSpills do
  begin
    var moved: integer;
    if fChange.ByRows then
      moved := LineNow(spill.Area.Top)
    else
      moved := LineNow(spill.Area.Left);
    var top: integer := IfThen(fChange.ByRows, moved, spill.Area.Top);
    var left: integer := IfThen(fChange.ByRows, spill.Area.Left, moved);
    for var value: TSpillValue in spill.Values do
      if moved = 0 then
      begin
        if value.Typed and (value.T = stctS) then
          fBook.SharedStringReleased;
      end
      else
      begin
        var cell: TCellCT := fStore.CellForStyle(top + value.Row, left + value.Column);
        cell.V := value.V;
        cell.SetPresent(@cell.V);
        if value.Typed then
        begin
          cell.T := value.T;
          cell.SetPresent(@cell.T);
        end;
      end;
  end;
end;

// the rows' automatic heights dropped when columns move cells or grow a merged area: Excel fits them on open
procedure TCellsHandler.FitAgain;
begin
  if fChange.ByRows then
    Exit;
  var rows: TXlsxRows := fStore.RowList(False);
  var moved: boolean := False;
  for var index: integer := 0 to rows.Count - 1 do
  begin
    var left, right: integer;
    rows.Ends(index, left, right);
    moved := moved or (right >= fChange.First);
  end;
  if not moved and (fChange.Delta > 0) then
    for var area: TArea in fStore.Areas(akMerge) do
      if (area.Left < fChange.First) and (area.Right >= fChange.First) then
        moved := True;
  if not moved then
    Exit;
  rows.FitLater;
  for var index: integer := 0 to rows.Count - 1 do
    if not rows.Waits(index) and rows.MayHoldHeight(index) then
    begin
      var row: TRowCT := rows.Row(index);
      if not row.Present[@row.Ht] or row.CustomHeight then
        Continue;
      fStore.Objects(True);
      row.Clear(@row.Ht);
    end;
end;

procedure TCellsHandler.Apply;
begin
  FitAgain;
  var spills: TArray<TSpill> := LiftSpills;
  ShiftCells;
  PlaceSpills(spills);
end;

// every handler's Plan in order: the first why, '' when none refuses
function TXlsxWalk.Planned: string;
begin
  for var handler: TXlsxHandler in fHandlers do
  begin
    Result := handler.Plan;
    if Result <> '' then
      Exit;
  end;
  Result := '';
end;

procedure TXlsxWalk.Mapped(aLines: TSheetMap);
begin
  for var handler: TXlsxHandler in fHandlers do
  begin
    handler.fChange := fChange;
    handler.fLines := aLines;
  end;
end;

// a part's own relationships part
function RelationshipsOf(const aPart: string): string;
begin
  var slash: integer := aPart.LastIndexOf('/');
  Result := aPart.Substring(0, slash + 1) + '_rels/' + aPart.Substring(slash + 1) + '.rels';
end;

function TSheetHandler.Plan: string;
begin
  fIndex := fBook.SheetIndex(fName);
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fStore.Part) do
    if relationship.&Type.EndsWith(cSlicer) or relationship.&Type.EndsWith(cTimeline) then
      Exit('slicers or timelines, which Calcite does not remove yet');
  Result := '';
end;

// the active sheet deleted: another one active and selected, the views' tabs after it one less
procedure TSheetHandler.ShowAnother;
begin
  var workbook: TWorkbookE := fBook.Package.EditPart<TWorkbookE>(fBook.WorkbookPart);
  var entries: TSheetCTList := workbook.Sheets.Sheet;
  var active: integer := -1;
  for var i := fIndex + 1 to entries.Count - 1 do
    if (active < 0) and (entries[i].State = stssVisible) then
      active := i;
  for var i := fIndex - 1 downto 0 do
    if (active < 0) and (entries[i].State = stssVisible) then
      active := i;
  if fBook.MoveActiveSheet(fIndex, active) then
  begin
    for var sheet: TXlsxWalkSheet in fWalk.fSheets do
      if (sheet <> fSheet) and (fBook.SheetIndex(sheet.fName) = active) then
        sheet.fStore.SetTabSelected(True);
    fBook.SetChartTabSelected(active, True);
  end;
  if workbook.IsPresent('BookViews') then
    for var view: TBookViewCT in workbook.BookViews.WorkbookView do
    begin
      var tab: integer := view.ActiveTab;
      if tab > fIndex then
        Dec(tab);
      if tab <> integer(view.ActiveTab) then
      begin
        view.ActiveTab := tab;
        view.SetPresent(@view.ActiveTab);
      end;
      var first: integer := view.FirstSheet;
      if first > fIndex then
        Dec(first);
      first := Min(first, entries.Count - 2);
      if first <> integer(view.FirstSheet) then
      begin
        view.FirstSheet := first;
        view.SetPresent(@view.FirstSheet);
      end;
    end;
end;

// the pivot caches only its pivot tables use
procedure TSheetHandler.ListCaches(aTo: TList<string>);

  procedure Add(aStore: TXlsxSheet; aList: TList<string>);
  begin
    for var pivot: TRelationshipOoxml in fBook.Package.Relationships(aStore.Part, cPivotTable) do
      for var cache: TRelationshipOoxml in fBook.Package.Relationships(pivot.Part, cPivotCacheDefinition) do
        if not aList.Contains(cache.Part) then
          aList.Add(cache.Part);
  end;

begin
  var used: TList<string> := TList<string>.Create(TIStringComparer.Ordinal);
  try
    for var sheet: TXlsxWalkSheet in fWalk.fSheets do
      if sheet <> fSheet then
        Add(sheet.fStore, used);
    Add(fStore, aTo);
    for var i := aTo.Count - 1 downto 0 do
      if used.Contains(aTo[i]) then
        aTo.Delete(i);
  finally
    used.Free;
  end;
end;

// out of the workbook's list
procedure TSheetHandler.Unlist(aCaches: TList<string>);
begin
  var workbook: TWorkbookE := fBook.Package.EditPart<TWorkbookE>(fBook.WorkbookPart);
  if not workbook.IsPresent('PivotCaches') then
    Exit;
  var list: TPivotCacheCTList := workbook.PivotCaches.PivotCache;
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fBook.WorkbookPart, cPivotCacheDefinition) do
    if aCaches.Contains(relationship.Part) then
      for var i := list.Count - 1 downto 0 do
        if list[i].Id = relationship.Id then
          list.Delete(i);
  if list.Count = 0 then
    workbook.Clear('PivotCaches');
end;

// the parts only the sheet and aCaches lead to: those no other part reaches from the package's root
procedure TSheetHandler.RemoveParts(aCaches: TList<string>);
begin
  var package: TPackageOoxml := fBook.Package;
  var names: TList<string> := TList<string>.Create;
  var parents: TList<string> := TList<string>.Create;
  var found: TDictionary<string, boolean> := TDictionary<string, boolean>.Create(TIStringComparer.Ordinal);
  var reached: TDictionary<string, boolean> := TDictionary<string, boolean>.Create(TIStringComparer.Ordinal);
  var queue: TList<string> := TList<string>.Create;
  try
    names.Add(fStore.Part);
    parents.Add(fBook.WorkbookPart);
    found.Add(fStore.Part, True);
    for var cache: string in aCaches do
    begin
      names.Add(cache);
      parents.Add(fBook.WorkbookPart);
      found.AddOrSetValue(cache, True);
    end;
    var next: integer := 0;
    while next < names.Count do
    begin
      for var relationship: TRelationshipOoxml in package.Relationships(names[next]) do
        if (relationship.Part <> '') and not found.ContainsKey(relationship.Part) then
        begin
          found.Add(relationship.Part, True);
          names.Add(relationship.Part);
          parents.Add(names[next]);
        end;
      Inc(next);
    end;
    queue.Add('');
    next := 0;
    while next < queue.Count do
    begin
      for var relationship: TRelationshipOoxml in package.Relationships(queue[next]) do
        if (relationship.Part <> '') and not reached.ContainsKey(relationship.Part) and
          ((queue[next] <> fBook.WorkbookPart) or (relationship.Part <> fStore.Part) and not aCaches.Contains(relationship.Part)) then
        begin
          reached.Add(relationship.Part, True);
          queue.Add(relationship.Part);
        end;
      Inc(next);
    end;
    for var index := 0 to names.Count - 1 do
      if not reached.ContainsKey(names[index]) then
      begin
        package.RemovePart(names[index], RelationshipsOf(names[index]));
        package.RemovePart(parents[index], names[index]);
      end;
  finally
    queue.Free;
    reached.Free;
    found.Free;
    parents.Free;
    names.Free;
  end;
end;

procedure TSheetHandler.Apply;
begin
  ShowAnother;
  var rows: TXlsxRows := fStore.RowList(False);
  for var index: integer := 0 to rows.Count - 1 do
    for var cell: TCellCT in rows.Row(index).C do
      if (cell.T = stctS) and cell.Present[@cell.V] then
        fBook.SharedStringReleased;
  var caches: TList<string> := TList<string>.Create(TIStringComparer.Ordinal);
  try
    ListCaches(caches);
    Unlist(caches);
    RemoveParts(caches);
  finally
    caches.Free;
  end;
  fBook.Package.Part<TWorkbookE>(fBook.WorkbookPart).Sheets.Sheet.Delete(fIndex);
end;

end.
