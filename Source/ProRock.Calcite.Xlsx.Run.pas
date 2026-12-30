unit ProRock.Calcite.Xlsx.Run;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.Generics.Collections, ProRock.Calcite.Utility, ProRock.Calcite.Shift, ProRock.Calcite.Formulas,
  ProRock.Calcite.Shift.Places, ProRock.Calcite.Types, ProRock.Calcite.Xlsx, ProRock.Calcite.Xlsx.Sheet, ProRock.Calcite.Xlsx.Shift.Places,
  ProRock.Calcite.Xlsx.Objects;

type
  // one change of a workbook's worksheets (in order): what may refuse it, then what it writes, both in their orders
  TXlsxRun = class
  private
    fBook: TXlsxBook;
    fSheets: TObjectList<TXlsxNamedSheet>;
    fUnknownExtensions: TUnknownExtensions;
    fNotes: TIssues;
    fSheet: TXlsxNamedSheet; // the one whose rows or columns move, or which is deleted
    fPlaces: TPlacesRun; // the features of the registry's kinds, the names; one change's
    // the formulas alone of aSheet's features of the kind
    procedure AddFormulas(aKind: TXlsxPlacesClass; aSheet: TXlsxNamedSheet);
    // the workbook's own; TRAP: after every sheet's, a part a faulty file names as a chart too is read as the sheet it is
    procedure AddBooks(aSheetGone: boolean = False);
    procedure AddNames(aSheetGone: boolean = False);
    // before anything is listed: an insert may take the end of a waiting formula's range to the sheet's last line, or off the sheet
    procedure ReadPushed(const aChange: TSheetChange);
    procedure Close;
    procedure Apply;
    // lists them, before anything is asked; the change as it will be made (a table keeps a row)
    function Start(const aChange: TSheetChange; const aInput: TTableInput): TSheetChange;
    // the same for the sheet or its tables gone or renamed: the formulas alone
    procedure StartUnmoved(const aMap: TFormulaMap);
    function Shift(const aChange: TSheetChange; const aInput: TTableInput): string;
    function SheetGone(const aMap: TFormulaMap): string;
    // the sheet's extensions the run does not know (by index) kept or dropped, Notes telling which
    procedure SettleExtensions(const aUnknown: TArray<integer>);
    // a run's end: every sheet but aGone finds its things anew, the workbook is told
    procedure Changed(aGone: TXlsxNamedSheet = nil);
    procedure ForgetFound(aGone: TXlsxNamedSheet = nil);
    // of the features of aKind on aSheet: the topmost area over aArea, Top 0: none
    function Topmost(aSheet: TXlsxNamedSheet; aKind: TXlsxPlacesClass; const aArea: TArea): TArea;
  public
    constructor Create(aBook: TXlsxBook);
    destructor Destroy; override;
    // the next worksheet: its name and its storage (borrowed)
    function Add(const aName: string; aStore: TXlsxSheet): TXlsxNamedSheet;
    property Book: TXlsxBook read fBook;
    property Sheets: TObjectList<TXlsxNamedSheet> read fSheets;
    // what the run does with an extension it does not know on the sheet it changes
    property UnknownExtensions: TUnknownExtensions read fUnknownExtensions write fUnknownExtensions;
    // what the run did that its caller warns of (an extension kept or dropped, a formula in a part that did not read), once it applied
    property Notes: TIssues read fNotes;
    // rows or columns of aSheet inserted or deleted: why when refused, nothing changed then
    function Run(aSheet: TXlsxNamedSheet; const aChange: TSheetChange): string; overload;
    // the same, aInput for the table that aChange joins
    function Run(aSheet: TXlsxNamedSheet; const aChange: TSheetChange; const aInput: TTableInput): string; overload;
    // the first thing in aArea that goes with its cells in aAct, as 'a note (B2)'; '' when nothing does
    function Standing(aSheet: TXlsxNamedSheet; const aArea: TArea; aAct: TCellsAct): string;
    // aSheet deleted; aSheets: the worksheets' names in order, its own among them. Why when refused, nothing changed then
    function DeleteSheet(aSheet: TXlsxNamedSheet; const aSheets: TArray<string>): string;
    // tables of aSheet deleted, nothing moved: a formula naming them gets #REF!; why when refused
    function DropTables(aSheet: TXlsxNamedSheet; const aTables: TArray<string>): string;
    // what names the table aCells tells its cells; the table is the caller's. Why when refused
    function TableToCells(aSheet: TXlsxNamedSheet; aCells: TTableCells): string;
    // the table aTable of aSheet, or its column aColumn, is aNow in all that names it; its part is the caller's. Why when refused
    function RenameTable(aSheet: TXlsxNamedSheet; const aTable, aColumn, aNow: string): string;
    // aSheet is aNow in the workbook's list and all that names it, aName: its worksheet's own name. Why when refused
    function RenameSheet(aSheet: TXlsxNamedSheet; var aName: string; const aNow: string): string;
  end;

