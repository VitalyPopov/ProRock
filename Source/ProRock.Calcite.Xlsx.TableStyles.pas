unit ProRock.Calcite.Xlsx.TableStyles;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.SysUtils, System.Generics.Collections, ProRock.Xmlite, ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Calcite.Shift;

type
  TTableStylePart = sttstWholeTable..sttstLastTotalCell;
  TTableStyleParts = set of TTableStylePart;

  // a row or a column of a table: the style's parts it is in, those that start and end with it
  TTableLine = record
    Inside, Starts, Ends: TTableStyleParts;
    procedure Add(aPart: TTableStylePart; aStarts, aEnds: boolean);
    class operator Equal(const aOne, aTwo: TTableLine): boolean;
  end;
  TTableLines = TArray<TTableLine>;

  // the rows (columns) that look the same: the line and the one before it, which shares an edge with it
  TTableLineKind = record
    Line, Before: TTableLine;
  end;

  // what a table's style gives each of its cells
  TTableLook = class
  private
    fStyle: array[TTableStylePart] of TDxfCT; // nil: the style does not say; a built-in style's are ours
    fSizes: array[TTableStylePart] of integer; // a stripe's rows (columns)
    fOwned, fLooks: TObjectList<TDxfCT>;
    fRowKinds, fColumnKinds: TArray<TTableLineKind>;
    fRows, fColumns: TArray<integer>; // each line's kind
    fTop, fLeft: integer;

    function ReadBuiltIn(const aName: string): boolean;
    procedure ReadOwn(aStyles: TStyleSheetE; const aName: string);
    procedure AddStripes(var aLines: TTableLines; aFrom, aTo, aFirst: integer; aOne, aTwo: TTableStylePart;
      const aHidden: TFunc<integer, boolean>);
    function RowLines(const aTable: TJoinedPart; aStripes: boolean; const aHidden: TFunc<integer, boolean>): TTableLines;
    function ColumnLines(const aTable: TJoinedPart; aInfo: TTableStyleInfoCT; const aHidden: TFunc<integer, boolean>): TTableLines;
    class procedure FindKinds(const aLines: TTableLines; out aKinds: TArray<TTableLineKind>; out aIndexes: TArray<integer>); static;
    class procedure Take<T: TXmlite, constructor>(aFrom, aTo: TXmliteList<T>); static;
    // the font and the fill aDxf names in place of aLook's, the fill as a cell has it
    class procedure Lay(aDxf, aLook: TDxfCT); static;
    function MakeLook(const aRow, aColumn: TTableLineKind): TDxfCT;
  public
    // the style aName (its own spelling) over aTable; aHidden: a sheet's row (column) is not shown
    constructor Create(aStyles: TStyleSheetE; const aName: string; aInfo: TTableStyleInfoCT; const aTable: TJoinedPart;
      const aHiddenRow, aHiddenColumn: TFunc<integer, boolean>);
    destructor Destroy; override;

    // the format for a cell without its own, as a cell has it; an edge between two cells is in the lower's, the right's
    function At(aRow, aColumn: integer): TDxfCT;
    // aDxfs, a later one over an earlier, as one format in a cell's form; the caller's
    class function Joined(const aDxfs: TArray<TDxfCT>): TDxfCT; static;
    // aName in Excel's spelling when it is one of its 60 styles; '' - none
    class function BuiltIn(const aName: string): string; static;
  end;

implementation

uses System.Math, System.StrUtils;

type
  TEdgeSide = (esLeft, esRight, esTop, esBottom, esVertical, esHorizontal);

  // a run of built-in styles alike but for a color: A, theme color 1 in the first style, then an accent each
  TStyleFamily = record
    Kind: string;
    First, Count: integer;
    // part: format; ... Black: those the first style has otherwise. Colors: a theme's number or A, B with a tint in percent
    Parts, Black: string;
  end;

