unit ProRock.Calcite.Xlsx.Drawings;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.Generics.Collections, ProRock.Xmlite, ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Xmlite.Schema.Ooxml.DmlSheet,
  ProRock.Xmlite.Schema.Ooxml.Vml, ProRock.Calcite.Utility, ProRock.Calcite.Places, ProRock.Calcite.Xlsx, ProRock.Calcite.Xlsx.Sheet,
  ProRock.Calcite.Xlsx.Places;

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

  // the drawings' objects (xdr:twoCellAnchor, xdr:oneCellAnchor), each by its anchor's kind; the cells its shapes show, on every sheet
  TDrawingPlaces = class(TKeptPlaces)
  private type
    // an object and, when it is measured, where it started and ended on the changed axis before the change
    TAnchored = record
      Part: string;
      Anchor: TXmlite;
      Covers: TArea; // the cells under it
      From, &To: Int64;
    end;
  private
    fObjects: TList<TAnchored>;
    // the changed axis before the change and after it, nil until something is measured
    fBefore, fAfter: TAxis;
    procedure AddObject(const aPart: string; aAnchor: TXmlite; aFrom, aTo: TMarkerCT);
    // it keeps its place on the sheet
    function Stays(aPlace: TPlace): boolean;
    procedure WithCell(aMarker: TMarkerCT; aByRows, aCellGone: boolean; aLine: integer);
    procedure AtDistance(aMarker: TMarkerCT; aByRows: boolean; aDistance: Int64);
    procedure MoveObject(aPlace: TPlace; aAnchor: TTwoCellAnchorCT; const aObject: TAnchored);
  protected
    procedure List; override;
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; override;
    function Refusal(aPlace: TPlace): string; override;
    procedure Before(aPlace: TPlace); override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
  public
    class function Reach: TFormulaReach; override;
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet); override;
    destructor Destroy; override;
  end;

  // the notes' cells; the part goes with the last one
  TCommentPlaces = class(TXlsxPlaces)
  private
    fPart: string;
    function Comments(aEdit: boolean): TCommentCTList;
  protected
    procedure List; override;
    function Refusal(aPlace: TPlace): string; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  end;

  // the sheet's VML drawing: the notes' boxes, each by its cell; every sheet's controls' formulas, in their own parts and the sheet too
  TVmlPlaces = class(TKeptPlaces)
  private
    fPart: string;
    fRemoved: boolean;
    fAxis: TAxis; // the changed one after the change, nil until a box moves
    procedure MoveBox(aShape: TShapeE; aByRows: boolean; aBy: integer);
    procedure FindPart;
    procedure AddControls;
    procedure AddControlShapes;
  protected
    procedure List; override;
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
  public
    class function Reach: TFormulaReach; override;
    destructor Destroy; override;
  end;

implementation

uses System.SysUtils, System.StrUtils, System.Math, System.TypInfo, ProRock.Office.Ooxml,
  ProRock.Xmlite.Schema.Ooxml.VmlExcel, ProRock.Calcite.Bands, ProRock.Calcite.Aspects;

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

// a marker's row (aByRows) or column, from 0, and its offset in EMUs; False when the offset does not read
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

const
  // a VML note box's x:Anchor: LeftColumn, LeftOffset, TopRow, TopOffset, RightColumn, RightOffset, BottomRow, BottomOffset (pixels)
  cBoxLeft = 0;
  cBoxTop = 2;
  cBoxRight = 4;
  cBoxBottom = 6;

// a VML note's cells: from its own one to its box's last row and column; False for a shape that is no note
function NoteCells(aItem: TBasite; out aCells: TArea): boolean;
begin
  Result := False;
  if not (aItem is TShapeE) or (TShapeE(aItem).ClientData.Count <> 1) then
    Exit;
  var data: TClientDataE := TShapeE(aItem).ClientData[0];
  if (data.ObjectType <> stotNote) or (data.Row.Count <> 1) or (data.Column.Count <> 1) or (data.Anchor.Count <> 1) then
    Exit;
  var box: TArray<string> := string(data.Anchor[0]).Split([',']);
  if Length(box) <> 8 then
    Exit;
  aCells.Top := data.Row[0] + 1;
  aCells.Left := data.Column[0] + 1;
  aCells.Bottom := Max(aCells.Top, StrToIntDef(box[cBoxBottom].Trim, 0) + 1);
  aCells.Right := Max(aCells.Left, StrToIntDef(box[cBoxRight].Trim, 0) + 1);
  Result := True;