implementation

uses System.SysUtils, System.StrUtils, System.Math, System.Generics.Defaults, ProRock.Xmlite, ProRock.Office.Ooxml,
  ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Calcite.Xlsx.Rows;

type
  // a sheet deleted: the sheet itself, its entry, its parts and those only they lead to
  TSheetRemoval = class
  private
    fRun: TXlsxRun;
    fSheet: TXlsxNamedSheet;
    fBook: TXlsxBook;
    fStore: TXlsxSheet;
    fIndex: integer; // the sheet's in the workbook
    fStrings: integer; // its cells' shared strings
    procedure ShowAnother;
    procedure ListCaches(aTo: TList<string>);
    procedure Unlist(aCaches: TList<string>);
    procedure RemoveParts(aCaches: TList<string>);
  public
    constructor Create(aRun: TXlsxRun; aSheet: TXlsxNamedSheet);
    function Refusal: string;
    // before anything is written: it reads every row, the user's OnIssue may raise
    procedure CountStrings;
    procedure Apply;
  end;

  // an extension's URI as the run knows it: Why - refused, '' - it names no cells
  TKnownExtension = record
    Uri, Why: string;
  end;

const
  cExtensions: array[0 .. 5] of TKnownExtension = (
    (Uri: '{78C0D931-6437-407d-A8EE-F0AAD7539E65}'; Why: 'Excel 2010''s conditional formats (data bars, icon sets)'),
    (Uri: '{CCE6A557-97BC-4b89-ADB6-D9C93CAAB3DF}'; Why: 'Excel 2010''s data validation (lists from other sheets)'),
    (Uri: '{05C60535-1F16-4fd2-B633-F4F36F0B64E0}'; Why: 'sparklines'),
    (Uri: '{A8765BA9-456A-4dab-B4F3-ACF838C121DE}'; Why: ''), // slicers
    (Uri: '{3A4CF648-6AED-40f4-86FF-DC5316D8AED3}'; Why: ''), // tables' slicers
    (Uri: '{7E03D99C-DC04-49d9-9315-930204A7B6E9}'; Why: '')); // timelines

constructor TXlsxRun.Create(aBook: TXlsxBook);
begin
  inherited Create;
  fBook := aBook;
  fSheets := TObjectList<TXlsxNamedSheet>.Create;
end;

destructor TXlsxRun.Destroy;
begin
  fSheets.Free;
  inherited;
end;

function TXlsxRun.Add(const aName: string; aStore: TXlsxSheet): TXlsxNamedSheet;
begin
  Result := TXlsxNamedSheet.Create(aName, aStore);
  fSheets.Add(Result);
end;

// a part's own relationships part
function RelationshipsOf(const aPart: string): string;
begin
  var slash: integer := aPart.LastIndexOf('/');
  Result := aPart.Substring(0, slash + 1) + '_rels/' + aPart.Substring(slash + 1) + '.rels';
end;

