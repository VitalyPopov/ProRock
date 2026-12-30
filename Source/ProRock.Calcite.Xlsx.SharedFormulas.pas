unit ProRock.Calcite.Xlsx.SharedFormulas;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.Generics.Collections, ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Calcite.Utility, ProRock.Calcite.Shift,
  ProRock.Calcite.Formulas;

type
  // whether a formula of the file is asked for
  TFormulaTest = function(const aText: string): boolean of object;

  // a cell of a shared formula, where it stands, its text there
  TSharedCell = record
    Cell: TCellCT;
    Row, Column: integer;
    Text: string;
  end;

  // a sheet's shared formulas while its lines move: as the file has them, whether their rows are read or not
  TSharedFormulas = class
  private type
    TText = function(const aText: string): string of object;
    TGroup = record
      Text: string;
      Row, Column: integer; // its first cell's
      Area: TArea; // Top 0: no first cell seen
      Cells: TArea; // around those seen
    end;
  private
    fGroups: TDictionary<cardinal, TGroup>;
    fLines: TSheetMap;
    fNow: TText;
    fWait, fRefused: boolean;
    function Filled(const aGroup: TGroup; aRow, aColumn: integer): string;
  public
    // the sheet's lines since the file, borrowed; aNow: a formula of the file as it is now
    constructor Create(aLines: TSheetMap; const aNow: TText);
    destructor Destroy; override;
    procedure Clear;
    // the first look, before a line moved: a cell of one, aText decoded, '' and no aRef but for the first
    procedure Add(aIndex: cardinal; const aText, aRef: string; aRow, aColumn: integer);
    // they cannot wait, whatever is added
    procedure Refuse;
    // all were added; False: they cannot wait, else aLastRow, aLastColumn are raised to where their ranges end
    function Looked(var aLastRow, aLastColumn: integer): boolean;
    // the text of the cell that stands there now
    function TextAt(aIndex: cardinal; aRow, aColumn: integer): string;
    function Holds(aIndex: cardinal; aRow, aColumn: integer): boolean;
    // aTest wants one, nil: all
    function Asked(const aTest: TFormulaTest): boolean;
    // aMap, a table's own delete, may take a reference of one that is not the table's
    function MayLose(const aMap: TFormulaMap): boolean;
    // the end of the wait, aCells are all that are left: written as they are now, aShare False: each a text of its own;
    // aFirsts: the rows of the first cells written; False: none changed
    function Settle(const aCells: TArray<TSharedCell>; aShare: boolean; out aFirsts: TArray<integer>): boolean;
    property Wait: boolean read fWait;
  end;

// one shared formula's cells with their texts, as one while they fill from the first one's, else a formula each;
// aArea: what it fills, Top 0 none; the first cell's row, 0: not shared
function WriteSharedCells(const aCells: TArray<TSharedCell>; const aArea: TArea): integer;

implementation

uses System.SysUtils, System.Math, ProRock.Calcite.Xlsx;

const
  cGone = '#REF!';

function WriteSharedCells(const aCells: TArray<TSharedCell>; const aArea: TArea): integer;
begin
  Result := 0;
  if aCells = nil then
    Exit;
  var first: TSharedCell := aCells[0];
  var shared: boolean := (aArea.Top > 0) and not first.Text.Contains(cGone);
  for var member: TSharedCell in aCells do
  begin
    var filled, why: string;
    shared := shared and FillFormula(first.Text, member.Row - first.Row, member.Column - first.Column, filled, why) and
      (filled = member.Text);
  end;
  for var member: TSharedCell in aCells do
  begin
    var formula: TCellFormulaCT := member.Cell.F;
    formula.Clear('Ref');
    formula.XmlValue := '';
    if shared and (member.Cell <> first.Cell) then
      Continue;
    formula.XmlValue := EncodeText(member.Text);
    if shared then
    begin
      formula.Ref := aArea.CellsAddress;
      Continue;
    end;
    formula.Clear('T');
    formula.Clear('Si');
  end;
  if shared then
    Result := first.Row;
end;

{ TSharedFormulas }

constructor TSharedFormulas.Create(aLines: TSheetMap; const aNow: TText);
begin
  inherited Create;
  fGroups := TDictionary<cardinal, TGroup>.Create;
  fLines := aLines;
  fNow := aNow;
end;

destructor TSharedFormulas.Destroy;
begin
  fGroups.Free;
  inherited;
end;

procedure TSharedFormulas.Clear;
begin
  fGroups.Clear;
  fWait := False;
  fRefused := False;
end;

procedure TSharedFormulas.Refuse;
begin
  fRefused := True;
end;

procedure TSharedFormulas.Add(aIndex: cardinal; const aText, aRef: string; aRow, aColumn: integer);
begin
  var group: TGroup;
  if fGroups.TryGetValue(aIndex, group) then
    group.Cells := TArea.Make(Min(group.Cells.Top, aRow), Min(group.Cells.Left, aColumn), Max(group.Cells.Bottom, aRow),
      Max(group.Cells.Right, aColumn))
  else
  begin
    group := Default(TGroup);
    group.Cells := TArea.Make(aRow, aColumn, aRow, aColumn);
  end;
  if aRef <> '' then
  begin
    fRefused := fRefused or (group.Area.Top > 0) or (aText = '') or not TArea.TryParse(aRef, group.Area);
    group.Text := aText;
    group.Row := aRow;
    group.Column := aColumn;
  end
  else
    fRefused := fRefused or (aText <> '');
  fGroups.AddOrSetValue(aIndex, group);