end;

// a CSS length as Excel writes a VML box's: whole inches in in, else points
function VmlLength(aEmus: Int64): string;
const
  cInch = 914400;
  cPoint = 12700;
begin
  if (aEmus <> 0) and (aEmus mod cInch = 0) then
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

// a note box's edge on the axis: its row's or column's start and its offset in pixels, never past that row or column
function BoxEdge(aAxis: TAxis; aIndex, aPixels: integer): Int64;
const
  cPixel = 9525;
begin
  Result := aAxis.Start(aIndex) + Min(Int64(aPixels) * cPixel, aAxis.Start(aIndex + 1) - aAxis.Start(aIndex));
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

constructor TDrawingPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet);
begin
  inherited;
  fObjects := TList<TAnchored>.Create;
end;

destructor TDrawingPlaces.Destroy;
begin
  fBefore.Free;
  fAfter.Free;
  fObjects.Free;
  inherited;
end;

procedure TDrawingPlaces.AddObject(const aPart: string; aAnchor: TXmlite; aFrom, aTo: TMarkerCT);
begin
  var item: TAnchored := Default(TAnchored);
  item.Part := aPart;
  item.Anchor := aAnchor;
  var cells: TArea;
  cells.Top := aFrom.Row + 1;
  cells.Left := aFrom.Col + 1;
  cells.Bottom := aTo.Row + 1;
  cells.Right := aTo.Col + 1;
  item.Covers := cells;
  var index: integer;
  var offset: Int64;
  if (cells.Bottom > cells.Top) and MarkerPlace(aTo, True, index, offset) and (offset = 0) then // it ends where that row starts
    Dec(item.Covers.Bottom);
  if (cells.Right > cells.Left) and MarkerPlace(aTo, False, index, offset) and (offset = 0) then
    Dec(item.Covers.Right);
  Add(fObjects.Add(item), cells, TAreaRule.arAnchor);
end;

procedure TDrawingPlaces.List;
begin
  var package: TPackageOoxml := fBook.Package;
  for var relationship: TRelationshipOoxml in package.Relationships(fStore.Part) do
    if relationship.&Type.EndsWith(cDrawing) then
    begin
      var drawing: TWsDrE := package.Part<TWsDrE>(relationship.Part);
      if drawing = nil then
      begin
        Refuse(Format('a drawing that does not read (%s)', [relationship.Part]));
        Exit;
      end;
      for var anchor: TTwoCellAnchorCT in drawing.TwoCellAnchor do
        AddObject(relationship.Part, anchor, anchor.From, anchor.&To);
      for var anchor: TOneCellAnchorCT in drawing.OneCellAnchor do
        AddObject(relationship.Part, anchor, anchor.From, anchor.From);
    end;
end;

class function TDrawingPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frSheets;
end;

procedure TDrawingPlaces.ListFormulas;
begin
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fStore.Part, cDrawing) do
    AddDrawing(relationship.Part);
end;

procedure TDrawingPlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  WriteShape(fSites[aFormula.Item], aFormula);
end;

function TDrawingPlaces.Say(aFormula: TFormulaPlace; const aWhat: string): string;
begin
  Result := Format('the cells %s shown by an object of the drawing %s %s', [aFormula.Was, fSites[aFormula.Item].Part, aWhat]);
end;