constructor TSheetRemoval.Create(aRun: TXlsxRun; aSheet: TXlsxNamedSheet);
begin
  inherited Create;
  fRun := aRun;
  fSheet := aSheet;
  fBook := aRun.Book;
  fStore := aSheet.Store;
  fIndex := fBook.SheetIndex(aSheet.Name);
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
    for var sheet: TXlsxNamedSheet in fRun.Sheets do
      if (sheet <> fSheet) and (fBook.SheetIndex(sheet.Name) = active) then
        sheet.Store.SetTabSelected(True);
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
    for var sheet: TXlsxNamedSheet in fRun.Sheets do
      if sheet <> fSheet then
        Add(sheet.Store, used);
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

procedure TSheetRemoval.CountStrings;
begin
  fStrings := 0;
  for var at: TGridCell in fStore.RowList(False).Cells(TArea.Make(1, 1, TUtility.cMaxRow, TUtility.cMaxColumn)) do
    if (at.Cell.T = stctS) and at.Cell.Present[@at.Cell.V] then
      Inc(fStrings);
end;

procedure TSheetRemoval.Apply;
begin
  ShowAnother;
  fBook.SharedStringReleased(fStrings);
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

procedure TXlsxRun.AddFormulas(aKind: TXlsxPlacesClass; aSheet: TXlsxNamedSheet);
begin
  if TXlsxKinds.OnSheet(aSheet.Store, aKind) then // what holds formulas has its element on the sheet
    for var places: TXlsxPlaces in aKind.All(fBook, aSheet) do
      fPlaces.AddFormulas(places, aSheet.Name);
end;

procedure TXlsxRun.AddBooks(aSheetGone: boolean);
begin
  for var kind: TXlsxPlacesClass in TXlsxKinds.Places do
    if kind.Reach = TFormulaReach.frBook then
    begin
      var places: TXlsxPlaces := kind.Create(fBook, fSheet);
      places.SheetGone := aSheetGone;
      fPlaces.AddFormulas(places, '');
    end;
end;

procedure TXlsxRun.AddNames(aSheetGone: boolean);
begin
  var names: TXlsxPlaces := TXlsxKinds.Names.Create(fBook, fSheet);
  names.SheetGone := aSheetGone;
  fPlaces.AddNames(names);
end;

procedure TXlsxRun.ReadPushed(const aChange: TSheetChange);
begin
  if not aChange.Inserted or (aChange.Count = 0) then
    Exit;
  var axis: TBandMap := fSheet.Store.Lines.Columns;
  if aChange.ByRows then
    axis := fSheet.Store.Lines.Rows;
  for var sheet: TXlsxNamedSheet in fSheets do
  begin
    var rows: TXlsxRows := sheet.Store.RowList(False);
    var last: integer := rows.LastNamed(aChange.ByRows);
    // up to the next line: a table's new rows may have made the range longer
    if (last > 0) and (axis.Follows(last + 1) - 1 + aChange.Count >= aChange.Limit) then
      sheet.Store.ReadFormulas;
  end;
end;

procedure TXlsxRun.Apply;
begin
  fPlaces.Apply;
  for var note: string in fPlaces.Notes do
    fNotes.Add(TIssueSeverity.isWarning, 'FormulaKept', '', note);
end;

procedure TXlsxRun.Close;
begin
  FreeAndNil(fPlaces);
  fBook.Formulas.Close;
end;

function TXlsxRun.Start(const aChange: TSheetChange; const aInput: TTableInput): TSheetChange;
begin
  ReadPushed(aChange);
  fPlaces := TPlacesRun.Create(aChange, fSheet.Name);
  for var kind: TXlsxPlacesClass in TXlsxKinds.Places do
  begin
    if (kind.Reach in [TFormulaReach.frNone, TFormulaReach.frSheets]) and TXlsxKinds.Has(fBook, fSheet.Store, kind) then
      for var places: TXlsxPlaces in kind.All(fBook, fSheet) do
      begin
        if (places.Table.Table <> nil) and (aChange.PartOf(places.Table.Area) <> TTablePart.tpNone) then
          places.TakeInput(aInput);
        fPlaces.Add(places);
      end;
    if (aChange.Count <> 0) and (kind.Reach in [TFormulaReach.frSheets, TFormulaReach.frOthers]) then
      for var sheet: TXlsxNamedSheet in Sheets do
        if sheet <> fSheet then
          AddFormulas(kind, sheet);
  end;
  if aChange.Count <> 0 then // no line moves: no formula changes
    AddBooks;
  AddNames;
  Result := fPlaces.Start;