const
  cParts: array[sttstWholeTable..sttstSecondColumnStripe] of string = ('whole', 'header', 'totals', 'first', 'last', 'rows', 'rows2',
    'columns', 'columns2');
  // a later one over an earlier
  cOrder: array[0..12] of TTableStylePart = (sttstWholeTable, sttstFirstColumnStripe, sttstSecondColumnStripe, sttstFirstRowStripe,
    sttstSecondRowStripe, sttstLastColumn, sttstFirstColumn, sttstHeaderRow, sttstTotalRow, sttstFirstHeaderCell, sttstLastHeaderCell,
    sttstFirstTotalCell, sttstLastTotalCell);
  cSides: array[TEdgeSide] of string = ('Left', 'Right', 'Top', 'Bottom', 'Vertical', 'Horizontal');
  cAutomaticIndex = 64;

  {$REGION 'the built-in styles'}
  cFamilies: array[0..8] of TStyleFamily = (
    (Kind: 'Light'; First: 1; Count: 7;
      Parts: 'whole: text A-25, top thin A, bottom thin A;' +
        'header: bold, text A-25, bottom thin A;' +
        'totals: bold, text A-25, top thin A;' +
        'first: bold, text A-25;' +
        'last: bold, text A-25;' +
        'rows: fill A+80;' +
        'columns: fill A+80';
      Black: 'whole: text 1, top thin 1, bottom thin 1;' +
        'header: bold, text 1, bottom thin 1;' +
        'totals: bold, text 1, top thin 1;' +
        'first: bold, text 1;' +
        'last: bold, text 1;' +
        'rows: fill 0-15;' +
        'columns: fill 0-15'),
    (Kind: 'Light'; First: 8; Count: 7;
      Parts: 'whole: text 1, left thin A, right thin A, top thin A, bottom thin A;' +
        'header: bold, text 0, fill A;' +
        'totals: bold, text 1, top double A;' +
        'first: bold, text 1;' +
        'last: bold, text 1;' +
        'rows: top thin A;' +
        'rows2: top thin A;' +
        'columns: left thin A;' +
        'columns2: left thin A';
      Black: ''),
    (Kind: 'Light'; First: 15; Count: 7;
      Parts: 'whole: text 1, left thin A, right thin A, top thin A, bottom thin A, vertical thin A, horizontal thin A;' +
        'header: bold, text 1, bottom medium A;' +
        'totals: bold, text 1, top double A;' +
        'first: bold, text 1;' +
        'last: bold, text 1;' +
        'rows: fill A+80;' +
        'columns: fill A+80';
      Black: 'rows: fill 0-15;' +
        'columns: fill 0-15'),
    (Kind: 'Medium'; First: 1; Count: 7;
      Parts: 'whole: text 1, left thin A+40, right thin A+40, top thin A+40, bottom thin A+40, horizontal thin A+40;' +
        'header: bold, text 0, fill A;' +
        'totals: bold, text 1, top double A;' +
        'first: bold, text 1;' +
        'last: bold, text 1;' +
        'rows: fill A+80;' +
        'columns: fill A+80';
      Black: 'whole: text 1, left thin 1, right thin 1, top thin 1, bottom thin 1, horizontal thin 1;' +
        'rows: fill 0-15;' +
        'columns: fill 0-15'),
    (Kind: 'Medium'; First: 8; Count: 7;
      Parts: 'whole: text 1, fill A+80, vertical thin 0, horizontal thin 0;' +
        'header: bold, text 0, fill A, bottom thick 0;' +
        'totals: bold, text 0, fill A, top thick 0;' +
        'first: bold, text 0, fill A;' +
        'last: bold, text 0, fill A;' +
        'rows: fill A+60;' +
        'columns: fill A+60';
      Black: 'whole: text 1, fill 0-15, vertical thin 0, horizontal thin 0;' +
        'rows: fill 0-35;' +
        'columns: fill 0-35'),
    (Kind: 'Medium'; First: 15; Count: 7;
      Parts: 'whole: text 1, top medium 1, bottom medium 1;' +
        'header: bold, text 0, fill A, bottom medium 1;' +
        'totals: top double 1;' +
        'first: bold, text 0, fill A;' +
        'last: bold, text 0, fill A;' +
        'rows: fill 0-15;' +
        'columns: fill 0-15';
      Black: 'whole: text 1, left thin 1, right thin 1, top medium 1, bottom medium 1, vertical thin 1, horizontal thin 1'),
    (Kind: 'Medium'; First: 22; Count: 7;
      Parts: 'whole: text 1, fill A+80, left thin A+40, right thin A+40, top thin A+40, bottom thin A+40, ' +
          'vertical thin A+40, horizontal thin A+40;' +
        'header: bold, text 1;' +
        'totals: bold, text 1, top medium A;' +
        'first: bold, text 1;' +
        'last: bold, text 1;' +
        'rows: fill A+60;' +
        'columns: fill A+60';
      Black: 'whole: text 1, fill 0-15, left thin 1, right thin 1, top thin 1, bottom thin 1, vertical thin 1, horizontal thin 1;' +
        'rows: fill 0-35;' +
        'columns: fill 0-35'),
    (Kind: 'Dark'; First: 1; Count: 7;
      Parts: 'whole: text 0, fill A;' +
        'header: bold, text 0, fill 1, bottom medium 0;' +
        'totals: bold, text 0, fill A-50, top medium 0;' +
        'first: bold, text 0, fill A-25, right medium 0;' +
        'last: bold, text 0, fill A-25, left medium 0;' +
        'rows: fill A-25;' +
        'columns: fill A-25';
      Black: 'whole: text 0, fill 1+45;' +
        'totals: bold, text 0, fill 1+15, top medium 0;' +
        'first: bold, text 0, fill 1+25, right medium 0;' +
        'last: bold, text 0, fill 1+25, left medium 0;' +
        'rows: fill 1+25;' +
        'columns: fill 1+25'),
    (Kind: 'Dark'; First: 8; Count: 4;
      Parts: 'whole: fill A+80;' +
        'header: text 0, fill B;' +
        'totals: bold, text 1, top double 1;' +
        'first: bold, text 1;' +
        'last: bold, text 1;' +
        'rows: fill A+60;' +
        'columns: fill A+60';
      Black: 'whole: fill 0-15;' +
        'rows: fill 0-35;' +
        'columns: fill 0-35')
  );
  {$ENDREGION}