function TDrawingPlaces.Refusal(aPlace: TPlace): string;
begin
  Result := '';
  var item: TAnchored := fObjects[aPlace.Item];
  var index: integer;
  var offset: Int64;
  var reads: boolean;
  if item.Anchor is TOneCellAnchorCT then
    reads := MarkerPlace(TOneCellAnchorCT(item.Anchor).From, aPlace.ByRows, index, offset)
  else
    reads := MarkerPlace(TTwoCellAnchorCT(item.Anchor).From, aPlace.ByRows, index, offset) and
      MarkerPlace(TTwoCellAnchorCT(item.Anchor).&To, aPlace.ByRows, index, offset);
  if not reads then
    Result := Format('a drawing''s object whose place does not read (%s)', [item.Part]);
end;

function TDrawingPlaces.Stays(aPlace: TPlace): boolean;
begin
  var item: TAnchored := fObjects[aPlace.Item];
  Result := aPlace.Aside(item.Covers) or
    not (item.Anchor is TOneCellAnchorCT) and (TTwoCellAnchorCT(item.Anchor).EditAs = steaAbsolute);
end;

// an object that keeps its size, or its place on the sheet, is measured
procedure TDrawingPlaces.Before(aPlace: TPlace);
begin
  var item: TAnchored := fObjects[aPlace.Item];
  var single: boolean := item.Anchor is TOneCellAnchorCT;
  if not Stays(aPlace) and (single or (TTwoCellAnchorCT(item.Anchor).EditAs = steaTwoCell)) then
    Exit;
  if fBefore = nil then
    fBefore := TAxis.Create(fStore, aPlace.ByRows);
  var index: integer;
  var offset: Int64;
  if single then
    MarkerPlace(TOneCellAnchorCT(item.Anchor).From, aPlace.ByRows, index, offset)
  else
  begin
    MarkerPlace(TTwoCellAnchorCT(item.Anchor).&To, aPlace.ByRows, index, offset);
    item.&To := fBefore.Start(index) + offset;
    MarkerPlace(TTwoCellAnchorCT(item.Anchor).From, aPlace.ByRows, index, offset);
  end;
  item.From := fBefore.Start(index) + offset;
  fObjects[aPlace.Item] := item;
end;

// its offset stays as written; a deleted cell's marker is at the start of what follows
procedure TDrawingPlaces.WithCell(aMarker: TMarkerCT; aByRows, aCellGone: boolean; aLine: integer);
begin
  if aCellGone then
    PlaceMarker(aMarker, aByRows, aLine - 1, 0)
  else if aByRows then
    aMarker.Row := aLine - 1
  else
    aMarker.Col := aLine - 1;
end;

// aDistance: from the sheet's top or left
procedure TDrawingPlaces.AtDistance(aMarker: TMarkerCT; aByRows: boolean; aDistance: Int64);
begin
  var index: integer;
  var offset: Int64;
  fAfter.Find(aDistance, index, offset);
  PlaceMarker(aMarker, aByRows, index, offset);
end;

procedure TDrawingPlaces.Moved(aPlace: TPlace);
begin
  var item: TAnchored := fObjects[aPlace.Item];
  fBook.Package.EditPart<TWsDrE>(item.Part);
  var free: boolean := Stays(aPlace);
  if free and (fAfter = nil) then
    fAfter := TAxis.Create(fStore, aPlace.ByRows);
  if free and (item.Anchor is TOneCellAnchorCT) then
    AtDistance(TOneCellAnchorCT(item.Anchor).From, aPlace.ByRows, item.From)
  else if free then
  begin
    AtDistance(TTwoCellAnchorCT(item.Anchor).From, aPlace.ByRows, item.From);
    AtDistance(TTwoCellAnchorCT(item.Anchor).&To, aPlace.ByRows, item.&To);
  end
  else if item.Anchor is TOneCellAnchorCT then
    WithCell(TOneCellAnchorCT(item.Anchor).From, aPlace.ByRows, aPlace.StartGone,
      IfThen(aPlace.ByRows, aPlace.Now.Top, aPlace.Now.Left))
  else
    MoveObject(aPlace, TTwoCellAnchorCT(item.Anchor), item);
end;

