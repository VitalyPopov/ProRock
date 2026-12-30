unit ProRock.Calcite.Xlsx.Drawings;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.Generics.Collections, ProRock.Xmlite, ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Xmlite.Schema.Ooxml.DmlSheet,
  ProRock.Xmlite.Schema.Ooxml.Vml, ProRock.Calcite.Utility, ProRock.Calcite.Shift.Places, ProRock.Calcite.Xlsx, ProRock.Calcite.Xlsx.Sheet,
  ProRock.Calcite.Xlsx.Shift.Places, ProRock.Calcite.Xlsx.Anchors;

type
  // the drawings' objects (xdr:twoCellAnchor, xdr:oneCellAnchor), each by its anchor's kind; the cells its shapes show, on every sheet
  TDrawingPlaces = class(TKeptPlaces)
  private type
    // an object and, when it is measured, where it started and ended on the changed axis before the change
    TAnchored = record
      Part: string;
      Anchor: TXmlite; // a wrapped one's place alone, fPlaces'
      Kept, Index: integer; // a wrapped one: the drawing's kept element, which anchor in it; Kept -1: it is not
      Shape: string; // the number of one with other places; '': a group, or it has none
      Group: TArray<TGroupedShape>; // a group's controls
      Covers: TArea; // the cells under it
      From, &To: Int64;
    end;
  private
    fObjects: TList<TAnchored>;
    fPlaces: TObjectList<TXmlite>;
    fOthers: TOtherAnchors; // nil until one with other places is listed
    fListed: TDictionary<string, boolean>; // the shapes the drawing leads, by their numbers
    fBoxes: TDictionary<string, boolean>; // the VML's own, the same
    fParts: TDictionary<string, boolean>; // the drawings listed
    fByRows: boolean;
    // the changed axis before the change and after it, nil until something is measured
    fBefore, fAfter: TAxis;
    procedure AddObject(const aItem: TAnchored; aFrom, aTo: TMarkerCT);
    procedure AddPlain(const aPart: string; aAnchor: TXmlite; aFrom, aTo: TMarkerCT);
    procedure AddWrapped(const aPart: string; aKept: integer; const aXml: string);
    // the controls the VML drawing has alone (Excel 2007): their boxes lead
    procedure AddBoxes;
    function Others: TOtherAnchors;
    function IsBox(const aObject: TAnchored): boolean;
    procedure Lead(const aShape: string; const aGroup: TArray<TGroupedShape>);
    // a wrapped one's new place into the drawing's text; aAnchor nil: it is gone
    procedure WriteWrapped(const aObject: TAnchored; aAnchor: TXmlite);
    // a group's own place, in EMUs: TRAP: Excel reads it, not the anchor, for one with a group of controls inside
    procedure WriteGroup(const aObject: TAnchored; aStart, aSize: Int64);
    // the same for its other places, a group's controls' too
    procedure ChangeOthers(const aObject: TAnchored; aAnchor: TXmlite);
    // it keeps its place on the sheet
    function Stays(aPlace: TPlace): boolean;
    procedure WithCell(aMarker: TMarkerCT; aByRows, aCellGone: boolean; aLine: integer);
    procedure AtDistance(aMarker: TMarkerCT; aByRows: boolean; aDistance: Int64);
    // False: nothing of it is left
    function MoveObject(aPlace: TPlace; aAnchor: TTwoCellAnchorCT; const aObject: TAnchored): boolean;
  protected
    procedure List; override;
    procedure ListFormulas; override;
    procedure FormulaMoved(aFormula: TFormulaPlace); override;
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; override;
    function Refusal(aPlace: TPlace): string; override;
    procedure Before(aPlace: TPlace); override;
    procedure Moved(aPlace: TPlace); override;
    procedure Gone(aPlace: TPlace); override;
    procedure Written; override;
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

uses System.SysUtils, System.StrUtils, System.Math, System.Generics.Defaults, ProRock.Office.Ooxml,
  ProRock.Xmlite.Schema.Ooxml.DmlMain, ProRock.Xmlite.Schema.Ooxml.VmlExcel, ProRock.Calcite.Shift;

