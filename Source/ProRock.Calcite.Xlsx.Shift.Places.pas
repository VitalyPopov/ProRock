unit ProRock.Calcite.Xlsx.Shift.Places;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.Generics.Collections, ProRock.Xmlite, ProRock.Calcite.Shift.Places, ProRock.Calcite.Xlsx,
  ProRock.Calcite.Xlsx.Sheet;

type
  // whose formulas a feature lists: no sheet's, every sheet's (but a deleted one's), every other sheet's, the workbook's once
  TFormulaReach = (frNone, frSheets, frOthers, frBook);

  // what a table's own operation says of its new column or row
  TTableInput = record
    ColumnName: string; // '': Excel's ColumnN
    TakesInsertRow: boolean; // the empty table's insert row is the first of the new ones
  end;

  // the addresses of one of a worksheet's elements, and its formulas
  TXlsxPlaces = class(TPlaces)
  protected
    fBook: TXlsxBook;
    fStore: TXlsxSheet;
    fName: string; // the sheet's
    fTable: TXlsxTable; // whose addresses they are; Table nil: the sheet's own
    fSheetGone: boolean;
  public
    class function Reach: TFormulaReach; virtual;
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet); virtual;
    constructor CreateFor(aBook: TXlsxBook; aSheet: TXlsxNamedSheet; const aTable: TXlsxTable);
    // the features of its kind on the sheet: one, but for the tables
    class function All(aBook: TXlsxBook; aSheet: TXlsxNamedSheet): TArray<TXlsxPlaces>; virtual;
    // what a table's own operation says, for the table its change joins; the others have no use for it
    procedure TakeInput(const aInput: TTableInput); virtual;
    property Table: TXlsxTable read fTable;
    // the change deletes the sheet
    property SheetGone: boolean read fSheetGone write fSheetGone;
  end;

  TXlsxPlacesClass = class of TXlsxPlaces;

  // a formula in the text of an element kept as read: its characters from Start, and what they say
  TKeptFormula = record
    Start, Count: integer;
    Text: string;
    InAttribute: boolean;
    // aXml with aText in its place
    function Put(const aXml, aText: string): string;
  end;

  // formulas in elements kept as read (XmlUnknown), by where each stands in the text, in a drawing's shapes; sheets' names in links
  TKeptPlaces = class(TXlsxPlaces)
  protected type
    // where a formula is: Owner's own property or attribute (cOwn), its XmlUnknown[Index], cPivotSheet, the part's relationship (cTarget)
    TSite = record
      Part: string; // '': the worksheet itself
      Owner: TXmlite;
      Index: integer;
      Kept: TKeptFormula;
      Name: string; // the attribute's, the VML element's, the relationship's id
    end;
  private
    procedure AddShapes(const aPart: string; aObject: TBasite);
  protected
    fSites: TList<TSite>;
    procedure AddKept(const aPart: string; aOwner: TXmlite);
    procedure WriteKept(const aSite: TSite; const aText: string);
    procedure AddOwn(const aPart: string; aOwner: TXmlite; const aName, aText: string; aIndex: integer = 0);
    // a sheet's name in a link into the workbook (Data!A1, #'My data'!A1), listed when a sheet is renamed
    procedure AddLink(const aPart: string; aOwner: TXmlite; const aName, aLink: string; aIndex: integer);
    function LinkNow(const aSite: TSite; const aLink, aSheet: string): string;
    // the links of a part's own relationships
    procedure AddTargets(const aPart: string);
    // the shapes of a sheet's drawing and of a chart's own: the cell each shows (textlink), a camera picture's cells, their links
    procedure AddDrawing(const aPart: string);
    procedure AddUserShapes(const aPart: string);
    // what AddTargets, AddDrawing and AddUserShapes listed
    procedure WriteShape(const aSite: TSite; aFormula: TFormulaPlace);
    // its part may be written: else it stays, noted
    function Edits(const aSite: TSite; aFormula: TFormulaPlace): boolean;
  public
    constructor Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet); override;
    destructor Destroy; override;
  end;

const
  cNotYet = ', which Calcite does not move yet';

  // a site's Index
  cOwn = -1;
  cPivotSheet = -2;
  cTarget = -3;

// the formulas of an element kept as read (f, sqref, cKeptAttributes) in their order; one whose text does not read as XML is left out
function KeptFormulas(const aXml: string): TArray<TKeptFormula>;