procedure TDrawingPlaces.MoveObject(aPlace: TPlace; aAnchor: TTwoCellAnchorCT; const aObject: TAnchored);
begin
  var byRows: boolean := aPlace.ByRows;
  if (aAnchor.EditAs <> steaTwoCell) and (fAfter = nil) then
    fAfter := TAxis.Create(fStore, byRows);
  var first: integer := IfThen(byRows, aPlace.Now.Top, aPlace.Now.Left);
  var last: integer := IfThen(byRows, aPlace.Now.Bottom, aPlace.Now.Right);
  WithCell(aAnchor.From, byRows, aPlace.StartGone, first);
  var index: integer;
  var offset: Int64;
  if aAnchor.EditAs = steaOneCell then
  begin
    MarkerPlace(aAnchor.From, byRows, index, offset);
    AtDistance(aAnchor.&To, byRows, fAfter.Start(index) + offset + aObject.&To - aObject.From);
    Exit;
  end;
  WithCell(aAnchor.&To, byRows, aPlace.EndGone, last);
  MarkerPlace(aAnchor.&To, byRows, index, offset);
  if aPlace.StartGone and (first = last) and (offset = 0) then
    Gone(aPlace);
end;

procedure TDrawingPlaces.Gone(aPlace: TPlace);
begin
  var item: TAnchored := fObjects[aPlace.Item];
  fBook.Package.EditPart<TWsDrE>(item.Part).TwoCellAnchor.Remove(TTwoCellAnchorCT(item.Anchor));
end;

function TCommentPlaces.Comments(aEdit: boolean): TCommentCTList;
begin
  if aEdit then
    Result := fBook.Package.EditPart<TCommentsE>(fPart).CommentList.Comment
  else
    Result := fBook.Package.Part<TCommentsE>(fPart).CommentList.Comment;
end;

procedure TCommentPlaces.List;
begin
  var package: TPackageOoxml := fBook.Package;
  for var relationship: TRelationshipOoxml in package.Relationships(fStore.Part) do
    if relationship.&Type.EndsWith(cThreadedComment) then
      Refuse('threaded comments' + cNotYet)
    else if relationship.&Type.EndsWith(cComments) then
      fPart := relationship.Part;
  if fPart = '' then
    Exit;
  if package.Part<TCommentsE>(fPart) = nil then
  begin
    Refuse(Format('notes that do not read (%s)', [fPart]));
    Exit;
  end;
  var notes: TCommentCTList := Comments(False);
  for var index: integer := 0 to notes.Count - 1 do
    Add(index, notes[index].Ref, TAreaRule.arMerged); // TRAP: a cell: arPlain keeps one on the last row reaching it
end;

function TCommentPlaces.Refusal(aPlace: TPlace): string;
begin
  Result := '';
  if aPlace.PushedOff then
    Result := cPushedOff;
end;

procedure TCommentPlaces.Moved(aPlace: TPlace);
begin
  Comments(True)[aPlace.Item].Ref := aPlace.Address;
end;

procedure TCommentPlaces.Gone(aPlace: TPlace);
begin
  Comments(True).Delete(aPlace.Item);
end;

procedure TCommentPlaces.Written;
begin
  if Comments(False).Count = 0 then
    fBook.Package.RemovePart(fStore.Part, fPart);
end;

destructor TVmlPlaces.Destroy;
begin
  fAxis.Free;
  inherited;
end;

class function TVmlPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frSheets;
end;

procedure TVmlPlaces.FindPart;
begin
  var sheet: TWorksheetE := fStore.Objects(False);
  if sheet.IsPresent('LegacyDrawing') then
    for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fStore.Part) do
      if (relationship.Id = sheet.LegacyDrawing.Id) and (relationship.Id <> '') then
        fPart := relationship.Part;
end;

procedure TVmlPlaces.ListFormulas;
begin
  AddControls;
  FindPart;
  if fPart <> '' then
    AddControlShapes;
end;