// a VML note's cells: from its own one to its box's last row and column; False for a shape that is no note
function NoteCells(aItem: TBasite; out aCells: TArea): boolean;
begin
  Result := False;
  if not (aItem is TShapeE) or (TShapeE(aItem).ClientData.Count <> 1) then
    Exit;
  var data: TClientDataE := TShapeE(aItem).ClientData[0];
  if (data.ObjectType <> stotNote) or (data.Row.Count <> 1) or (data.Column.Count <> 1) then
    Exit;
  var box: TArray<integer>;
  if not BoxNumbers(TShapeE(aItem), box) then
    Exit;
  aCells.Top := data.Row[0] + 1;
  aCells.Left := data.Column[0] + 1;
  aCells.Bottom := Max(aCells.Top, box[cBoxBottom] + 1);
  aCells.Right := Max(aCells.Left, box[cBoxRight] + 1);
  Result := True;
end;

// a note box's edge on the axis: its row's or column's start and its offset in pixels, never past that row or column
function BoxEdge(aAxis: TAxis; aIndex, aPixels: integer): Int64;
const
  cPixel = 9525;
begin
  Result := aAxis.Start(aIndex) + Min(Int64(aPixels) * cPixel, aAxis.Start(aIndex + 1) - aAxis.Start(aIndex));
end;

constructor TDrawingPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet);
begin
  inherited;
  fObjects := TList<TAnchored>.Create;
  fPlaces := TObjectList<TXmlite>.Create;
  fListed := TDictionary<string, boolean>.Create;
  fBoxes := TDictionary<string, boolean>.Create;
  fParts := TDictionary<string, boolean>.Create(TIStringComparer.Ordinal);
end;

destructor TDrawingPlaces.Destroy;
begin
  fBefore.Free;
  fAfter.Free;
  fOthers.Free;
  fParts.Free;
  fBoxes.Free;
  fListed.Free;
  fPlaces.Free;
  fObjects.Free;
  inherited;
end;

function TDrawingPlaces.Others: TOtherAnchors;
begin
  if fOthers = nil then
    fOthers := TOtherAnchors.Create(fBook, fStore);
  Result := fOthers;
end;

function TDrawingPlaces.IsBox(const aObject: TAnchored): boolean;
begin
  Result := (aObject.Kept < 0) and (aObject.Shape <> '');
end;

procedure TDrawingPlaces.Lead(const aShape: string; const aGroup: TArray<TGroupedShape>);
begin
  fListed.AddOrSetValue(aShape, True);
  for var shape: TGroupedShape in aGroup do
    fListed.AddOrSetValue(shape.Shape, True);
end;

procedure TDrawingPlaces.AddPlain(const aPart: string; aAnchor: TXmlite; aFrom, aTo: TMarkerCT);
begin
  var item: TAnchored := Default(TAnchored);
  item.Part := aPart;
  item.Anchor := aAnchor;
  item.Kept := -1;
  if aAnchor.IsPresent('GrpSp') then
    item.Group := GroupedIn(aAnchor);
  Lead('', item.Group);
  AddObject(item, aFrom, aTo);
end;

procedure TDrawingPlaces.AddWrapped(const aPart: string; aKept: integer; const aXml: string);
begin
  var anchors: TArray<TWrappedAnchor> := WrappedAnchors(aXml);
  for var index: integer := 0 to High(anchors) do
  begin
    var item: TAnchored := Default(TAnchored);
    item.Part := aPart;
    item.Anchor := anchors[index].Anchor;
    item.Kept := aKept;
    item.Index := index;
    item.Shape := anchors[index].Shape;
    item.Group := anchors[index].Group;
    Lead(item.Shape, item.Group);
    fPlaces.Add(item.Anchor);
    if item.Anchor is TOneCellAnchorCT then
    begin
      AddObject(item, TOneCellAnchorCT(item.Anchor).From, TOneCellAnchorCT(item.Anchor).From);
      Continue;
    end;
    var anchor: TTwoCellAnchorCT := TTwoCellAnchorCT(item.Anchor);
    Others.Read(item.Shape, anchor);
    AddObject(item, anchor.From, anchor.&To);
  end;
end;