end;

function TSharedFormulas.Filled(const aGroup: TGroup; aRow, aColumn: integer): string;
begin
  var why: string;
  FillFormula(aGroup.Text, aRow - aGroup.Row, aColumn - aGroup.Column, Result, why);
end;

function TSharedFormulas.Looked(var aLastRow, aLastColumn: integer): boolean;

  // a range ends furthest in the area's last cell; one over every line there alone: in the cell before
  function MayWaitAll(const aGroup: TGroup; var aRow, aColumn: integer): boolean;
  begin
    var last: string := Filled(aGroup, aGroup.Area.Bottom, aGroup.Area.Right);
    Result := (aGroup.Area.Top = aGroup.Row) and (aGroup.Area.Left = aGroup.Column) and
      (aGroup.Cells.Top >= aGroup.Area.Top) and (aGroup.Cells.Left >= aGroup.Area.Left) and
      (aGroup.Cells.Bottom <= aGroup.Area.Bottom) and (aGroup.Cells.Right <= aGroup.Area.Right) and
      (aGroup.Text.IndexOf(#13) < 0) and (aGroup.Text.Contains(cGone) or not last.Contains(cGone)) and
      MayWait(last, aRow, aColumn) and MayWait(Filled(aGroup, Max(aGroup.Area.Bottom - 1, aGroup.Row),
      Max(aGroup.Area.Right - 1, aGroup.Column)), aRow, aColumn);
  end;

begin
  var row: integer := aLastRow;
  var column: integer := aLastColumn;
  for var group: TGroup in fGroups.Values do
    fRefused := fRefused or not MayWaitAll(group, row, column);
  Result := not fRefused;
  fWait := Result and (fGroups.Count > 0);
  if not fWait then
    fGroups.Clear;
  if not Result then
    Exit;
  aLastRow := row;
  aLastColumn := column;
end;

function TSharedFormulas.TextAt(aIndex: cardinal; aRow, aColumn: integer): string;
begin
  var group: TGroup;
  if fGroups.TryGetValue(aIndex, group) then
    Result := fNow(Filled(group, fLines.Rows.InFile(aRow), fLines.Columns.InFile(aColumn)))
  else
    Result := '';
end;

function TSharedFormulas.Holds(aIndex: cardinal; aRow, aColumn: integer): boolean;
begin
  var group: TGroup;
  Result := fGroups.TryGetValue(aIndex, group) and
    group.Cells.Holds(fLines.Rows.InFile(aRow), fLines.Columns.InFile(aColumn));
end;

function TSharedFormulas.Asked(const aTest: TFormulaTest): boolean;
begin
  Result := fWait and not Assigned(aTest);
  if Result or not fWait then
    Exit;
  for var group: TGroup in fGroups.Values do
    if aTest(group.Text) then
      Exit(True);
end;

function TSharedFormulas.MayLose(const aMap: TFormulaMap): boolean;
begin
  Result := False;
  if not fWait then
    Exit;
  for var group: TGroup in fGroups.Values do
  begin
    var first: string := fNow(group.Text);
    var last: string := fNow(Filled(group, group.Area.Bottom, group.Area.Right));
    // TRAP: a reference both ends lost before may still stand in the cells between
    if first.Contains(cGone) or last.Contains(cGone) or ProRock.Calcite.Formulas.MayLose(first, last, aMap) then
      Exit(True);
  end;
end;

function TSharedFormulas.Settle(const aCells: TArray<TSharedCell>; aShare: boolean; out aFirsts: TArray<integer>): boolean;
begin
  Result := False;
  aFirsts := nil;
  var members: TObjectDictionary<cardinal, TList<TSharedCell>> := TObjectDictionary<cardinal, TList<TSharedCell>>.Create([doOwnsValues]);
  try
    for var found: TSharedCell in aCells do
    begin
      var index: cardinal := found.Cell.F.Si;
      var cells: TList<TSharedCell>;
      if not members.TryGetValue(index, cells) then
      begin
        cells := TList<TSharedCell>.Create;
        members.Add(index, cells);
      end;
      var member: TSharedCell := found;
      member.Text := TextAt(index, found.Row, found.Column);
      cells.Add(member);
    end;
    for var pair: TPair<cardinal, TList<TSharedCell>> in members do
    begin
      var group: TGroup := fGroups[pair.Key];
      var area: TArea := group.Area;
      if not aShare or not fLines.Moved(area, TAreaRule.arMerged) then
        area := Default(TArea);
      var changed: boolean := (area.Top <> group.Area.Top) or (area.Left <> group.Area.Left) or
        (area.Bottom <> group.Area.Bottom) or (area.Right <> group.Area.Right);
      var hasFirst: boolean := False; // gone, its text is another cell's now, whatever else stayed
      for var member: TSharedCell in pair.Value do
      begin
        var row: integer := fLines.Rows.InFile(member.Row);
        var column: integer := fLines.Columns.InFile(member.Column);
        hasFirst := hasFirst or (row = group.Row) and (column = group.Column);
        changed := changed or (row <> member.Row) or (column <> member.Column) or (member.Text <> Filled(group, row, column));
      end;
      if hasFirst and not changed then
        Continue;
      Result := True;
      var first: integer := WriteSharedCells(pair.Value.ToArray, area);
      if first > 0 then
        aFirsts := aFirsts + [first];
    end;
  finally
    members.Free;
  end;
  Clear;
end;

end.