// the objects of aClasses in aObject, itself too
procedure FindObjects(aObject: TBasite; const aClasses: array of TXmliteClass; aFound: TList<TXmlite>;
  aSeen: TDictionary<TBasite, boolean>);

implementation

uses System.SysUtils, System.StrUtils, ProRock.Calcite.Utility, ProRock.Office.Ooxml, ProRock.Xmlite.Schema.Ooxml.DmlSheet,
  ProRock.Xmlite.Schema.Ooxml.DmlChart, ProRock.Xmlite.Schema.Ooxml.DmlChartDraw;

constructor TXlsxPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet);
begin
  inherited Create;
  fBook := aBook;
  fStore := aSheet.Store;
  fName := aSheet.Name;
end;

constructor TXlsxPlaces.CreateFor(aBook: TXlsxBook; aSheet: TXlsxNamedSheet; const aTable: TXlsxTable);
begin
  Create(aBook, aSheet);
  fTable := aTable;
end;

class function TXlsxPlaces.Reach: TFormulaReach;
begin
  Result := TFormulaReach.frNone;
end;

class function TXlsxPlaces.All(aBook: TXlsxBook; aSheet: TXlsxNamedSheet): TArray<TXlsxPlaces>;
begin
  Result := [Create(aBook, aSheet)];
end;

procedure TXlsxPlaces.TakeInput(const aInput: TTableInput);
begin
end;

// past the next start tag, False: no more; aName: '' for an empty element; aFormulas: with its attributes that are formulas
function NextStartTag(var aCursor: PChar; aText, aFinish: PChar; out aName: string; var aFormulas: TArray<TKeptFormula>): boolean;
const
  // the cell a shape shows, a camera picture's cells, an ActiveX control's
  cKeptAttributes: array[0 .. 3] of string = ('textlink', 'cellRange', 'linkedCell', 'listFillRange');
begin
  Result := False;
  while TReaderXmlite.MoveToChar(aCursor, '<') do
    if (aCursor[1] = '!') or (aCursor[1] = '?') then
    begin
      if not TReaderXmlite.PassMarkup(aCursor) then
        Exit;
    end
    else if aCursor[1] = '/' then
      Inc(aCursor)
    else
    begin
      Inc(aCursor);
      var start: PChar := aCursor;
      while (aCursor^ > ' ') and (aCursor^ <> '/') and (aCursor^ <> '>') do
        Inc(aCursor);
      SetString(aName, start, aCursor - start);
      var attribute: TXmlAttribute;
      while TReaderXmlite.NextAttribute(aCursor, aFinish, attribute) do
        for var known: string in cKeptAttributes do
          if (attribute.ValueSize > 0) and (attribute.NameSize = known.Length) and
            CompareMem(attribute.Name, PChar(known), known.Length * SizeOf(Char)) then
          begin
            var kept: TKeptFormula;
            kept.Start := attribute.Value - aText;
            kept.Count := attribute.ValueSize;
            kept.InAttribute := True;
            var value: string;
            SetString(value, attribute.Value, attribute.ValueSize);
            if TReaderXmlite.UnescapeText(value, kept.Text) then
              aFormulas := aFormulas + [kept];
          end;
      if aCursor = nil then
        Exit;
      if aCursor^ = '/' then
        aName := '';
      Inc(aCursor);
      Exit(True);
    end;
end;

