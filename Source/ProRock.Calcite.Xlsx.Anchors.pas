unit ProRock.Calcite.Xlsx.Anchors;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.Generics.Collections, ProRock.Xmlite, ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Xmlite.Schema.Ooxml.DmlSheet,
  ProRock.Xmlite.Schema.Ooxml.Vml, ProRock.Xmlite.Schema.Ooxml.VmlExcel, ProRock.Calcite.Xlsx, ProRock.Calcite.Xlsx.Sheet;

type
  // the sheet's rows or columns as drawings place objects on them, in EMUs, from 0
  TAxis = class
  private
    fDefault: Int64;
    fSizes: TList<TPair<integer, Int64>>; // the rows or columns (from 1) of another size, in order
  public
    constructor Create(aStore: TXlsxSheet; aByRows: boolean);
    destructor Destroy; override;
    function Start(aIndex: integer): Int64;
    procedure Find(aPosition: Int64; out aIndex: integer; out aOffset: Int64);
  end;

  // a control or a camera picture in a group of the drawing
  TGroupedShape = record
    Shape: string; // its number
    Starts, Ends: array[boolean] of Double; // by rows or not: its share of the group's place, from its start 0 to its end 1; NaN: not read
  end;

  // an anchor of the drawing in an element kept as read (mc:AlternateContent): a control's, a camera picture's, an embedded object's
  TWrappedAnchor = record
    Shape: string; // its shape's number in the VML drawing and the sheet's list; '': a group
    Group: TArray<TGroupedShape>;
    Anchor: TXmlite; // TTwoCellAnchorCT or TOneCellAnchorCT, its place alone; the caller's
  end;

  // where such objects stand besides the drawing, by their shapes' numbers: the sheet's list of them and its VML drawing
  TOtherAnchors = class
  private
    fBook: TXlsxBook;
    fStore: TXlsxSheet;
    fListed: TObjectDictionary<string, TTwoCellAnchorCT>; // in the sheet's list, as read
    fNow: TDictionary<string, TTwoCellAnchorCT>; // those that changed, borrowed; nil: gone
    fGrouped: TObjectList<TTwoCellAnchorCT>; // fNow's of a group
    fGoneParts, fLeftParts: TList<string>; // relationships' ids of the sheet's
    procedure ReadKept(aOwner: TXmlite);
    procedure ReadList(aList: TBasiteList);
    procedure WriteKept(aOwner: TXmlite);
    procedure WriteList(aList: TBasiteList);
    procedure WriteSheet;
    procedure WriteVml(aAxis: TAxis; aByRows: boolean);
    // the controls' own parts and the embedded files
    procedure RemoveParts;
  public
    constructor Create(aBook: TXlsxBook; aStore: TXlsxSheet);
    destructor Destroy; override;
    // the place the sheet's list has for it: the one Excel reads; none: aAnchor stays
    procedure Read(const aShape: string; aAnchor: TTwoCellAnchorCT);
    // written by Write; aAnchor nil: it is gone
    procedure Changed(const aShape: string; aAnchor: TTwoCellAnchorCT);
    // the same for one of a group that stands from aStart to aEnd now; aAxis: the changed one after the change
    procedure ChangedInGroup(const aShape: TGroupedShape; aStart, aEnd: Int64; aAxis: TAxis; aByRows: boolean);
    procedure Write(aAxis: TAxis; aByRows: boolean);
  end;

const
  // a VML box's x:Anchor: LeftColumn, LeftOffset, TopRow, TopOffset, RightColumn, RightOffset, BottomRow, BottomOffset (pixels)
  cBoxLeft = 0;
  cBoxTop = 2;
  cBoxRight = 4;
  cBoxBottom = 6;

// a marker's row (aByRows) or column, from 0, and its offset in EMUs; False when the offset does not read
function MarkerPlace(aMarker: TMarkerCT; aByRows: boolean; out aIndex: integer; out aOffset: Int64): boolean;
procedure PlaceMarker(aMarker: TMarkerCT; aByRows: boolean; aIndex: integer; aOffset: Int64);

// the anchors in the text of a drawing's kept element
function WrappedAnchors(const aXml: string): TArray<TWrappedAnchor>;
// the controls and camera pictures in an anchor read whole that holds a group
function GroupedIn(aAnchor: TXmlite): TArray<TGroupedShape>;
// aXml with its anchor aIndex where aAnchor is, nil: without it, '' when it was the last one
function WithAnchor(const aXml: string; aIndex: integer; aAnchor: TXmlite): string;
// the group in its anchor aIndex from aStart on, aSize high or wide, in its own a:xfrm
function WithGroupPlace(const aXml: string; aIndex: integer; aByRows: boolean; aStart, aSize: Int64): string;

// the sheet's VML drawing, '' when it has none
function VmlPart(aBook: TXlsxBook; aStore: TXlsxSheet): string;
// a shape's number: _x0000_s1025 is 1025
function ShapeNumber(aShape: TShapeE): string;
// x:Anchor's numbers; False: there is none, or it does not read
function BoxNumbers(aShape: TShapeE; out aNumbers: TArray<integer>): boolean;
// a control's place and kind as its box has them, the caller's; nil: it does not read
function BoxAnchor(aShape: TShapeE): TTwoCellAnchorCT;
// the numbers, and the box's start and end on the changed axis into its style
procedure PlaceBox(aShape: TShapeE; const aNumbers: TArray<integer>; aByRows: boolean; aStart, aEnd: Int64);
// after shapes went: the others numbered, the part gone with the last one
procedure SettleVml(aBook: TXlsxBook; aStore: TXlsxSheet);

implementation