procedure TDrawingPlaces.AddBoxes;
begin
  var part: string := VmlPart(fBook, fStore);
  if part = '' then
    Exit;
  var drawing: TVmlDrawing := fBook.Package.Part<TVmlDrawing>(part);
  if (drawing = nil) or not fBook.Package.IsExact(part) then // TVmlPlaces refuses it
    Exit;
  for var shape: TBasite in drawing.XmlAny do
  begin
    var cells: TArea;
    if not (shape is TShapeE) or NoteCells(shape, cells) then
      Continue;
    var item: TAnchored := Default(TAnchored);
    item.Part := part;
    item.Kept := -1;
    item.Shape := ShapeNumber(TShapeE(shape));
    var twice: boolean := not fBoxes.TryAdd(item.Shape, True); // which of them moves is not known
    if not twice and (item.Shape <> '') and fListed.ContainsKey(item.Shape) then
      Continue;
    var anchor: TTwoCellAnchorCT := BoxAnchor(TShapeE(shape));
    if twice or (anchor = nil) or (item.Shape = '') or (TShapeE(shape).ClientData[0].ObjectType = stotNote) then
    begin
      anchor.Free;
      Refuse(Format('a note or a control whose place does not read (%s)', [part]));
      Exit;
    end;
    fPlaces.Add(anchor);
    item.Anchor := anchor;
    Others.Read(item.Shape, anchor);
    AddObject(item, anchor.From, anchor.&To);
  end;
end;

procedure TDrawingPlaces.AddObject(const aItem: TAnchored; aFrom, aTo: TMarkerCT);
begin
  var item: TAnchored := aItem;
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
    if relationship.&Type.EndsWith(cDrawing) and not fParts.ContainsKey(relationship.Part) then
    begin
      fParts.Add(relationship.Part, True);
      var drawing: TWsDrE := package.Part<TWsDrE>(relationship.Part);
      if drawing = nil then
      begin
        Refuse(Format('a drawing that does not read (%s)', [relationship.Part]));
        Exit;
      end;
      for var anchor: TTwoCellAnchorCT in drawing.TwoCellAnchor do
        AddPlain(relationship.Part, anchor, anchor.From, anchor.&To);
      for var anchor: TOneCellAnchorCT in drawing.OneCellAnchor do
        AddPlain(relationship.Part, anchor, anchor.From, anchor.From);
      for var index: integer := 0 to drawing.XmlUnknown.Count - 1 do
        AddWrapped(relationship.Part, index, drawing.XmlUnknown[index].Xml);
    end;
  AddBoxes;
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
  for var shape: TGroupedShape in item.Group do // one-celled, a group has its size elsewhere
    if IsNan(shape.Starts[aPlace.ByRows] + shape.Ends[aPlace.ByRows]) or (item.Anchor is TOneCellAnchorCT) then
      reads := False;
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
  if not IsBox(item) then
    fBook.Package.EditPart<TWsDrE>(item.Part);
  fByRows := aPlace.ByRows;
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
  else if not MoveObject(aPlace, TTwoCellAnchorCT(item.Anchor), item) then
  begin
    Gone(aPlace);
    Exit;
  end;
  if item.Kept >= 0 then
    WriteWrapped(item, item.Anchor);
  ChangeOthers(item, item.Anchor);
end;

function TDrawingPlaces.MoveObject(aPlace: TPlace; aAnchor: TTwoCellAnchorCT; const aObject: TAnchored): boolean;
begin
  Result := True;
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
  Result := not aPlace.StartGone or (first <> last) or (offset <> 0);
end;

procedure TDrawingPlaces.Gone(aPlace: TPlace);
begin
  var item: TAnchored := fObjects[aPlace.Item];
  if item.Kept >= 0 then
    WriteWrapped(item, nil)
  else if not IsBox(item) then
    fBook.Package.EditPart<TWsDrE>(item.Part).TwoCellAnchor.Remove(TTwoCellAnchorCT(item.Anchor));
  ChangeOthers(item, nil);
end;

procedure TDrawingPlaces.WriteWrapped(const aObject: TAnchored; aAnchor: TXmlite);
begin
  var drawing: TWsDrE := fBook.Package.EditPart<TWsDrE>(aObject.Part);
  var kept: TXmliteUnknown := drawing.XmlUnknown[aObject.Kept];
  kept.Xml := WithAnchor(kept.Xml, aObject.Index, aAnchor);
  if kept.Xml = '' then // TRAP: not deleted: the objects' order, which lies over which, counts the kept elements
    kept.Namespaces := nil;
  drawing.XmlUnknown[aObject.Kept] := kept;
end;

