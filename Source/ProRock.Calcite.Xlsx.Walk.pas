unit ProRock.Calcite.Xlsx.Walk;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.SysUtils, System.Generics.Collections, ProRock.Xmlite, ProRock.Office.Ooxml,
  ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Calcite.Utility, ProRock.Calcite.Aspects,
  ProRock.Calcite.Xlsx, ProRock.Calcite.Xlsx.Rows, ProRock.Calcite.Xlsx.Sheet;

type
  // a worksheet as the walk sees it: its name, its storage
  TXlsxWalkSheet = class
  private
    fName: string;
    fStore: TXlsxSheet;
  public
    constructor Create(const aName: string; aStore: TXlsxSheet);
    property Name: string read fName;
    property Store: TXlsxSheet read fStore;
  end;

  // the workbook's worksheets in order, for one insert, delete or sheet delete
  TXlsxWalk = class
  protected
    fBook: TXlsxBook;
    fSheets: TObjectList<TXlsxWalkSheet>;
    fUnknownExtensions: TUnknownExtensions;
    fNotes: TList<string>;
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

  // a sheet deleted: the sheet itself, its entry, its parts and those only they lead to
  TSheetRemoval = class
  private
    fWalk: TXlsxWalk;
    fSheet: TXlsxWalkSheet;
    fBook: TXlsxBook;
    fStore: TXlsxSheet;
    fIndex: integer; // the sheet's in the workbook
    procedure ShowAnother;
    procedure ListCaches(aTo: TList<string>);
    procedure Unlist(aCaches: TList<string>);
    procedure RemoveParts(aCaches: TList<string>);
  public
    constructor Create(aWalk: TXlsxWalk; aSheet: TXlsxWalkSheet);
    function Refusal: string;
    procedure Apply;
  end;

implementation

uses System.Math, System.Generics.Defaults;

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
  Result := TXlsxWalkSheet.Create(aName, aStore);
  fSheets.Add(Result);
end;

constructor TXlsxWalkSheet.Create(const aName: string; aStore: TXlsxSheet);
begin
  inherited Create;
  fName := aName;
  fStore := aStore;
end;

// a part's own relationships part
function RelationshipsOf(const aPart: string): string;
begin
  var slash: integer := aPart.LastIndexOf('/');
  Result := aPart.Substring(0, slash + 1) + '_rels/' + aPart.Substring(slash + 1) + '.rels';
end;

constructor TSheetRemoval.Create(aWalk: TXlsxWalk; aSheet: TXlsxWalkSheet);
begin
  inherited Create;
  fWalk := aWalk;
  fSheet := aSheet;
  fBook := aWalk.fBook;
  fStore := aSheet.fStore;
  fIndex := fBook.SheetIndex(aSheet.fName);
end;

function TSheetRemoval.Refusal: string;
begin
  for var relationship: TRelationshipOoxml in fBook.Package.Relationships(fStore.Part) do
    if relationship.&Type.EndsWith(cSlicer) or relationship.&Type.EndsWith(cTimeline) then
      Exit('slicers or timelines, which Calcite does not remove yet');
  Result := '';
end;

// the active sheet deleted: another one active and selected, the views' tabs after it one less
procedure TSheetRemoval.ShowAnother;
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
procedure TSheetRemoval.ListCaches(aTo: TList<string>);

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
procedure TSheetRemoval.Unlist(aCaches: TList<string>);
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
procedure TSheetRemoval.RemoveParts(aCaches: TList<string>);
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

procedure TSheetRemoval.Apply;
begin
  ShowAnother;
  for var at: TGridCell in fStore.RowList(False).Cells(TArea.Make(1, 1, TUtility.cMaxRow, TUtility.cMaxColumn)) do
    if (at.Cell.T = stctS) and at.Cell.Present[@at.Cell.V] then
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