// the controls' own parts, and the sheet's list of them (an ActiveX one's cells are there)
procedure TVmlPlaces.AddControls;
const
  cFormulas: array[0 .. 3] of string = ('fmlaLink', 'fmlaRange', 'fmlaGroup', 'fmlaTxbx');
begin
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fStore.Part, '/ctrlProp') do
  begin
    var control: TFormControl := fBook.Package.Part<TFormControl>(relationship.Part);
    var text: string;
    if control <> nil then
      for var name: string in cFormulas do
        if control.XmlAttributes.TryGetValue(name, text) then
          AddOwn(relationship.Part, control, name, text);
  end;
  var sheet: TWorksheetE := fStore.Objects(False);
  AddKept('', sheet); // Excel's own list: mc:AlternateContent
  if not sheet.IsPresent('Controls') then
    Exit;
  AddKept('', sheet.Controls);
  for var control: TControlCT in sheet.Controls.Control do
    if control.IsPresent('ControlPr') then
    begin
      AddOwn('', control.ControlPr, 'linkedCell', DecodeText(control.ControlPr.LinkedCell));
      AddOwn('', control.ControlPr, 'listFillRange', DecodeText(control.ControlPr.ListFillRange));
    end;
end;

const
  cVmlFormulas: array[0 .. 4] of string = ('FmlaLink', 'FmlaRange', 'FmlaPict', 'FmlaGroup', 'FmlaTxbx');

function VmlFormulas(aData: TClientDataE; const aName: string): TStringSTList;
begin
  case IndexStr(aName, cVmlFormulas) of
    0: Result := aData.FmlaLink;
    1: Result := aData.FmlaRange;
    2: Result := aData.FmlaPict;
    3: Result := aData.FmlaGroup;
  else
    Result := aData.FmlaTxbx;
  end;
end;

// the controls and camera pictures of the VML drawing, in groups too
procedure TVmlPlaces.AddControlShapes;
begin
  var drawing: TVmlDrawing := fBook.Package.Part<TVmlDrawing>(fPart);
  if drawing = nil then
    Exit;
  var found: TList<TXmlite> := TList<TXmlite>.Create;
  var seen: TDictionary<TBasite, boolean> := TDictionary<TBasite, boolean>.Create;
  try
    for var item: TBasite in drawing.XmlAny do
      if item is TShapeE then // most are notes: no walk of each
        for var data: TClientDataE in TShapeE(item).ClientData do
          found.Add(data)
      else
        FindObjects(item, [TClientDataE], found, seen);
    for var data: TXmlite in found do
      for var name: string in cVmlFormulas do
      begin
        var formulas: TStringSTList := VmlFormulas(TClientDataE(data), name);
        for var index: integer := 0 to formulas.Count - 1 do
          AddOwn(fPart, data, name, string(formulas[index]).Trim, index);
      end;
  finally
    seen.Free;
    found.Free;
  end;
end;

procedure TVmlPlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
  var site: TSite := fSites[aFormula.Item];
  if site.Part = '' then
    fStore.Objects(True)
  else if not Edits(site, aFormula) then
    Exit;
  if site.Index >= 0 then
    WriteKept(site, aFormula.Now)
  else if site.Owner is TFormControl then
    site.Owner.XmlAttributes[site.Name] := aFormula.Now
  else if site.Owner is TClientDataE then
    VmlFormulas(TClientDataE(site.Owner), site.Name)[site.Kept.Start] := aFormula.Now
  else if site.Name = 'linkedCell' then
    TControlPrCT(site.Owner).LinkedCell := aFormula.Now
  else
    TControlPrCT(site.Owner).ListFillRange := aFormula.Now;
end;

function TVmlPlaces.Say(aFormula: TFormulaPlace; const aWhat: string): string;
begin
  Result := Format('the cells %s of a control on %s %s', [aFormula.Was, fName, aWhat]);
end;