procedure TDrawingPlaces.WriteGroup(const aObject: TAnchored; aStart, aSize: Int64);
begin
  if aObject.Kept >= 0 then
  begin
    var drawing: TWsDrE := fBook.Package.EditPart<TWsDrE>(aObject.Part);
    var kept: TXmliteUnknown := drawing.XmlUnknown[aObject.Kept];
    kept.Xml := WithGroupPlace(kept.Xml, aObject.Index, fByRows, aStart, aSize);
    drawing.XmlUnknown[aObject.Kept] := kept;
    Exit;
  end;
  var place: TGroupTransform2DCT := TTwoCellAnchorCT(aObject.Anchor).GrpSp.GrpSpPr.Xfrm;
  if fByRows then
  begin
    place.Off.Y := IntToStr(aStart);
    place.Ext.Cy := aSize;
  end
  else
  begin
    place.Off.X := IntToStr(aStart);
    place.Ext.Cx := aSize;
  end;
end;

procedure TDrawingPlaces.ChangeOthers(const aObject: TAnchored; aAnchor: TXmlite);
begin
  if (aObject.Shape <> '') and ((aAnchor = nil) or (aAnchor is TTwoCellAnchorCT)) then
    Others.Changed(aObject.Shape, TTwoCellAnchorCT(aAnchor));
  if aObject.Group = nil then
    Exit;
  var startAt, endAt: Int64;
  if aAnchor <> nil then
  begin
    if fAfter = nil then
      fAfter := TAxis.Create(fStore, fByRows);
    var index: integer;
    MarkerPlace(TTwoCellAnchorCT(aAnchor).From, fByRows, index, startAt);
    Inc(startAt, fAfter.Start(index));
    MarkerPlace(TTwoCellAnchorCT(aAnchor).&To, fByRows, index, endAt);
    Inc(endAt, fAfter.Start(index));
    WriteGroup(aObject, startAt, endAt - startAt);
  end;
  for var shape: TGroupedShape in aObject.Group do
    if aAnchor = nil then
      Others.Changed(shape.Shape, nil)
    else
      Others.ChangedInGroup(shape, startAt, endAt, fAfter, fByRows);
end;

procedure TDrawingPlaces.Written;
begin
  if fOthers = nil then
    Exit;
  if fAfter = nil then
    fAfter := TAxis.Create(fStore, fByRows);
  fOthers.Write(fAfter, fByRows);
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

procedure TVmlPlaces.ListFormulas;
begin
  AddControls;
  fPart := VmlPart(fBook, fStore);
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
  fPart := VmlPart(fBook, fStore);
  if fPart = '' then
    Exit;
  var drawing: TVmlDrawing := fBook.Package.Part<TVmlDrawing>(fPart);
  if (drawing = nil) or (drawing.XmlUnknown.Count > 0) or not fBook.Package.IsExact(fPart) then
  begin
    Refuse(Format('notes or controls whose drawing does not read (%s)', [fPart]));
    Exit;
  end;
  for var index: integer := 0 to drawing.XmlAny.Count - 1 do
  begin
    var item: TBasite := drawing.XmlAny[index];
    var cells: TArea;
    if NoteCells(item, cells) then
      AddWithLines(index, cells, TAreaRule.arPlain)
    else if not (item is TShapelayoutE) and not (item is TShapetypeE) and not (item is TShapeE) then // a TShapeE: TDrawingPlaces
      Refuse('a group or a drawn shape of the sheet''s VML drawing' + cNotYet);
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
begin
  var data: TClientDataE := aShape.ClientData[0];
  var anchor: TArray<integer>;
  BoxNumbers(aShape, anchor);
  if aByRows then
    data.Row[0] := data.Row[0] + aBy
  else
    data.Column[0] := data.Column[0] + aBy;
  var first: integer := IfThen(aByRows, cBoxTop, cBoxLeft); // each edge's offset is next to it
  var last: integer := IfThen(aByRows, cBoxBottom, cBoxRight);
  var by: integer := Max(aBy, -anchor[first]); // never above the first row or column
  Inc(anchor[first], by);
  Inc(anchor[last], by);
  PlaceBox(aShape, anchor, aByRows, BoxEdge(fAxis, anchor[first], anchor[first + 1]), BoxEdge(fAxis, anchor[last], anchor[last + 1]));
end;

procedure TVmlPlaces.Written;
begin
  if fRemoved then
    SettleVml(fBook, fStore);
end;

end.