uses System.SysUtils, System.StrUtils, System.Math, System.TypInfo, System.Generics.Defaults, ProRock.Calcite.Utility, ProRock.Office.Ooxml,
  ProRock.Calcite.Aspects, ProRock.Xmlite.Schema.Ooxml.SimpleTypes;

// a DrawingML coordinate (ST_Coordinate) in EMUs: a number of them, or a measure with its unit (2.5cm, 1in, 12pt)
function CoordinateEmus(const aText: string; out aEmus: Int64): boolean;
const
  cUnits: array[0 .. 5] of string = ('mm', 'cm', 'in', 'pt', 'pc', 'pi');
  cEmus: array[0 .. 5] of integer = (36000, 360000, 914400, 12700, 152400, 152400);
begin
  if TryStrToInt64(aText, aEmus) then
    Exit(True);
  for var i := 0 to High(cUnits) do
    if aText.EndsWith(cUnits[i]) then
    begin
      var number: Double;
      Result := TUtility.TryFloatFromText(aText.Substring(0, aText.Length - 2), number);
      if Result then
        aEmus := Round(number * cEmus[i]);
      Exit;
    end;
  Result := False;
end;

function MarkerPlace(aMarker: TMarkerCT; aByRows: boolean; out aIndex: integer; out aOffset: Int64): boolean;
begin
  if aByRows then
  begin
    aIndex := aMarker.Row;
    Result := CoordinateEmus(aMarker.RowOff, aOffset);
  end
  else
  begin
    aIndex := aMarker.Col;
    Result := CoordinateEmus(aMarker.ColOff, aOffset);
  end;
end;

procedure PlaceMarker(aMarker: TMarkerCT; aByRows: boolean; aIndex: integer; aOffset: Int64);
begin
  if aByRows then
  begin
    aMarker.Row := aIndex;
    aMarker.RowOff := IntToStr(aOffset);
  end
  else
  begin
    aMarker.Col := aIndex;
    aMarker.ColOff := IntToStr(aOffset);
  end;
end;

{ TAxis }

constructor TAxis.Create(aStore: TXlsxSheet; aByRows: boolean);
const
  cPoint = 12700;
  cPixel = 9525;

  function Emus(const aAxis: TAxisFormat): Int64;
  begin
    if aAxis.Hidden then
      Result := 0
    else if aByRows then
      Result := Round(aAxis.Size * cPoint)
    else // pixels as Excel shows the widths in Calibri's or Aptos Narrow's digits (cDigitPixels), as ColumnWidth reads them
      Result := TUtility.WidthPixels(aAxis.Size) * cPixel;
  end;

begin
  fSizes := TList<TPair<integer, Int64>>.Create;
  fDefault := Emus(aStore.AxisDefault(aByRows));
  for var entry: TPair<integer, TAxisFormat> in aStore.AxisEntries(aByRows) do
    fSizes.Add(TPair<integer, Int64>.Create(entry.Key, Emus(entry.Value)));
end;

destructor TAxis.Destroy;
begin
  fSizes.Free;
  inherited;
end;

function TAxis.Start(aIndex: integer): Int64;
begin
  Result := fDefault * aIndex;
  for var size: TPair<integer, Int64> in fSizes do
    if size.Key <= aIndex then
      Inc(Result, size.Value - fDefault)
    else
      Break;
end;

procedure TAxis.Find(aPosition: Int64; out aIndex: integer; out aOffset: Int64);
begin
  var start: Int64 := 0;
  var next: integer := 1; // the first row or column not passed yet, from 1
  for var size: TPair<integer, Int64> in fSizes do
  begin
    var block: Int64 := fDefault * (size.Key - next);
    if aPosition < start + block then
      Break;
    Inc(start, block);
    if aPosition < start + size.Value then
    begin
      aIndex := size.Key - 1;
      aOffset := aPosition - start;
      Exit;
    end;
    Inc(start, size.Value);
    next := size.Key + 1;
  end;
  if fDefault = 0 then
  begin
    aIndex := next - 1;
    aOffset := 0;
    Exit;
  end;
  aIndex := next - 1 + integer((aPosition - start) div fDefault);
  aOffset := (aPosition - start) mod fDefault;
end;

{ the text of an element kept as read }

type
  // an element in it, by its characters
  TKeptTag = record
    Name: string; // without its prefix
    Parent: integer; // -1: none
    Start, Inner, InnerEnd, Finish: integer; // from its <, its content, that one's end, after its >
  end;

  TTextEdit = record
    Start, Count: integer;
    Text: string;
  end;

const
  cPixel = 9525;
  cShape = '_x0000_s';

function LocalName(aName: PChar; aSize: integer): string;
begin
  SetString(Result, aName, aSize);
  Result := Result.Substring(Result.IndexOf(':') + 1);
end;

// its elements in their order: the text is one well-formed element, as the reader kept it
function KeptTags(const aXml: string): TArray<TKeptTag>;
begin
  var tags: TList<TKeptTag> := TList<TKeptTag>.Create;
  try
    var first: PChar := PChar(aXml);
    var cursor: PChar := first;
    var open: integer := -1;
    var tag: TKeptTag;
    while TReaderXmlite.MoveToChar(cursor, '<') do
      if (cursor[1] = '!') or (cursor[1] = '?') then
      begin
        if not TReaderXmlite.PassMarkup(cursor) then
          Break;
      end
      else if cursor[1] = '/' then
      begin
        if open < 0 then
          Break;
        tag := tags[open];
        tag.InnerEnd := cursor - first;
        if not TReaderXmlite.MoveToChar(cursor, '>') then
          Break;
        Inc(cursor);
        tag.Finish := cursor - first;
        tags[open] := tag;
        open := tag.Parent;
      end
      else
      begin
        tag.Start := cursor - first;
        tag.Parent := open;
        Inc(cursor);
        var name: PChar := cursor;
        while (cursor^ > ' ') and (cursor^ <> '/') and (cursor^ <> '>') do
          Inc(cursor);
        tag.Name := LocalName(name, cursor - name);
        var attribute: TXmlAttribute;
        while TReaderXmlite.NextAttribute(cursor, first + aXml.Length, attribute) do
          ;
        if cursor = nil then
          Break;
        var empty: boolean := cursor^ = '/';
        Inc(cursor, 1 + Ord(empty));
        tag.Inner := cursor - first;
        tag.InnerEnd := tag.Inner;
        tag.Finish := tag.Inner;
        tags.Add(tag);
        if not empty then
          open := tags.Count - 1;
      end;
    Result := tags.ToArray;
  finally
    tags.Free;
  end;