{$REGION 'a border''s sides, the built-in styles'' text'}

function SideOf(aBorder: TBorderCT; aSide: TEdgeSide): TBorderPrCT;
begin
  case aSide of
    esLeft: Result := aBorder.Left;
    esRight: Result := aBorder.Right;
    esTop: Result := aBorder.Top;
    esBottom: Result := aBorder.Bottom;
    esVertical: Result := aBorder.Vertical;
  else
    Result := aBorder.Horizontal;
  end;
end;

// 'A-25' and the like; aAccent the theme color A stands for, B the next one or with the black style A's
procedure ReadColor(const aText: string; aAccent: integer; aColor: TColorCT);
begin
  case aText[1] of
    'A': aColor.Theme := aAccent;
    'B': aColor.Theme := aAccent + Ord(aAccent > 1);
  else
    aColor.Theme := Ord(aText[1]) - Ord('0');
  end;
  aColor.SetPresent(@aColor.Theme);
  var percent: integer := StrToIntDef(aText.Substring(1), 0);
  if percent <> 0 then
    aColor.Tint := (percent * 32767 div 100) / 32767; // Excel's steps
end;

// 'bold, text 0, fill A+80, top thin A'
function ReadLook(const aText: string; aAccent: integer): TDxfCT;
begin
  Result := TDxfCT.Create;
  for var item: string in aText.Split([',']) do
  begin
    var words: TArray<string> := item.Trim.Split([' ']);
    if words[0] = 'bold' then
    begin
      var bold: TBooleanPropertyCT := TBooleanPropertyCT.Create;
      Result.Font.B.Add(bold);
    end
    else if words[0] = 'text' then
    begin
      var color: TColorCT := TColorCT.Create;
      Result.Font.Color.Add(color);
      ReadColor(words[1], aAccent, color);
    end
    else if words[0] = 'fill' then
      ReadColor(words[1], aAccent, Result.Fill.PatternFill.BgColor)
    else
      for var side: TEdgeSide := Low(TEdgeSide) to High(TEdgeSide) do
        if SameText(words[0], cSides[side]) then
        begin
          var line: TBorderPrCT := SideOf(Result.Border, side);
          line.Style := TBorderStyleST(IndexText(words[1], ['none', 'thin', 'medium', 'dashed', 'dotted', 'thick', 'double']));
          ReadColor(words[2], aAccent, line.Color);
        end;
  end;