end;

// tables gone, renamed or cells now: of what lists its formulas on every sheet; charts and extensions: a sheet alone
procedure TXlsxRun.StartUnmoved(const aMap: TFormulaMap);
begin
  var ofSheet: boolean := aMap.SheetGone or (aMap.SheetNames <> nil);
  fPlaces := TPlacesRun.CreateUnmoved(aMap);
  for var kind: TXlsxPlacesClass in TXlsxKinds.Places do
    if (kind.Reach = TFormulaReach.frSheets) or (kind.Reach = TFormulaReach.frOthers) and ofSheet then
      for var sheet: TXlsxNamedSheet in Sheets do
        if (sheet <> fSheet) or not aMap.SheetGone then
          AddFormulas(kind, sheet);
  if ofSheet then
    AddBooks(aMap.SheetGone);
  AddNames(aMap.SheetGone);
  if (aMap.Names <> nil) or (aMap.Cells <> nil) or (aMap.SheetNames <> nil) then
    fPlaces.AddFormulas(TXlsxKinds.PivotSources.Create(fBook, fSheet), '');
  fPlaces.Start;
end;

// why one of the sheet's extensions naming cells refuses; aUnknown: those the run does not know, by index
function ExtensionsRefusal(aExtensions: TExtensionCTList; out aUnknown: TArray<integer>): string;
begin
  Result := '';
  aUnknown := nil;
  for var index: integer := 0 to aExtensions.Count - 1 do
  begin
    var known: integer := High(cExtensions);
    while (known >= 0) and not SameText(cExtensions[known].Uri, aExtensions[index].Uri) do
      Dec(known);
    if known < 0 then
      aUnknown := aUnknown + [index]
    else if cExtensions[known].Why <> '' then
      Exit(cExtensions[known].Why + cNotYet);
  end;
end;

// what the run refuses the changed sheet for (TXlsxKinds.Elements, cExtensions)
function ElementsRefusal(aStore: TXlsxSheet; out aUnknown: TArray<integer>): string;
begin
  Result := '';
  aUnknown := nil;
  var sheet: TWorksheetE := aStore.Objects(False);
  for var known: TKnownKind in TXlsxKinds.Elements do
    if (known.Why <> '') and sheet.IsPresent(known.Name) then
      Exit(known.Why + cNotYet);
  if sheet.IsPresent('ExtLst') then
    Result := ExtensionsRefusal(sheet.ExtLst.Ext, aUnknown);
end;

procedure TXlsxRun.SettleExtensions(const aUnknown: TArray<integer>);
begin
  if aUnknown = nil then
    Exit;
  var drop: boolean := UnknownExtensions = TUnknownExtensions.ueDrop;
  var objects: TWorksheetE := fSheet.Store.Objects(drop);
  var extensions: TExtensionCTList := objects.ExtLst.Ext;
  var told: TArray<string> := nil; // in the sheet's order
  for var i := High(aUnknown) downto 0 do
    if drop then
    begin
      told := [Format('an extension Calcite does not know (%s) dropped', [extensions[aUnknown[i]].Uri])] + told;
      extensions.Delete(aUnknown[i]);
    end
    else
      told := [Format('an extension Calcite does not know (%s) kept as it was: its references may not have moved',
        [extensions[aUnknown[i]].Uri])] + told;
  for var note: string in told do
    fNotes.Add(TIssueSeverity.isWarning, 'Extension', '', note);
  if extensions.Count = 0 then
    objects.Clear('ExtLst');
end;