function TKeptFormula.Put(const aXml, aText: string): string;
begin
  var escaped: string := TWriterXmlite.EscapeText(aText);
  if InAttribute then
    escaped := escaped.Replace('"', '&quot;').Replace('''', '&apos;');
  Result := aXml.Substring(0, Start) + escaped + aXml.Substring(Start + Count);
end;

function KeptFormulas(const aXml: string): TArray<TKeptFormula>;
begin
  Result := nil;
  var cursor: PChar := PChar(aXml);
  var finish: PChar := cursor + aXml.Length;
  var name: string;
  while NextStartTag(cursor, PChar(aXml), finish, name, Result) do
  begin
    if not MatchStr(name.Substring(name.IndexOf(':') + 1), ['f', 'sqref']) then
      Continue;
    var start: PChar := cursor;
    while TReaderXmlite.MoveToChar(cursor, '<') and ((cursor[1] = '!') or (cursor[1] = '?')) and
      TReaderXmlite.PassMarkup(cursor) do
      ;
    if (cursor^ <> '<') or (cursor[1] <> '/') then
      Continue; // not text alone
    var kept: TKeptFormula;
    kept.Start := start - PChar(aXml);
    kept.Count := cursor - start;
    kept.InAttribute := False;
    if TReaderXmlite.UnescapeText(aXml.Substring(kept.Start, kept.Count), kept.Text) then
      Result := Result + [kept];
  end;
end;

procedure FindObjects(aObject: TBasite; const aClasses: array of TXmliteClass; aFound: TList<TXmlite>;
  aSeen: TDictionary<TBasite, boolean>);
begin
  if aSeen.ContainsKey(aObject) then
    Exit;
  aSeen.Add(aObject, True);
  for var kind: TXmliteClass in aClasses do
    if aObject is kind then
      aFound.Add(TXmlite(aObject));
  for var element: TProperty in aObject.Meta.Xmlite.Elements.Values do
    case element.PropertyType of
      TPropertyType.ptBasite:
        begin
          var child: TBasite := TPropertyBasite(element).ObjectPointer(aObject)^;
          if child <> nil then
            FindObjects(child, aClasses, aFound, aSeen);
        end;
      TPropertyType.ptBasiteList:
        begin
          var list: TBasiteList := TPropertyBasiteList(element).ObjectPointer(aObject)^;
          if list <> nil then
            for var child: TBasite in list do
              FindObjects(child, aClasses, aFound, aSeen);
        end;
    end;
  if aObject.Meta.Xmlite.IsTXmlite then
    for var child: TBasite in TXmlite(aObject).XmlAny do
      FindObjects(child, aClasses, aFound, aSeen);
end;

constructor TKeptPlaces.Create(aBook: TXlsxBook; aSheet: TXlsxNamedSheet);
begin
  inherited;
  fSites := TList<TSite>.Create;
end;

destructor TKeptPlaces.Destroy;
begin
  fSites.Free;
  inherited;
end;

procedure TKeptPlaces.AddKept(const aPart: string; aOwner: TXmlite);
begin
  var site: TSite;
  site.Part := aPart;
  site.Owner := aOwner;
  for var index: integer := 0 to aOwner.XmlUnknown.Count - 1 do
    for var kept: TKeptFormula in KeptFormulas(aOwner.XmlUnknown[index].Xml) do
    begin
      site.Index := index;
      site.Kept := kept;
      AddFormula(aOwner, fSites.Add(site), kept.Text);
    end;
end;

// TRAP: the later formulas of an element are written first, so where the others start still holds
procedure TKeptPlaces.WriteKept(const aSite: TSite; const aText: string);
begin
  var element: TXmliteUnknown := aSite.Owner.XmlUnknown[aSite.Index];
  var there: string;
  if not TReaderXmlite.UnescapeText(element.Xml.Substring(aSite.Kept.Start, aSite.Kept.Count), there) or (there <> aSite.Kept.Text) then
    Exit; // two sheets with one drawing: written already
  element.Xml := aSite.Kept.Put(element.Xml, aText);
  aSite.Owner.XmlUnknown[aSite.Index] := element;
end;

procedure TKeptPlaces.AddOwn(const aPart: string; aOwner: TXmlite; const aName, aText: string; aIndex: integer);
begin
  var site: TSite := Default(TSite);
  site.Part := aPart;
  site.Owner := aOwner;
  site.Index := cOwn;
  site.Kept.Start := aIndex; // of several the same
  site.Name := aName;
  AddFormula(aOwner, fSites.Add(site), aText);
end;

procedure TKeptPlaces.AddLink(const aPart: string; aOwner: TXmlite; const aName, aLink: string; aIndex: integer);
begin
  var first: integer := Ord(aLink.StartsWith('#'));
  var last: integer := aLink.LastIndexOf('!');
  if last <= first then // a name, an address of its own sheet
    Exit;
  var site: TSite := Default(TSite);
  site.Part := aPart;
  site.Owner := aOwner;
  site.Index := aIndex;
  site.Name := aName;
  site.Kept.Start := first;
  site.Kept.Count := last - first;
  var sheet: string := aLink.Substring(first, last - first);
  if (sheet.Length > 1) and sheet.StartsWith('''') and sheet.EndsWith('''') then
    sheet := sheet.Substring(1, sheet.Length - 2).Replace('''''', '''');
  AddSheetName(aOwner, fSites.Add(site), sheet);
end;

function TKeptPlaces.LinkNow(const aSite: TSite; const aLink, aSheet: string): string;
begin
  Result := aLink.Substring(0, aSite.Kept.Start) + TUtility.QuotedSheet(aSheet) + aLink.Substring(aSite.Kept.Start + aSite.Kept.Count);
end;

procedure TKeptPlaces.AddTargets(const aPart: string);
begin
  if Change.SheetNames = nil then
    Exit;
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(aPart, '/hyperlink') do
    if relationship.Target.StartsWith('#') then
      AddLink(aPart, nil, relationship.Id, relationship.Target, cTarget);
end;

// only what holds shapes is gone into, not what a shape is made of
procedure TKeptPlaces.AddShapes(const aPart: string; aObject: TBasite);
const
  cHolders: array[0 .. 8] of TXmliteClass = (TWsDrE, TTwoCellAnchorCT, TOneCellAnchorCT, TAbsoluteAnchorCT,
    ProRock.Xmlite.Schema.Ooxml.DmlSheet.TGroupShapeCT, TUserShapesE, TRelSizeAnchorCT, TAbsSizeAnchorCT,
    ProRock.Xmlite.Schema.Ooxml.DmlChartDraw.TGroupShapeCT);
begin
  if aObject is ProRock.Xmlite.Schema.Ooxml.DmlSheet.TShapeCT then
    AddOwn(aPart, TXmlite(aObject), '', ProRock.Xmlite.Schema.Ooxml.DmlSheet.TShapeCT(aObject).Textlink)
  else if aObject is ProRock.Xmlite.Schema.Ooxml.DmlChartDraw.TShapeCT then
    AddOwn(aPart, TXmlite(aObject), '', ProRock.Xmlite.Schema.Ooxml.DmlChartDraw.TShapeCT(aObject).Textlink);
  var holds: boolean := False;
  for var holder: TXmliteClass in cHolders do
    holds := holds or (aObject is holder);
  if not holds then
    Exit;
  AddKept(aPart, TXmlite(aObject)); // the camera pictures, their anchors too: mc:AlternateContent
  for var element: TProperty in aObject.Meta.Xmlite.Elements.Values do
    if element.PropertyType = TPropertyType.ptBasite then
      AddShapes(aPart, TPropertyBasite(element).ObjectPointer(aObject)^)
    else if element.PropertyType = TPropertyType.ptBasiteList then
    begin
      var list: TBasiteList := TPropertyBasiteList(element).ObjectPointer(aObject)^;
      if list <> nil then
        for var child: TBasite in list do
          AddShapes(aPart, child);
    end;
end;

procedure TKeptPlaces.AddDrawing(const aPart: string);
begin
  AddTargets(aPart);
  AddShapes(aPart, fBook.Package.Part<TWsDrE>(aPart));
end;

procedure TKeptPlaces.AddUserShapes(const aPart: string);
begin
  AddTargets(aPart);
  AddShapes(aPart, fBook.Package.Part<TUserShapesE>(aPart));
end;

function TKeptPlaces.Edits(const aSite: TSite; aFormula: TFormulaPlace): boolean;
begin
  Result := fBook.Package.EditExact(aSite.Part);
  if not Result then
    Note(Format('%s in %s kept as it was, for that part did not read whole', [aFormula.Was, aSite.Part]));
end;

procedure TKeptPlaces.WriteShape(const aSite: TSite; aFormula: TFormulaPlace);
begin
  if aSite.Index = cTarget then
  begin
    for var relationship: TRelationshipOoxml in fBook.Package.Relationships(aSite.Part) do
      if relationship.Id = aSite.Name then
        fBook.Package.SetTarget(aSite.Part, aSite.Name, LinkNow(aSite, relationship.Target, aFormula.Now));
  end
  else if not Edits(aSite, aFormula) then
    Exit
  else if aSite.Index >= 0 then
    WriteKept(aSite, aFormula.Now)
  else if aSite.Owner is ProRock.Xmlite.Schema.Ooxml.DmlSheet.TShapeCT then
    ProRock.Xmlite.Schema.Ooxml.DmlSheet.TShapeCT(aSite.Owner).Textlink := aFormula.Now
  else
    ProRock.Xmlite.Schema.Ooxml.DmlChartDraw.TShapeCT(aSite.Owner).Textlink := aFormula.Now;
end;

end.