end;

// aName's family and its number in it, from 0
function FindFamily(const aName: string; out aFamily: TStyleFamily; out aIndex: integer): boolean;
begin
  for var family: TStyleFamily in cFamilies do
    for var index: integer := 0 to family.Count - 1 do
      if SameText(aName, Format('TableStyle%s%d', [family.Kind, family.First + index])) then
      begin
        aFamily := family;
        aIndex := index;
        Exit(True);
      end;
  Result := False;
end;

{$ENDREGION}

{ TTableLine }

procedure TTableLine.Add(aPart: TTableStylePart; aStarts, aEnds: boolean);
begin
  Include(Inside, aPart);
  if aStarts then
    Include(Starts, aPart);
  if aEnds then
    Include(Ends, aPart);
end;

class operator TTableLine.Equal(const aOne, aTwo: TTableLine): boolean;
begin
  Result := (aOne.Inside = aTwo.Inside) and (aOne.Starts = aTwo.Starts) and (aOne.Ends = aTwo.Ends);
end;

{ TTableLook }

constructor TTableLook.Create(aStyles: TStyleSheetE; const aName: string; aInfo: TTableStyleInfoCT; const aTable: TJoinedPart;
  const aHiddenRow, aHiddenColumn: TFunc<integer, boolean>);
begin
  inherited Create;
  fOwned := TObjectList<TDxfCT>.Create;
  fLooks := TObjectList<TDxfCT>.Create;
  for var part: TTableStylePart := Low(TTableStylePart) to High(TTableStylePart) do
    fSizes[part] := 1;
  if not ReadBuiltIn(aName) and (aStyles <> nil) then
    ReadOwn(aStyles, aName);
  fTop := aTable.Top;
  fLeft := aTable.Left;
  FindKinds(RowLines(aTable, aInfo.ShowRowStripes, aHiddenRow), fRowKinds, fRows);
  FindKinds(ColumnLines(aTable, aInfo, aHiddenColumn), fColumnKinds, fColumns);
  fLooks.Count := Length(fRowKinds) * Length(fColumnKinds);
end;

destructor TTableLook.Destroy;
begin
  fLooks.Free;
  fOwned.Free;
  inherited;
end;

class function TTableLook.BuiltIn(const aName: string): string;
begin
  var family: TStyleFamily;
  var index: integer;
  Result := '';
  if FindFamily(aName, family, index) then
    Result := Format('TableStyle%s%d', [family.Kind, family.First + index]);
end;

function TTableLook.ReadBuiltIn(const aName: string): boolean;

  procedure ReadParts(const aText: string; aAccent: integer);
  begin
    for var line: string in aText.Split([';'], TStringSplitOptions.ExcludeEmpty) do
    begin
      var colon: integer := line.IndexOf(':');
      var part: TTableStylePart := TTableStylePart(IndexStr(line.Substring(0, colon).Trim, cParts));
      fStyle[part] := ReadLook(line.Substring(colon + 1), aAccent);
      fOwned.Add(fStyle[part]);
    end;
  end;

begin
  var family: TStyleFamily;
  var index: integer;
  Result := FindFamily(aName, family, index);
  if not Result then
    Exit;
  if index = 0 then
  begin
    ReadParts(family.Parts, 1);
    ReadParts(family.Black, 1);
  end
  else if family.Parts.Contains(' B') then // two accents a style
    ReadParts(family.Parts, 2 + 2 * index)
  else
    ReadParts(family.Parts, 3 + index);