// the parts the workbook reaches, by their relationships' types (TXlsxKinds.Parts): why an unknown or refused one refuses the run
function PartsRefusal(aBook: TXlsxBook): string;
begin
  Result := '';
  var package: TPackageOoxml := aBook.Package;
  var kinds: TArray<TKnownKind> := TXlsxKinds.Parts;
  var parts: TList<string> := TList<string>.Create;
  var seen: TDictionary<string, boolean> := TDictionary<string, boolean>.Create;
  try
    parts.Add(aBook.WorkbookPart);
    seen.Add(aBook.WorkbookPart, True);
    var next: integer := 0;
    while next < parts.Count do
    begin
      for var relationship: TRelationshipOoxml in package.Relationships(parts[next]) do
      begin
        var name: string := relationship.&Type.Substring(relationship.&Type.LastIndexOf('/') + 1);
        var known: integer := High(kinds);
        while (known >= 0) and (kinds[known].Name <> name) do
          Dec(known);
        if known < 0 then
          Exit(Format('a part of a kind Calcite does not know (%s)', [relationship.&Type]) + cNotYet);
        if kinds[known].Why <> '' then
          Exit(kinds[known].Why + cNotYet);
        if (relationship.Part <> '') and not seen.ContainsKey(relationship.Part) then
        begin
          seen.Add(relationship.Part, True);
          parts.Add(relationship.Part);
        end;
      end;
      Inc(next);
    end;
  finally
    seen.Free;
    parts.Free;
  end;
end;

function TXlsxRun.Run(aSheet: TXlsxNamedSheet; const aChange: TSheetChange): string;
begin
  Result := Run(aSheet, aChange, Default(TTableInput));
end;

function TXlsxRun.Run(aSheet: TXlsxNamedSheet; const aChange: TSheetChange; const aInput: TTableInput): string;
begin
  fSheet := aSheet;
  try
    Result := Shift(aChange, aInput);
  finally
    Close;
  end;
end;

function TXlsxRun.Topmost(aSheet: TXlsxNamedSheet; aKind: TXlsxPlacesClass; const aArea: TArea): TArea;
begin
  Result := Default(TArea);
  var features: TObjectList<TXlsxPlaces> := TObjectList<TXlsxPlaces>.Create;
  try
    features.AddRange(aKind.All(fBook, aSheet));
    for var places: TXlsxPlaces in features do
      if places is aKind then // TRAP: not a table's sort, a file's may be longer than its table
        places.Look(aArea, Result);
  finally
    features.Free;
  end;
end;

function TXlsxRun.Standing(aSheet: TXlsxNamedSheet; const aArea: TArea; aAct: TCellsAct): string;
begin
  var store: TXlsxSheet := aSheet.Store;
  if aAct = TCellsAct.caMove then // the cells themselves
  begin
    var row, column: integer;
    if store.FirstValue(aArea, row, column) <> nil then
      Exit(Format('a cell (%s)', [TUtility.CellName(row, column)]));
    for var kind: TAreaKind in [akArray, akSpill, akDataTable] do
      for var area: TArea in store.AreasOver(kind, aArea) do
        Exit(Format('%s (%s)', [IfThen(kind = akDataTable, 'a data table', 'an array formula'), area.CellsAddress]));
  end;
  Result := '';
  for var thing: TKnownThing in TXlsxKinds.Things do
    if (Result = '') and (aAct in thing.Acts) and TXlsxKinds.Has(fBook, store, thing.Places) then
    begin
      var found: TArea := Topmost(aSheet, thing.Places, aArea);
      if found.Top > 0 then
        Result := Format('%s (%s)', [thing.Name, found.CellsAddress]);
    end;
end;

function TableNames(aStore: TXlsxSheet): TArray<string>;
begin
  Result := nil;
  for var item: TXlsxTable in aStore.Tables do
    if item.Table <> nil then
      Result := Result + [item.Name];
end;

function TXlsxRun.DeleteSheet(aSheet: TXlsxNamedSheet; const aSheets: TArray<string>): string;
begin
  fSheet := aSheet;
  try
    Result := SheetGone(TFormulaMap.SheetDeleted(aSheet.Name, aSheets, TableNames(aSheet.Store)));
  finally
    Close;
  end;
end;

function TXlsxRun.DropTables(aSheet: TXlsxNamedSheet; const aTables: TArray<string>): string;
begin
  fSheet := aSheet;
  try
    StartUnmoved(TFormulaMap.TablesDeleted(aSheet.Name, aTables));
    Result := fPlaces.Refusal;
    if Result <> '' then
      Exit;
    Apply;
    Changed;
  finally
    Close;
  end;