// told when any row or column from the note's cell to its box's end changes
procedure TVmlPlaces.List;
begin
  FindPart;
  if fPart = '' then
    Exit;
  var drawing: TVmlDrawing := fBook.Package.Part<TVmlDrawing>(fPart);
  if (drawing = nil) or (drawing.XmlUnknown.Count > 0) then
  begin
    Refuse(Format('notes whose drawing does not read (%s)', [fPart]));
    Exit;
  end;
  for var index: integer := 0 to drawing.XmlAny.Count - 1 do
  begin
    var item: TBasite := drawing.XmlAny[index];
    var cells: TArea;
    if NoteCells(item, cells) then
      AddWithLines(index, cells, TAreaRule.arPlain)
    else if not (item is TShapelayoutE) and not (item is TShapetypeE) then
      Refuse('shapes other than notes in the sheet''s VML drawing (Forms controls)' + cNotYet);
  end;
end;

// a part is edited only when it changes: one that did not read back exactly still saves
procedure TVmlPlaces.Moved(aPlace: TPlace);
begin
  if aPlace.StartGone then // the note's cell
    Gone(aPlace)
  else
  begin
    if fAxis = nil then
      fAxis := TAxis.Create(fStore, aPlace.ByRows);
    MoveBox(TShapeE(fBook.Package.EditPart<TVmlDrawing>(fPart).XmlAny[aPlace.Item]), aPlace.ByRows,
      IfThen(aPlace.ByRows, aPlace.Now.Top - aPlace.Was.Top, aPlace.Now.Left - aPlace.Was.Left));
  end;
end;

procedure TVmlPlaces.Gone(aPlace: TPlace);
begin
  fBook.Package.EditPart<TVmlDrawing>(fPart).XmlAny.Delete(aPlace.Item);
  fRemoved := True;
end;

// a note's box with its cell, aBy rows or columns on, and measured again
procedure TVmlPlaces.MoveBox(aShape: TShapeE; aByRows: boolean; aBy: integer);
var
  anchor: array[0 .. 7] of integer; // not an inline var: Delphi 10.3 takes no structured type there
begin
  var data: TClientDataE := aShape.ClientData[0];
  var text: string := string(data.Anchor[0]);
  var numbers: TArray<string> := text.Split([',']);
  for var k := 0 to High(anchor) do
    anchor[k] := StrToIntDef(numbers[k].Trim, 0);
  if aByRows then
    data.Row[0] := data.Row[0] + aBy
  else
    data.Column[0] := data.Column[0] + aBy;
  var first: integer := IfThen(aByRows, cBoxTop, cBoxLeft); // each edge's offset is next to it
  var last: integer := IfThen(aByRows, cBoxBottom, cBoxRight);
  var by: integer := Max(aBy, -anchor[first]); // never above the first row or column
  Inc(anchor[first], by);
  Inc(anchor[last], by);
  var spaces: string := text.Substring(0, text.Length - text.TrimLeft.Length);
  text := spaces + IntToStr(anchor[0]);
  for var k := 1 to High(anchor) do
    text := text + ', ' + IntToStr(anchor[k]);
  data.Anchor[0] := text;
  var boxStart: Int64 := BoxEdge(fAxis, anchor[first], anchor[first + 1]);
  var boxEnd: Int64 := BoxEdge(fAxis, anchor[last], anchor[last + 1]);
  var size: string := VmlLength(Max(boxEnd - boxStart, 0));
  if aByRows then
    aShape.Style := StyleWith(StyleWith(aShape.Style, 'margin-top', VmlLength(boxStart)), 'height', size)
  else
    aShape.Style := StyleWith(StyleWith(aShape.Style, 'margin-left', VmlLength(boxStart)), 'width', size);
end;

procedure TVmlPlaces.Written;
begin
  if not fRemoved then
    Exit;
  var drawing: TVmlDrawing := fBook.Package.Part<TVmlDrawing>(fPart);
  NumberBoxes(drawing);
  for var item: TBasite in drawing.XmlAny do
    if item is TShapeE then
      Exit;
  fBook.Package.RemovePart(fStore.Part, fPart);
  fStore.Objects(True).Clear('LegacyDrawing');
end;

end.