end;

// a style of the workbook's own
procedure TTableLook.ReadOwn(aStyles: TStyleSheetE; const aName: string);
begin
  if not aStyles.IsPresent('TableStyles') or not aStyles.IsPresent('Dxfs') then
    Exit;
  for var style: TTableStyleCT in aStyles.TableStyles.TableStyle do
    if style.Name = aName then
    begin
      for var element: TTableStyleElementCT in style.TableStyleElement do
        if (element.&Type <= High(TTableStylePart)) and element.Present[@element.DxfId] and
          (element.DxfId < cardinal(aStyles.Dxfs.Dxf.Count)) then
        begin
          fStyle[element.&Type] := aStyles.Dxfs.Dxf[element.DxfId];
          fSizes[element.&Type] := Max(1, element.Size);
        end;
      Exit;
    end;
end;

// the lines aFrom..aTo in stripes of aOne and aTwo by turns; a hidden one is in none and not counted. aFirst: the first line on the sheet
procedure TTableLook.AddStripes(var aLines: TTableLines; aFrom, aTo, aFirst: integer; aOne, aTwo: TTableStylePart;
  const aHidden: TFunc<integer, boolean>);
begin
  var place: integer := 0; // in the pair of stripes
  var last: integer := -1;
  for var index: integer := aFrom to aTo do
    if not aHidden(aFirst + index) then
    begin
      if place < fSizes[aOne] then
        aLines[index].Add(aOne, place = 0, place = fSizes[aOne] - 1)
      else
        aLines[index].Add(aTwo, place = fSizes[aOne], place = fSizes[aOne] + fSizes[aTwo] - 1);
      place := (place + 1) mod (fSizes[aOne] + fSizes[aTwo]);
      last := index;
    end;
  if last >= 0 then
    aLines[last].Ends := aLines[last].Ends + aLines[last].Inside * [aOne, aTwo]; // cut short by the table's end
end;

function TTableLook.RowLines(const aTable: TJoinedPart; aStripes: boolean; const aHidden: TFunc<integer, boolean>): TTableLines;
begin
  SetLength(Result, aTable.Bottom - aTable.Top + 1);
  var last: integer := High(Result);
  for var index: integer := 0 to last do
  begin
    for var part: TTableStylePart in [sttstWholeTable, sttstFirstColumn, sttstLastColumn] do
      Result[index].Add(part, index = 0, index = last);
    var row: integer := aTable.Top + index;
    if (row >= aTable.DataTop) and (row <= aTable.DataBottom) then
      for var part: TTableStylePart in [sttstFirstColumnStripe, sttstSecondColumnStripe] do
        Result[index].Add(part, row = aTable.DataTop, row = aTable.DataBottom);
  end;
  if aTable.Top < aTable.DataTop then
    for var part: TTableStylePart in [sttstHeaderRow, sttstFirstHeaderCell, sttstLastHeaderCell] do
      Result[0].Add(part, True, True);
  if aTable.Bottom > aTable.DataBottom then
    for var part: TTableStylePart in [sttstTotalRow, sttstFirstTotalCell, sttstLastTotalCell] do
      Result[last].Add(part, True, True);
  if aStripes then
    AddStripes(Result, aTable.DataTop - aTable.Top, aTable.DataBottom - aTable.Top, aTable.Top, sttstFirstRowStripe, sttstSecondRowStripe,
      aHidden);
end;

function TTableLook.ColumnLines(const aTable: TJoinedPart; aInfo: TTableStyleInfoCT; const aHidden: TFunc<integer, boolean>):
  TTableLines;