end;

// no value changes: nothing is calculated anew
function TXlsxRun.TableToCells(aSheet: TXlsxNamedSheet; aCells: TTableCells): string;
begin
  fSheet := aSheet;
  try
    StartUnmoved(TFormulaMap.TableToCells(aCells));
    Result := fPlaces.Refusal;
    if Result <> '' then
      Exit;
    Apply;
    ForgetFound;
    fBook.FormulaChanged;
  finally
    Close;
  end;
end;

// no value and no formula's cell changes: nothing is calculated anew, the calculation chain stays
function TXlsxRun.RenameTable(aSheet: TXlsxNamedSheet; const aTable, aColumn, aNow: string): string;
begin
  fSheet := aSheet;
  var names: TRenames := TRenames.Create;
  try
    names.Rename(aTable, aColumn, aNow);
    StartUnmoved(TFormulaMap.TablesRenamed(aSheet.Name, names));
    Result := fPlaces.Refusal;
    if Result <> '' then
      Exit;
    fBook.Formulas.TableRenamed(aTable, aColumn, aNow); // before Apply, as lines move: a row read from here on has the new name
    Apply;
    ForgetFound;
  finally
    Close;
    names.Free;
  end;
end;

function TXlsxRun.RenameSheet(aSheet: TXlsxNamedSheet; var aName: string; const aNow: string): string;
begin
  fSheet := aSheet;
  var names: TRenames := TRenames.Create;
  try
    names.Rename(aSheet.Name, '', aNow);
    StartUnmoved(TFormulaMap.SheetRenamed(aSheet.Name, names));
    Result := fPlaces.Refusal;
    if Result <> '' then
      Exit;
    // TRAP: all three at once, before Apply: a waiting row read from here on finds its sheets' lines by the names now
    fBook.RenameSheet(aSheet.Name, aNow);
    fBook.Formulas.SheetRenamed(aSheet.Name, aNow);
    aName := aNow;
    Apply;
    ForgetFound;
  finally
    Close;
    names.Free;
  end;
end;

// edited as objects; other sheets' shared formulas may be plain now
procedure TXlsxRun.ForgetFound(aGone: TXlsxNamedSheet);
begin
  for var sheet: TXlsxNamedSheet in fSheets do
    if sheet <> aGone then
      sheet.Store.Forget;
end;

procedure TXlsxRun.Changed(aGone: TXlsxNamedSheet);
begin
  ForgetFound(aGone);
  fBook.ValueChanged;
  fBook.FormulaChanged;
end;

// the refusals in the order of Excel's, the first is told; then the cells, for all after them read the rows and columns as they are now
function TXlsxRun.Shift(const aChange: TSheetChange; const aInput: TTableInput): string;
begin
  Result := '';
  var change: TSheetChange := Start(aChange, aInput);
  if change.Count <> 0 then
  begin
    var unknown: TArray<integer>;
    Result := fSheet.Store.MoveRefusal(fPlaces.Lines);
    if Result = '' then
      Result := fPlaces.Refusal;
    if Result = '' then
      Result := ElementsRefusal(fSheet.Store, unknown);
    if Result = '' then
      Result := PartsRefusal(fBook);
    if Result <> '' then
      Exit;
    fSheet.Store.MoveLines(fPlaces.Lines);
    SettleExtensions(unknown);
  end;
  Apply; // when nothing moves too: a table's kept row, its totals row in place
  Changed;
end;

// the same for a sheet deleted; its parts go last, what the places write is still reached through them
function TXlsxRun.SheetGone(const aMap: TFormulaMap): string;
begin
  StartUnmoved(aMap);
  var removal: TSheetRemoval := TSheetRemoval.Create(Self, fSheet);
  try
    Result := removal.Refusal;
    if Result = '' then
      Result := PartsRefusal(fBook);
    if Result = '' then
      Result := fPlaces.Refusal;
    if Result <> '' then
      Exit;
    removal.CountStrings;
    Apply;
    removal.Apply;
  finally
    removal.Free;
  end;
  Changed(fSheet);
end;

end.