end;

// aName without a prefix, its value's characters from 0; False: it is not there
function FindAttribute(const aXml: string; const aTag: TKeptTag; const aName: string; out aStart, aSize: integer): boolean;
begin
  var cursor: PChar := PChar(aXml) + aTag.Start;
  while (cursor^ > ' ') and (cursor^ <> '/') and (cursor^ <> '>') do
    Inc(cursor);
  var attribute: TXmlAttribute;
  while TReaderXmlite.NextAttribute(cursor, PChar(aXml) + aTag.Inner, attribute) do
    if LocalName(attribute.Name, attribute.NameSize) = aName then
    begin
      aStart := attribute.Value - PChar(aXml);
      aSize := attribute.ValueSize;
      Exit(True);
    end;
  Result := False;
end;

// '' when it is not there
function KeptAttribute(const aXml: string; const aTag: TKeptTag; const aName: string): string;
begin
  Result := '';
  var start, size: integer;
  if FindAttribute(aXml, aTag, aName, start, size) then
    Result := aXml.Substring(start, size);
end;

procedure AddEdit(aEdits: TList<TTextEdit>; aStart, aFinish: integer; const aText: string);
begin
  var edit: TTextEdit;
  edit.Start := aStart;
  edit.Count := aFinish - aStart;
  edit.Text := aText;
  aEdits.Add(edit);
end;

// one inside another is made with it
function Edited(const aXml: string; aEdits: TList<TTextEdit>): string;
begin
  aEdits.Sort(TComparer<TTextEdit>.Construct(
    function(const aLeft, aRight: TTextEdit): integer
    begin
      Result := aLeft.Start - aRight.Start;
      if Result = 0 then
        Result := aRight.Count - aLeft.Count;
    end));
  var text: TStringBuilder := TStringBuilder.Create(aXml.Length);
  try
    var done: integer := 0;
    for var edit: TTextEdit in aEdits do
      if edit.Start >= done then
      begin
        text.Append(aXml, done, edit.Start - done).Append(edit.Text);
        done := edit.Start + edit.Count;
      end;
    Result := text.Append(aXml, done, aXml.Length - done).ToString;
  finally
    text.Free;
  end;
end;

const
  cMarker: array[0 .. 3] of string = ('col', 'colOff', 'row', 'rowOff');

// the elements of an anchor's numbers: from's col, colOff, row, rowOff, then to's; -1: not there
function AnchorNumbers(const aTags: TArray<TKeptTag>; aAnchor: integer): TArray<integer>;
begin
  SetLength(Result, 2 * Length(cMarker));
  for var i := 0 to High(Result) do
    Result[i] := -1;
  for var i := aAnchor + 1 to High(aTags) do
  begin
    if aTags[i].Start >= aTags[aAnchor].Finish then
      Break;
    var marker: integer := aTags[i].Parent;
    if aTags[marker].Parent <> aAnchor then
      Continue;
    var ending: integer := IndexStr(aTags[marker].Name, ['from', 'to']);
    var number: integer := IndexStr(aTags[i].Name, cMarker);
    if (ending >= 0) and (number >= 0) then
      Result[ending * Length(cMarker) + number] := i;
  end;
end;

// aFirst: its first number's; one that does not read leaves the marker without offsets, which refuses it (MarkerPlace)
procedure ReadMarker(const aXml: string; const aTags: TArray<TKeptTag>; const aNumbers: TArray<integer>; aFirst: integer;
  aMarker: TMarkerCT);
var
  texts: array[0 .. 3] of string;
begin
  for var i := 0 to High(texts) do
    if aNumbers[aFirst + i] >= 0 then
    begin
      var tag: TKeptTag := aTags[aNumbers[aFirst + i]];
      texts[i] := aXml.Substring(tag.Inner, tag.InnerEnd - tag.Inner).Trim;
    end;
  var column, row: integer;
  if not TryStrToInt(texts[0], column) or not TryStrToInt(texts[2], row) then
    Exit;
  aMarker.Col := column;
  aMarker.ColOff := texts[1];
  aMarker.Row := row;
  aMarker.RowOff := texts[3];
end;

procedure WriteMarker(const aTags: TArray<TKeptTag>; const aNumbers: TArray<integer>; aFirst: integer; aMarker: TMarkerCT;
  aEdits: TList<TTextEdit>);

  procedure Put(aIndex: integer; const aText: string);
  begin
    if aNumbers[aFirst + aIndex] < 0 then
      Exit;
    var tag: TKeptTag := aTags[aNumbers[aFirst + aIndex]];
    if tag.Finish > tag.Inner then // not <colOff/>
      AddEdit(aEdits, tag.Inner, tag.InnerEnd, aText);
  end;

begin
  Put(0, IntToStr(aMarker.Col));
  Put(1, aMarker.ColOff);
  Put(2, IntToStr(aMarker.Row));
  Put(3, aMarker.RowOff);