begin
  SetLength(Result, aTable.Right - aTable.Left + 1);
  var last: integer := High(Result);
  for var index: integer := 0 to last do
    for var part: TTableStylePart in [sttstWholeTable, sttstHeaderRow, sttstTotalRow, sttstFirstRowStripe, sttstSecondRowStripe] do
      Result[index].Add(part, index = 0, index = last);
  if aInfo.ShowFirstColumn then
    for var part: TTableStylePart in [sttstFirstColumn, sttstFirstHeaderCell, sttstFirstTotalCell] do
      Result[0].Add(part, True, True);
  if aInfo.ShowLastColumn then
    for var part: TTableStylePart in [sttstLastColumn, sttstLastHeaderCell, sttstLastTotalCell] do
      Result[last].Add(part, True, True);
  if aInfo.ShowColumnStripes then
    AddStripes(Result, 0, last, aTable.Left, sttstFirstColumnStripe, sttstSecondColumnStripe, aHidden);
end;

// aLines' different ones, a line's with the one before it; a table has few whatever its size
class procedure TTableLook.FindKinds(const aLines: TTableLines; out aKinds: TArray<TTableLineKind>; out aIndexes: TArray<integer>);
begin
  aKinds := nil;
  SetLength(aIndexes, Length(aLines));
  var kind: TTableLineKind := Default(TTableLineKind);
  for var index: integer := 0 to High(aLines) do
  begin
    kind.Before := kind.Line;
    kind.Line := aLines[index];
    var found: integer := 0;
    while (found < Length(aKinds)) and not ((aKinds[found].Line = kind.Line) and (aKinds[found].Before = kind.Before)) do
      Inc(found);
    if found = Length(aKinds) then
      aKinds := aKinds + [kind];
    aIndexes[index] := found;
  end;
end;

function TTableLook.At(aRow, aColumn: integer): TDxfCT;
begin
  var row: integer := fRows[aRow - fTop];
  var column: integer := fColumns[aColumn - fLeft];
  var index: integer := row * Length(fColumnKinds) + column;
  if fLooks[index] = nil then
    fLooks[index] := MakeLook(fRowKinds[row], fColumnKinds[column]);
  Result := fLooks[index];
end;

// a font's property, when aFrom says it, in place of aTo's
class procedure TTableLook.Take<T>(aFrom, aTo: TXmliteList<T>);
begin
  if aFrom.Count = 0 then
    Exit;
  aTo.Clear;
  aTo.Add(aFrom[0].Clone<T>);
end;

class procedure TTableLook.Lay(aDxf, aLook: TDxfCT);
begin
  if aDxf.IsPresent('Font') then
  begin
    var font: TFontCT := aDxf.Font;
    if font.Name.Count > 0 then
    begin // these three tell of the name: another's would show another font
      aLook.Font.Scheme.Clear;
      aLook.Font.Charset.Clear;
      aLook.Font.Family.Clear;
    end;
    Take<TFontNameCT>(font.Name, aLook.Font.Name);
    Take<TFontSchemeCT>(font.Scheme, aLook.Font.Scheme);
    Take<TIntPropertyCT>(font.Charset, aLook.Font.Charset);
    Take<TFontFamilyCT>(font.Family, aLook.Font.Family);
    Take<TFontSizeCT>(font.Sz, aLook.Font.Sz);
    Take<TColorCT>(font.Color, aLook.Font.Color);
    Take<TBooleanPropertyCT>(font.B, aLook.Font.B);
    Take<TBooleanPropertyCT>(font.I, aLook.Font.I);
    Take<TBooleanPropertyCT>(font.Strike, aLook.Font.Strike);
    Take<TUnderlinePropertyCT>(font.U, aLook.Font.U);
  end;
  if not aDxf.IsPresent('Fill') then
    Exit;
  // no pattern type is solid, and a solid one's color is the background
  var pattern: TPatternFillCT := nil;
  if aDxf.Fill.IsPresent('PatternFill') then
    pattern := aDxf.Fill.PatternFill;
  var solid: boolean := (pattern <> nil) and (not pattern.Present[@pattern.PatternType] or (pattern.PatternType = stptbSolid));
  if solid and (not pattern.IsPresent('BgColor') or pattern.BgColor.Auto) then
    Exit;
  aLook.Fill.Assign(aDxf.Fill);
  if not solid then
    Exit;
  aLook.Fill.PatternFill.PatternType := stptbSolid;
  aLook.Fill.PatternFill.FgColor.Assign(pattern.BgColor);
  aLook.Fill.PatternFill.BgColor.Clear;
  aLook.Fill.PatternFill.BgColor.Indexed := cAutomaticIndex;
end;

class function TTableLook.Joined(const aDxfs: TArray<TDxfCT>): TDxfCT;
begin
  Result := TDxfCT.Create;
  for var dxf: TDxfCT in aDxfs do
  begin
    Lay(dxf, Result);
    if dxf.IsPresent('NumFmt') then
      Result.NumFmt.Assign(dxf.NumFmt);
    if dxf.IsPresent('Alignment') then
    begin
      var named: TCellAlignmentCT := dxf.Alignment;
      var alignment: TCellAlignmentCT := Result.Alignment;
      if named.Present[@named.Horizontal] then
      begin
        alignment.Horizontal := named.Horizontal;
        alignment.SetPresent(@alignment.Horizontal);
      end;
      if named.Present[@named.Vertical] then
      begin
        alignment.Vertical := named.Vertical;
        alignment.SetPresent(@alignment.Vertical);
      end;
      if named.Present[@named.WrapText] then
      begin
        alignment.WrapText := named.WrapText;
        alignment.SetPresent(@alignment.WrapText);
      end;
    end;
    if dxf.IsPresent('Border') then
      for var side: TEdgeSide := esLeft to esBottom do
        if dxf.Border.IsPresent(cSides[side]) and SideOf(dxf.Border, side).Present[@SideOf(dxf.Border, side).Style] then
          SideOf(Result.Border, side).Assign(SideOf(dxf.Border, side));
  end;
end;

function TTableLook.MakeLook(const aRow, aColumn: TTableLineKind): TDxfCT;
var
  look: TDxfCT;

  // the side aOuter at the part's end, aInner within it
  procedure TakeSide(aPart: TTableStylePart; const aRowOf, aColumnOf: TTableLine; const aEnds: TTableStyleParts;
    aOuter, aInner, aTo: TEdgeSide);
  begin
    if not (aPart in aRowOf.Inside * aColumnOf.Inside) or not fStyle[aPart].IsPresent('Border') then
      Exit;
    var side: TEdgeSide := aInner;
    if aPart in aEnds then
      side := aOuter;
    if not fStyle[aPart].Border.IsPresent(cSides[side]) then
      Exit;
    var line: TBorderPrCT := SideOf(fStyle[aPart].Border, side);
    if line.Present[@line.Style] then
      SideOf(look.Border, aTo).Assign(line);
  end;

begin
  look := TDxfCT.Create;
  Result := look;
  for var part: TTableStylePart in cOrder do
  begin
    if fStyle[part] = nil then
      Continue;
    if part in aRow.Line.Inside * aColumn.Line.Inside then
      Lay(fStyle[part], look);
    // the neighbour's line, then the cell's own over it
    TakeSide(part, aRow.Before, aColumn.Line, aRow.Before.Ends, esBottom, esHorizontal, esTop);
    TakeSide(part, aRow.Line, aColumn.Line, aRow.Line.Starts, esTop, esHorizontal, esTop);
    TakeSide(part, aRow.Line, aColumn.Before, aColumn.Before.Ends, esRight, esVertical, esLeft);
    TakeSide(part, aRow.Line, aColumn.Line, aColumn.Line.Starts, esLeft, esVertical, esLeft);
    if sttstWholeTable in aRow.Line.Ends then
      TakeSide(part, aRow.Line, aColumn.Line, aRow.Line.Ends, esBottom, esHorizontal, esBottom);
    if sttstWholeTable in aColumn.Line.Ends then
      TakeSide(part, aRow.Line, aColumn.Line, aColumn.Line.Ends, esRight, esVertical, esRight);
  end;
end;

end.