end;

function IsAnchor(const aTag: TKeptTag): boolean;
begin
  Result := MatchStr(aTag.Name, ['twoCellAnchor', 'oneCellAnchor']);
end;

// off, ext, chOff or chExt of a shape's or a group's a:xfrm, -1: not there
function XfrmTag(const aTags: TArray<TKeptTag>; aShape: integer; const aElement: string): integer;
begin
  for var i := aShape + 1 to High(aTags) do
    if aTags[i].Start >= aTags[aShape].Finish then
      Break
    else if (aTags[i].Name = aElement) and (aTags[aTags[i].Parent].Name = 'xfrm') and
      (aTags[aTags[aTags[i].Parent].Parent].Parent = aShape) then
      Exit(i);
  Result := -1;
end;

// its number, NaN: not there
function XfrmNumber(const aXml: string; const aTags: TArray<TKeptTag>; aShape: integer; const aElement, aName: string): Double;
begin
  Result := NaN;
  var tag: integer := XfrmTag(aTags, aShape, aElement);
  var number: Int64;
  if (tag >= 0) and TryStrToInt64(KeptAttribute(aXml, aTags[tag], aName), number) then
    Result := number;
end;

// those of the anchor aAnchor
function GroupedShapes(const aXml: string; const aTags: TArray<TKeptTag>; aAnchor: integer): TArray<TGroupedShape>;

  // the next element up of one of the names, -1: none in the anchor
  function Up(aTag: integer; const aNames: array of string): integer;
  begin
    Result := aTags[aTag].Parent;
    while (Result > aAnchor) and not MatchStr(aTags[Result].Name, aNames) do
      Result := aTags[Result].Parent;
    if Result <= aAnchor then
      Result := -1;
  end;

  procedure Share(aShape: integer; aByRows: boolean; out aStart, aEnd: Double);
  begin
    var place: string := IfThen(aByRows, 'y', 'x');
    var size: string := 'c' + place;
    aStart := XfrmNumber(aXml, aTags, aShape, 'off', place);
    aEnd := aStart + XfrmNumber(aXml, aTags, aShape, 'ext', size);
    var group: integer := Up(aShape, ['grpSp']);
    while group >= 0 do
    begin
      var from: Double := XfrmNumber(aXml, aTags, group, 'chOff', place);
      var extent: Double := XfrmNumber(aXml, aTags, group, 'chExt', size);
      if extent = 0 then // no share of nothing: refused
        extent := NaN;
      aStart := (aStart - from) / extent;
      aEnd := (aEnd - from) / extent;
      var outer: integer := Up(group, ['grpSp']);
      if outer >= 0 then
      begin
        from := XfrmNumber(aXml, aTags, group, 'off', place);
        extent := XfrmNumber(aXml, aTags, group, 'ext', size);
        aStart := from + aStart * extent;
        aEnd := from + aEnd * extent;
      end;
      group := outer;
    end;
  end;

begin
  Result := nil;
  for var i := aAnchor + 1 to High(aTags) do
    if aTags[i].Start >= aTags[aAnchor].Finish then
      Break
    else if MatchStr(aTags[i].Name, ['compatExt', 'cameraTool']) then
    begin
      var shape: integer := Up(i, ['sp', 'pic', 'graphicFrame']);
      if (shape < 0) or (Up(shape, ['grpSp']) < 0) then
        Continue;
      var item: TGroupedShape;
      item.Shape := KeptAttribute(aXml, aTags[i], 'spid').Replace(cShape, '');
      for var byRows: boolean := False to True do
        Share(shape, byRows, item.Starts[byRows], item.Ends[byRows]);
      Result := Result + [item];
    end;
end;

function GroupedIn(aAnchor: TXmlite): TArray<TGroupedShape>;
begin
  var xml: string := aAnchor.ToXml;
  if not xml.Contains('spid=') then
    Exit(nil);
  Result := GroupedShapes(xml, KeptTags(xml), 0);
end;

// the group an anchor holds, -1: none
function GroupOf(const aTags: TArray<TKeptTag>; aAnchor: integer): integer;
begin
  for var i := aAnchor + 1 to High(aTags) do
    if aTags[i].Start >= aTags[aAnchor].Finish then
      Break
    else if (aTags[i].Name = 'grpSp') and (aTags[i].Parent = aAnchor) then
      Exit(i);
  Result := -1;
end;

function WrappedAnchors(const aXml: string): TArray<TWrappedAnchor>;

  // the VML's number for a control (compatExt) or a camera picture (cameraTool), else the shape's own
  function Shape(const aTags: TArray<TKeptTag>; aAnchor: integer): string;
  begin
    Result := '';
    for var i := aAnchor + 1 to High(aTags) do
      if aTags[i].Start >= aTags[aAnchor].Finish then
        Break
      else if MatchStr(aTags[i].Name, ['compatExt', 'cameraTool']) then
        Exit(KeptAttribute(aXml, aTags[i], 'spid').Replace(cShape, ''))
      else if (Result = '') and (aTags[i].Name = 'cNvPr') then
        Result := KeptAttribute(aXml, aTags[i], 'id');
  end;

begin
  Result := nil;
  var tags: TArray<TKeptTag> := KeptTags(aXml);
  for var i := 0 to High(tags) do
    if IsAnchor(tags[i]) then
    begin
      var numbers: TArray<integer> := AnchorNumbers(tags, i);
      var item: TWrappedAnchor;
      item.Shape := '';
      item.Group := nil;
      if GroupOf(tags, i) >= 0 then
        item.Group := GroupedShapes(aXml, tags, i)
      else
        item.Shape := Shape(tags, i);
      if tags[i].Name = 'oneCellAnchor' then
      begin
        item.Anchor := TOneCellAnchorCT.Create;
        ReadMarker(aXml, tags, numbers, 0, TOneCellAnchorCT(item.Anchor).From);
      end
      else
      begin
        var anchor: TTwoCellAnchorCT := TTwoCellAnchorCT.Create;
        item.Anchor := anchor;
        ReadMarker(aXml, tags, numbers, 0, anchor.From);
        ReadMarker(aXml, tags, numbers, Length(cMarker), anchor.&To);
        case IndexStr(KeptAttribute(aXml, tags[i], 'editAs'), ['oneCell', 'absolute']) of
          0: anchor.EditAs := steaOneCell;
          1: anchor.EditAs := steaAbsolute;
        end;
      end;
      Result := Result + [item];
    end;
end;

function WithAnchor(const aXml: string; aIndex: integer; aAnchor: TXmlite): string;
begin
  var tags: TArray<TKeptTag> := KeptTags(aXml);
  var edits: TList<TTextEdit> := TList<TTextEdit>.Create;
  try
    var count: integer := 0;
    for var i := 0 to High(tags) do
    begin
      if not IsAnchor(tags[i]) then
        Continue;
      Inc(count);
      if count <> aIndex + 1 then
        Continue;
      var numbers: TArray<integer> := AnchorNumbers(tags, i);
      if aAnchor = nil then
        AddEdit(edits, tags[i].Start, tags[i].Finish, '')
      else if aAnchor is TOneCellAnchorCT then
        WriteMarker(tags, numbers, 0, TOneCellAnchorCT(aAnchor).From, edits)
      else
      begin
        WriteMarker(tags, numbers, 0, TTwoCellAnchorCT(aAnchor).From, edits);
        WriteMarker(tags, numbers, Length(cMarker), TTwoCellAnchorCT(aAnchor).&To, edits);
      end;
    end;
    if (aAnchor = nil) and (count = 1) then
      Exit('');
    Result := Edited(aXml, edits);
  finally
    edits.Free;
  end;
end;

// how an object goes with the cells
function ListedKind(aMoves, aSizes: boolean): ProRock.Xmlite.Schema.Ooxml.DmlSheet.TEditAsST;
begin
  if not aMoves then
    Result := steaAbsolute
  else if aSizes then
    Result := steaTwoCell
  else
    Result := steaOneCell;
end;

function WithGroupPlace(const aXml: string; aIndex: integer; aByRows: boolean; aStart, aSize: Int64): string;

  procedure Put(const aTags: TArray<TKeptTag>; aTag: integer; const aName: string; aValue: Int64; aEdits: TList<TTextEdit>);
  begin
    var start, size: integer;
    if (aTag >= 0) and FindAttribute(aXml, aTags[aTag], aName, start, size) then
      AddEdit(aEdits, start, start + size, IntToStr(aValue));
  end;

begin
  var tags: TArray<TKeptTag> := KeptTags(aXml);
  var edits: TList<TTextEdit> := TList<TTextEdit>.Create;
  try
    for var i := 0 to High(tags) do
      if IsAnchor(tags[i]) then
      begin
        Dec(aIndex);
        if aIndex >= 0 then
          Continue;
        var group: integer := GroupOf(tags, i);
        Put(tags, XfrmTag(tags, group, 'off'), IfThen(aByRows, 'y', 'x'), aStart, edits);
        Put(tags, XfrmTag(tags, group, 'ext'), IfThen(aByRows, 'cy', 'cx'), aSize, edits);
        Break;
      end;
    Result := Edited(aXml, edits);
  finally
    edits.Free;
  end;
end;

{ the VML drawing's boxes }

function VmlPart(aBook: TXlsxBook; aStore: TXlsxSheet): string;
begin
  Result := '';
  var sheet: TWorksheetE := aStore.Objects(False);
  if sheet.IsPresent('LegacyDrawing') then
    for var relationship: TRelationshipOoxml in aBook.Package.Relationships(aStore.Part) do
      if (relationship.Id = sheet.LegacyDrawing.Id) and (relationship.Id <> '') then
        Result := relationship.Part;
end;

function ShapeNumber(aShape: TShapeE): string;
begin
  Result := aShape.Spid;
  if Result = '' then
    Result := aShape.Id;
  if Result.StartsWith(cShape) then
    Result := Result.Substring(cShape.Length)
  else
    Result := '';
end;

function BoxNumbers(aShape: TShapeE; out aNumbers: TArray<integer>): boolean;
begin
  aNumbers := nil;
  Result := (aShape.ClientData.Count = 1) and (aShape.ClientData[0].Anchor.Count = 1);
  if not Result then
    Exit;
  for var text: string in string(aShape.ClientData[0].Anchor[0]).Split([',']) do
    aNumbers := aNumbers + [StrToIntDef(text.Trim, 0)];
  Result := Length(aNumbers) = 8;
end;

// present in the VML: it does not move, or size, with the cells
function Stays(aFlag: TTrueFalseBlankSTList): boolean;
begin
  Result := (aFlag.Count > 0) and not (aFlag[0] in [sttfbF, sttfbFalse, sttfbFalse2]);
end;

function BoxAnchor(aShape: TShapeE): TTwoCellAnchorCT;

  procedure Take(aMarker: TMarkerCT; const aNumbers: TArray<integer>; aColumn, aRow: integer);
  begin
    PlaceMarker(aMarker, False, aNumbers[aColumn], Int64(aNumbers[aColumn + 1]) * cPixel);
    PlaceMarker(aMarker, True, aNumbers[aRow], Int64(aNumbers[aRow + 1]) * cPixel);
  end;

begin
  Result := nil;
  var numbers: TArray<integer>;
  if not BoxNumbers(aShape, numbers) then
    Exit;
  Result := TTwoCellAnchorCT.Create;
  Take(Result.From, numbers, cBoxLeft, cBoxTop);
  Take(Result.&To, numbers, cBoxRight, cBoxBottom);
  Result.EditAs := ListedKind(not Stays(aShape.ClientData[0].MoveWithCells), not Stays(aShape.ClientData[0].SizeWithCells));
end;

// a CSS length as Excel writes a VML box's: 0, whole inches in in, else points
function VmlLength(aEmus: Int64): string;
const
  cInch = 914400;
  cPoint = 12700;
begin
  if aEmus = 0 then
    Result := '0'
  else if aEmus mod cInch = 0 then
    Result := IntToStr(aEmus div cInch) + 'in'
  else
    Result := TUtility.FloatText(aEmus / cPoint, ftDouble) + 'pt';
end;

// a VML style with one property's value replaced, its spacing kept; one not there stays out
function StyleWith(const aStyle, aName, aValue: string): string;
begin
  var items: TArray<string> := aStyle.Split([';']);
  for var k := 0 to High(items) do
    if items[k].Split([':'])[0].Trim = aName then
      items[k] := items[k].Substring(0, items[k].Length - items[k].TrimLeft.Length) + aName + ':' + aValue;
  Result := string.Join(';', items);
end;

procedure PlaceBox(aShape: TShapeE; const aNumbers: TArray<integer>; aByRows: boolean; aStart, aEnd: Int64);
begin
  var data: TClientDataE := aShape.ClientData[0];
  var text: string := string(data.Anchor[0]);
  text := text.Substring(0, text.Length - text.TrimLeft.Length) + IntToStr(aNumbers[0]);
  for var k := 1 to High(aNumbers) do
    text := text + ', ' + IntToStr(aNumbers[k]);
  data.Anchor[0] := text;
  aShape.Style := StyleWith(StyleWith(aShape.Style, IfThen(aByRows, 'margin-top', 'margin-left'), VmlLength(aStart)),
    IfThen(aByRows, 'height', 'width'), VmlLength(Max(aEnd - aStart, 0)));
end;

// Excel numbers the boxes left from 1
procedure NumberBoxes(aDrawing: TVmlDrawing);
begin
  var z: integer := 0;
  for var item: TBasite in aDrawing.XmlAny do
    if item is TShapeE then
    begin
      Inc(z);
      TShapeE(item).Style := StyleWith(TShapeE(item).Style, 'z-index', IntToStr(z));
    end;
end;

// its own relationships with it
procedure RemoveWhole(aPackage: TPackageOoxml; const aFrom, aPart: string);
begin
  var folder: integer := aPart.LastIndexOf('/') + 1;
  aPackage.RemovePart(aPart, aPart.Substring(0, folder) + '_rels/' + aPart.Substring(folder) + '.rels');
  aPackage.RemovePart(aFrom, aPart);
end;

procedure SettleVml(aBook: TXlsxBook; aStore: TXlsxSheet);
begin
  var part: string := VmlPart(aBook, aStore);
  if part = '' then
    Exit;
  var drawing: TVmlDrawing := aBook.Package.Part<TVmlDrawing>(part);
  NumberBoxes(drawing);
  for var item: TBasite in drawing.XmlAny do
    if item is TShapeE then
      Exit;
  RemoveWhole(aBook.Package, aStore.Part, part);
  aStore.Objects(True).Clear('LegacyDrawing');
end;

{ TOtherAnchors }

constructor TOtherAnchors.Create(aBook: TXlsxBook; aStore: TXlsxSheet);
begin
  inherited Create;
  fBook := aBook;
  fStore := aStore;
  fListed := TObjectDictionary<string, TTwoCellAnchorCT>.Create([doOwnsValues]);
  fNow := TDictionary<string, TTwoCellAnchorCT>.Create;
  fGrouped := TObjectList<TTwoCellAnchorCT>.Create;
  fGoneParts := TList<string>.Create;
  fLeftParts := TList<string>.Create;
  var sheet: TWorksheetE := fStore.Objects(False);
  ReadKept(sheet);
  if sheet.IsPresent('OleObjects') then
  begin
    ReadKept(sheet.OleObjects);
    ReadList(TBasiteList(sheet.OleObjects.OleObject));
  end;
  if sheet.IsPresent('Controls') then
  begin
    ReadKept(sheet.Controls);
    ReadList(TBasiteList(sheet.Controls.Control));
  end;
end;

destructor TOtherAnchors.Destroy;
begin
  fLeftParts.Free;
  fGoneParts.Free;
  fGrouped.Free;
  fNow.Free;
  fListed.Free;
  inherited;
end;

// a control or an embedded object of the sheet's list
function IsListed(const aTag: TKeptTag): boolean;
begin
  Result := MatchStr(aTag.Name, ['control', 'oleObject']);
end;

// its controlPr's (objectPr's) anchor, -1: none
function ListedAnchor(const aTags: TArray<TKeptTag>; aObject: integer): integer;
begin
  for var i := aObject + 1 to High(aTags) do
    if aTags[i].Start >= aTags[aObject].Finish then
      Break
    else if (aTags[i].Name = 'anchor') and (aTags[aTags[i].Parent].Parent = aObject) then
      Exit(i);
  Result := -1;
end;

procedure TOtherAnchors.ReadKept(aOwner: TXmlite);
begin
  for var index: integer := 0 to aOwner.XmlUnknown.Count - 1 do
  begin
    var xml: string := aOwner.XmlUnknown[index].Xml;
    if not xml.Contains('shapeId=') then
      Continue;
    var tags: TArray<TKeptTag> := KeptTags(xml);
    for var i := 0 to High(tags) do
    begin
      if not IsListed(tags[i]) then
        Continue;
      var place: integer := ListedAnchor(tags, i);
      if place < 0 then
        Continue;
      var anchor: TTwoCellAnchorCT := TTwoCellAnchorCT.Create;
      fListed.AddOrSetValue(KeptAttribute(xml, tags[i], 'shapeId'), anchor);
      var numbers: TArray<integer> := AnchorNumbers(tags, place);
      ReadMarker(xml, tags, numbers, 0, anchor.From);
      ReadMarker(xml, tags, numbers, Length(cMarker), anchor.&To);
      anchor.EditAs := ListedKind(MatchStr(KeptAttribute(xml, tags[place], 'moveWithCells'), ['1', 'true']),
        MatchStr(KeptAttribute(xml, tags[place], 'sizeWithCells'), ['1', 'true']));
    end;
  end;
end;

// an object of the list read whole: its shape's number, its relationship and its anchor, nil when it has none
function ListedObject(aItem: TBasite; out aShape, aPart: string): TObjectAnchorCT;
begin
  Result := nil;
  if aItem is TControlCT then
  begin
    var control: TControlCT := TControlCT(aItem);
    aShape := UIntToStr(control.ShapeId);
    aPart := control.Id;
    if control.IsPresent('ControlPr') and control.ControlPr.IsPresent('Anchor') then
      Result := control.ControlPr.Anchor;
  end
  else
  begin
    var embedded: ProRock.Xmlite.Schema.Ooxml.Sml.TOleObjectCT := ProRock.Xmlite.Schema.Ooxml.Sml.TOleObjectCT(aItem);
    aShape := UIntToStr(embedded.ShapeId);
    aPart := embedded.Id;
    if embedded.IsPresent('ObjectPr') and embedded.ObjectPr.IsPresent('Anchor') then
      Result := embedded.ObjectPr.Anchor;
  end;
end;

procedure CopyMarker(aTo, aFrom: TMarkerCT);
begin
  aTo.Col := aFrom.Col;
  aTo.ColOff := aFrom.ColOff;
  aTo.Row := aFrom.Row;
  aTo.RowOff := aFrom.RowOff;
end;

procedure TOtherAnchors.ReadList(aList: TBasiteList);
begin
  for var item: TBasite in aList do
  begin
    var shape, part: string;
    var place: TObjectAnchorCT := ListedObject(item, shape, part);
    if place = nil then
      Continue;
    var anchor: TTwoCellAnchorCT := TTwoCellAnchorCT.Create;
    fListed.AddOrSetValue(shape, anchor);
    CopyMarker(anchor.From, place.From);
    CopyMarker(anchor.&To, place.&To);
    anchor.EditAs := ListedKind(place.MoveWithCells, place.SizeWithCells);
  end;
end;

procedure TOtherAnchors.Read(const aShape: string; aAnchor: TTwoCellAnchorCT);
begin
  var listed: TTwoCellAnchorCT;
  if not fListed.TryGetValue(aShape, listed) then
    Exit;
  CopyMarker(aAnchor.From, listed.From);
  CopyMarker(aAnchor.&To, listed.&To);
  aAnchor.EditAs := listed.EditAs;
end;

procedure TOtherAnchors.Changed(const aShape: string; aAnchor: TTwoCellAnchorCT);
begin
  fNow.AddOrSetValue(aShape, aAnchor);
end;

// its offset in whole pixels, as Excel's; its place on the other axis stays as the list has it
procedure TOtherAnchors.ChangedInGroup(const aShape: TGroupedShape; aStart, aEnd: Int64; aAxis: TAxis; aByRows: boolean);

  procedure Place(aMarker: TMarkerCT; aShare: Double);
  begin
    var index: integer;
    var offset: Int64;
    aAxis.Find(aStart + Round(aShare * (aEnd - aStart)), index, offset);
    PlaceMarker(aMarker, aByRows, index, Round(offset / cPixel) * cPixel);
  end;

begin
  var anchor: TTwoCellAnchorCT := TTwoCellAnchorCT.Create;
  fGrouped.Add(anchor);
  Read(aShape.Shape, anchor);
  Place(anchor.From, aShape.Starts[aByRows]);
  Place(anchor.&To, aShape.Ends[aByRows]);
  Changed(aShape.Shape, anchor);
end;

procedure TOtherAnchors.WriteKept(aOwner: TXmlite);
begin
  var edits: TList<TTextEdit> := TList<TTextEdit>.Create;
  try
    for var index: integer := aOwner.XmlUnknown.Count - 1 downto 0 do
    begin
      var kept: TXmliteUnknown := aOwner.XmlUnknown[index];
      if not kept.Xml.Contains('shapeId=') then
        Continue;
      edits.Clear;
      var left: boolean := False;
      var tags: TArray<TKeptTag> := KeptTags(kept.Xml);
      for var i := 0 to High(tags) do
      begin
        if not IsListed(tags[i]) then
          Continue;
        var part: string := KeptAttribute(kept.Xml, tags[i], 'id');
        var now: TTwoCellAnchorCT := nil;
        if fNow.TryGetValue(KeptAttribute(kept.Xml, tags[i], 'shapeId'), now) and (now = nil) then
        begin
          fGoneParts.Add(part);
          var whole: integer := i;
          if (tags[i].Parent > 0) and MatchStr(tags[tags[i].Parent].Name, ['Choice', 'Fallback']) then
            whole := tags[tags[i].Parent].Parent;
          AddEdit(edits, tags[whole].Start, tags[whole].Finish, '');
          Continue;
        end;
        left := True;
        fLeftParts.Add(part);
        var place: integer := ListedAnchor(tags, i);
        if (now = nil) or (place < 0) then
          Continue;
        var numbers: TArray<integer> := AnchorNumbers(tags, place);
        WriteMarker(tags, numbers, 0, now.From, edits);
        WriteMarker(tags, numbers, Length(cMarker), now.&To, edits);
      end;
      if edits.Count = 0 then
        Continue;
      if left then
      begin
        kept.Xml := Edited(kept.Xml, edits);
        aOwner.XmlUnknown[index] := kept;
      end
      else
        aOwner.XmlUnknown.Delete(index);
    end;
  finally
    edits.Free;
  end;
end;

procedure TOtherAnchors.WriteList(aList: TBasiteList);
begin
  for var index: integer := aList.Count - 1 downto 0 do
  begin
    var shape, part: string;
    var place: TObjectAnchorCT := ListedObject(aList[index], shape, part);
    var now: TTwoCellAnchorCT := nil;
    if fNow.TryGetValue(shape, now) and (now = nil) then
    begin
      fGoneParts.Add(part);
      aList.Delete(index);
      Continue;
    end;
    fLeftParts.Add(part);
    if (now = nil) or (place = nil) then
      Continue;
    CopyMarker(place.From, now.From);
    CopyMarker(place.&To, now.&To);
  end;
end;

procedure TOtherAnchors.WriteSheet;
begin
  var sheet: TWorksheetE := fStore.Objects(True);
  WriteKept(sheet);
  if sheet.IsPresent('OleObjects') then
  begin
    WriteKept(sheet.OleObjects);
    WriteList(TBasiteList(sheet.OleObjects.OleObject));
    if (sheet.OleObjects.XmlUnknown.Count = 0) and (sheet.OleObjects.OleObject.Count = 0) then
      sheet.Clear('OleObjects');
  end;
  if sheet.IsPresent('Controls') then
  begin
    WriteKept(sheet.Controls);
    WriteList(TBasiteList(sheet.Controls.Control));
    if (sheet.Controls.XmlUnknown.Count = 0) and (sheet.Controls.Control.Count = 0) then
      sheet.Clear('Controls');
  end;
end;

procedure TOtherAnchors.RemoveParts;

  function IsGone(const aId: string): boolean;
  begin
    Result := fGoneParts.Contains(aId) and not fLeftParts.Contains(aId);
  end;

  // another object here or another sheet has the part too: it stays, and so does its relationship
  function IsShared(const aPart: string): boolean;
  begin
    for var sheet: TRelationshipOoxml in fBook.Package.Relationships(fBook.WorkbookPart) do
      if sheet.Part <> '' then
        for var other: TRelationshipOoxml in fBook.Package.Relationships(sheet.Part) do
          if SameText(other.Part, aPart) and not (SameText(sheet.Part, fStore.Part) and IsGone(other.Id)) then
            Exit(True);
    Result := False;
  end;

begin
  var package: TPackageOoxml := fBook.Package;
  for var relationship: TRelationshipOoxml in package.Relationships(fStore.Part) do
  begin
    var part: string := relationship.Part;
    if (part = '') or not IsGone(relationship.Id) or IsShared(part) then
      Continue;
    for var own: TRelationshipOoxml in package.Relationships(part) do // an ActiveX control's state
      package.RemovePart(part, own.Part);
    RemoveWhole(package, fStore.Part, part);
  end;
end;

// the comments' own (TVmlPlaces), whatever its number
function IsNote(aShape: TShapeE): boolean;
begin
  Result := (aShape.ClientData.Count > 0) and (aShape.ClientData[0].ObjectType = stotNote);
end;

procedure TOtherAnchors.WriteVml(aAxis: TAxis; aByRows: boolean);
begin
  var part: string := VmlPart(fBook, fStore);
  if (part = '') or (fBook.Package.Part<TVmlDrawing>(part) = nil) then
    Exit;
  var shapes: TBasiteList := fBook.Package.EditPart<TVmlDrawing>(part).XmlAny;
  var removed: boolean := False;
  for var index: integer := shapes.Count - 1 downto 0 do
  begin
    var now: TTwoCellAnchorCT;
    if not (shapes[index] is TShapeE) or IsNote(TShapeE(shapes[index])) or
      not fNow.TryGetValue(ShapeNumber(TShapeE(shapes[index])), now) then
      Continue;
    var numbers: TArray<integer>;
    if now = nil then
    begin
      shapes.Delete(index);
      removed := True;
    end
    else if BoxNumbers(TShapeE(shapes[index]), numbers) then
    begin
      var first: integer := IfThen(aByRows, cBoxTop, cBoxLeft);
      var last: integer := IfThen(aByRows, cBoxBottom, cBoxRight);
      var startAt, endAt: Int64;
      MarkerPlace(now.From, aByRows, numbers[first], startAt);
      MarkerPlace(now.&To, aByRows, numbers[last], endAt);
      numbers[first + 1] := Round(startAt / cPixel);
      numbers[last + 1] := Round(endAt / cPixel);
      PlaceBox(TShapeE(shapes[index]), numbers, aByRows, aAxis.Start(numbers[first]) + startAt, aAxis.Start(numbers[last]) + endAt);
    end;
  end;
  if removed then
    SettleVml(fBook, fStore);
end;

procedure TOtherAnchors.Write(aAxis: TAxis; aByRows: boolean);
begin
  if fNow.Count = 0 then
    Exit;
  WriteSheet;
  RemoveParts;
  WriteVml(aAxis, aByRows);
end;

end.
