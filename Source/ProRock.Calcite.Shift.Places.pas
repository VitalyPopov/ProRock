unit ProRock.Calcite.Shift.Places;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.Generics.Collections, ProRock.Calcite.Utility, ProRock.Calcite.Shift, ProRock.Calcite.Formulas;

type
  // one address of a feature through one change: where it stood, where it stands
  TPlace = class
  private
    fItem: integer;
    fRule: TAreaRule;
    fWas, fNow: TArea;
    fGone: boolean;
    // told of its lines too, though its address stays
    fByLines: boolean;
    fRowsCut, fColumnsCut: boolean;
    fMap: TSheetMap;
    // the change deletes all of it, but its first row stays
    function KeepsFirst(const aChange: TSheetChange): boolean; virtual;
    // the change leaves a header with no row under it
    function LeftBare(const aChange: TSheetChange): boolean; virtual;
    procedure Move(aMap: TSheetMap); virtual;
    function Changed: boolean; virtual;
    function GetAddress: string; virtual;
    function GetByRows: boolean;
    function GetPushedOff: boolean;
    function GetStays: boolean;
    // the line of the change's axis is deleted: aRow, or aColumn
    function Deleted(aRow, aColumn: integer): boolean;
    function GetStartGone: boolean;
    function GetEndGone: boolean;
    // aFound: the topmost area over aArea so far (Top 0: none), this one's when it is
    procedure Look(const aArea: TArea; var aFound: TArea); virtual;
  public
    // the feature's own number for it
    property Item: integer read fItem;
    // TRAP: empty for an address of several areas, which has Address alone
    property Was: TArea read fWas;
    property Now: TArea read fNow;
    // as the file writes it
    property Address: string read GetAddress;
    // rows (columns) of it deleted, or new ones between them
    property RowsCut: boolean read fRowsCut;
    property ColumnsCut: boolean read fColumnsCut;
    // rows change, not columns
    property ByRows: boolean read GetByRows;
    // its last row and column stand where they did: the change is wholly after it
    property Stays: boolean read GetStays;
    // gone, and nothing was deleted: an insert pushes it off the sheet
    property PushedOff: boolean read GetPushedOff;
    // nothing of it is left
    property IsGone: boolean read fGone;
    // its first (last) row or column was deleted
    property StartGone: boolean read GetStartGone;
    property EndGone: boolean read GetEndGone;
    // where its row (column) aIndex stands in it now, both from 0; -1: gone
    function RowNow(aIndex: integer): integer;
    function ColumnNow(aIndex: integer): integer;
    // the change is a table's own, and what covers aArea is not wholly in its columns (rows, when columns change)
    function Aside(const aArea: TArea): boolean;
  end;

  // one of an address's areas as it is written; Place nil: it does not read and stays so
  TAddressPiece = record
    Text: string;
    Place: TPlace;
  end;

  // an address of several areas (A1:B5 D7): gone with the last of them, the others stay as they are written
  TAreasPlace = class(TPlace)
  private
    fPieces: TArray<TAddressPiece>;
    procedure Move(aMap: TSheetMap); override;
    function Changed: boolean; override;
    function GetAddress: string; override;
    procedure Look(const aArea: TArea; var aFound: TArea); override;
  public
    destructor Destroy; override;
  end;

  // a table through the change, with its parts: it takes in what joins it, at its edge too
  TTablePlace = class(TPlace)
  private
    fParts: TJoinedPart;
    fJoined: TTablePart;
    // new lines joined right after it, or before its first column
    fAtEdge: boolean;
    fEmptied: boolean;
    // its data rows take in the change's new ones, and with them a formula's range over all of them
    function TakesRows(const aChange: TSheetChange): boolean;
    function KeepsFirst(const aChange: TSheetChange): boolean; override;
    function LeftBare(const aChange: TSheetChange): boolean; override;
    procedure Move(aMap: TSheetMap); override;
    function Changed: boolean; override;
    function GetBody: TArea;
    function GetAdded: TArea;
    function GetGrown: boolean;
    function GetHeaderGone: boolean;
    function GetTotalsGone: boolean;
  public
    // what of it the change is, tpTotals: its totals row is shown or hidden
    property Joined: TTablePart read fJoined;
    // its data rows now
    property Body: TArea read GetBody;
    // new rows or columns stand in it, and which
    property Grown: boolean read GetGrown;
    property Added: TArea read GetAdded;
    // every data row is deleted but the first, whose values go
    property Emptied: boolean read fEmptied;
    property HeaderGone: boolean read GetHeaderGone;
    property TotalsGone: boolean read GetTotalsGone;
  end;

  // a range over a table's data (its sort's): it grows with the table's rows
  TInTablePlace = class(TPlace)
  private
    fTable: TTablePlace;
    // as wide as the table: a column at the table's side is its too
    fWide: boolean;
    procedure Move(aMap: TSheetMap); override;
  public
    destructor Destroy; override;
  end;

  // one formula of a feature through a change: its text before and after
  TFormulaPlace = class
  private
    fOwner: TObject;
    fItem: integer;
    fWas, fNow: string;
    fTextRow: integer;
    fMap: TFormulaMap;
    fNamesCell: boolean;
    fLost: string; // a table's own delete takes it, a reference not the table's
    fBookNames: TArray<string>;
    // its text through aMap; False with aWhy: it does not read and may name the changed sheet or what is renamed
    function Move(const aMap: TFormulaMap; out aWhy: string): boolean; virtual;
  public
    // the feature's own object and number for it
    property Owner: TObject read fOwner;
    property Item: integer read fItem;
    property Was: string read fWas;
    property Now: string read fNow;
    // a reference to single rows or columns of cells: where each of them, from 0, stands in it now (-1: gone), how many are there
    function CellsNow(out aIndexes: TArray<integer>; out aCount: integer): boolean;
    // it names a cell, or does not read, or was not looked at; False: no change of lines that takes no table changes it
    property NamesCell: boolean read fNamesCell;
    // a sheet deleted: the names it went through that sheet for, the workbook's now
    property BookNames: TArray<string> read fBookNames;
  end;

  // a sheet's bare name, no formula: only the sheet's rename changes it
  TSheetNamePlace = class(TFormulaPlace)
  private
    function Move(const aMap: TFormulaMap; out aWhy: string): boolean; override;
  end;

  // a formula in a cell, which goes with it, and the area it fills when it is an array's or a shared one's
  TCellFormulaPlace = class(TFormulaPlace)
  private
    fRow, fColumn, fRowNow, fColumnNow: integer;
    fRef: string;
    fArea, fAreaNow: TArea; // Top 0: none
    function Move(const aMap: TFormulaMap; out aWhy: string): boolean; override;
    function GetIsGone: boolean;
    function GetCell: string;
  public
    // where it stood
    property Cell: string read GetCell;
    // where it stands
    property Row: integer read fRowNow;
    property Column: integer read fColumnNow;
    // its cell is gone: its text is not worked out; TRAP: its Owner is gone too once the cells moved
    property IsGone: boolean read GetIsGone;
    // the area it filled, as given
    property Ref: string read fRef;
    // where that stands; False: there was none, or nothing of it is left
    function AreaNow(out aArea: TArea): boolean;
    // its text, its cell or its area did not stay
    function Changed: boolean;
  end;

  // a feature's addresses on the changed sheet and its formulas on any: it lists them and writes what it is told, it works out none
  TPlaces = class
  private
    fItems: TObjectList<TPlace>;
    fFormulas: TObjectList<TFormulaPlace>;
    fWhy: string;
    fFormulaWhy: string; // why one of its formulas refuses
    fNotes: TArray<string>;
    fTablesStay: boolean;
    fMap: TFormulaMap; // the change as its formulas take it
    // its formulas through aMap
    procedure Shift(const aMap: TFormulaMap);
    // Moved and Gone for what changed, False: nothing did
    function Told: boolean;
  protected
    // one area or several with spaces between; one that does not read as an address is left as it is
    procedure Add(aItem: integer; const aAddress: string; aRule: TAreaRule); overload;
    procedure Add(aItem: integer; const aArea: TArea; aRule: TAreaRule); overload;
    // a filter's, a table's: told also when lines of it move or go and its address stays (one to the sheet's end)
    procedure AddWithLines(aItem: integer; const aArea: TArea; aRule: TAreaRule);
    procedure AddTable(aItem: integer; const aTable: TJoinedPart);
    // a range over aTable's data; aWide: over all its columns
    procedure AddInTable(aItem: integer; const aAddress: string; const aTable: TJoinedPart; aWide: boolean);
    // a formula without its =, as Excel reads it; '' is none; aRow: the row its relative references count from
    procedure AddFormula(aOwner: TObject; aItem: integer; const aText: string; aRow: integer = 1);
    // a sheet's name that stands alone, unquoted, told as a formula: FormulaMoved
    procedure AddSheetName(aOwner: TObject; aItem: integer; const aSheet: string);
    // the same for one that goes with its cell; aRef: the area it fills, '' none
    procedure AddCellFormula(aOwner: TObject; aItem: integer; const aText: string; aRow, aColumn: integer; const aRef: string);
    // the listed ones in their order
    property Formulas: TObjectList<TFormulaPlace> read fFormulas;
    // in ListFormulas: rows or columns alone move, so one that names no cell needs no listing
    property TablesStay: boolean read fTablesStay;
    // in ListFormulas: the change
    property Change: TFormulaMap read fMap;
    // in ListFormulas: what is gone, a sheet or tables, changes a formula of the text, whatever lines move
    function NamesGone(const aText: string): boolean;
    // in TellFormulas: the text of a formula not listed through the change
    function TextNow(const aText: string): string;
    // in List, ListFormulas or AllLooked: the change cannot be made whatever it is (a part that does not read); the first why stays
    procedure Refuse(const aWhy: string);
    // told of the change made: something of the feature's that stayed as it was
    procedure Note(const aText: string);
    // Add for each address of the changed sheet, the items in their order
    procedure List; virtual;
    // AddFormula for each formula, on any sheet; after every feature's List, not asked when nothing moves and nothing is gone
    procedure ListFormulas; virtual;
    // before anything moves, for a place that will change: what Moved needs of the sheet as it was
    procedure Before(aPlace: TPlace); virtual;
    // why the change cannot be made, '' when it can: asked of every place before anything is written
    function Refusal(aPlace: TPlace): string; virtual;
    // what the formulas call what is gone of it (a table, its columns), for a place that changed
    function GoneNames(aPlace: TPlace): TArray<string>; virtual;
    // where the item listed as aItem will stand, nil: not listed, another sheet's
    function PlaceOf(aItem: integer): TPlace;
    // nothing is left of it
    function ItemGone(aItem: integer): boolean;
    // its formulas were looked at, nothing moved yet; the change may still be refused
    procedure Looked; virtual;
    // a sheet deleted alone: every feature's formulas were looked at; the BookNames of all but the defined names' own, each once
    procedure AllLooked(const aBookNames: TArray<string>); virtual;
    // told once, before any address moves: FormulaMoved for each that changed
    procedure TellFormulas; virtual;
    // a formula whose text changed, from the last to the first
    procedure FormulaMoved(aFormula: TFormulaPlace); virtual;
    // the refusal's words: which formula, then aWhat of it ('does not read: ...')
    function Say(aFormula: TFormulaPlace; const aWhat: string): string; virtual;
    // its owner goes with the lines deleted: it loses nothing then
    function Goes(aFormula: TFormulaPlace): boolean; virtual;
    // told from the last item to the first, only of those that changed; TRAP: other features' addresses may still be the old ones
    procedure Moved(aPlace: TPlace); virtual;
    // nothing of it is left
    procedure Gone(aPlace: TPlace); virtual;
    // after them, when there was any, and after every other feature's: what needs the sheet as it is now, cells
    procedure Written; virtual;
  public
    constructor Create;
    destructor Destroy; override;
    // apart from a change: which of its addresses stands over aArea; aFound: the topmost so far (Top 0: none)
    procedure Look(const aArea: TArea; var aFound: TArea);
  end;

  // one change through the features: Add lists one, Start finds where its places will stand, Apply writes
  TPlacesRun = class
  private type
    TFeature = record
      Places: TPlaces;
      Sheet: string;
      Names: boolean; // the texts are defined names'
    end;
  private
    fChange: TSheetChange;
    fMap: TSheetMap;
    fFormulaMap: TFormulaMap;
    fFeatures: TList<TFeature>;
    fGoneNames: TArray<string>;
    // rows or columns move, or something is gone or renamed: the formulas are asked
    function Asks: boolean;
    procedure Enlist(aPlaces: TPlaces; const aSheet: string; aNames: boolean = False);
    // a table loses all its rows: its first stays, the change one row shorter; refused when another table's header stands in that row
    procedure KeepFirst;
    procedure StartPlaces;
    procedure TellBookNames;
  public
    // aSheet: the changed sheet's name, as formulas write it
    constructor Create(const aChange: TSheetChange; const aSheet: string);
    // nothing moves, a sheet or tables are gone or renamed: the formulas alone are told
    constructor CreateUnmoved(const aMap: TFormulaMap);
    destructor Destroy; override;
    // a feature of the changed sheet; aPlaces is the run's from here on
    procedure Add(aPlaces: TPlaces);
    // a feature's formulas alone: another sheet's, or what stands on none (a chart; aSheet '')
    procedure AddFormulas(aPlaces: TPlaces; const aSheet: string);
    // the defined names' texts, on no sheet: a relative reference in one stays, it counts from the cell that uses the name
    procedure AddNames(aPlaces: TPlaces);
    // after the last Add: the change as it will be made, one row shorter when a table keeps its first data row
    function Start: TSheetChange;
    // the first why of the features in their order, the formulas' after every address's; '' when none refuses
    function Refusal: string;
    // after Apply: what stayed as it was
    function Notes: TArray<string>;
    // every feature's formulas, then their addresses, then every feature's Written from the last to the first
    procedure Apply;
    // where the changed sheet's rows and columns stand, borrowed: after Start, for the cells
    property Lines: TSheetMap read fMap;
  end;

implementation

uses System.SysUtils, System.StrUtils, System.Math, System.Generics.Defaults;

{ TPlace }

function TPlace.KeepsFirst(const aChange: TSheetChange): boolean;
begin
  Result := False;
end;

function TPlace.LeftBare(const aChange: TSheetChange): boolean;
begin
  Result := False;
end;

procedure TPlace.Move(aMap: TSheetMap);
begin
  fMap := aMap;
  fGone := not aMap.Moved(fNow, fRule);
  fRowsCut := ByRows and aMap.Change.Cuts(fWas.Top, fWas.Bottom);
  fColumnsCut := not ByRows and aMap.Change.Cuts(fWas.Left, fWas.Right);
end;

function TPlace.Changed: boolean;
begin
  Result := fGone or (fNow.Top <> fWas.Top) or (fNow.Left <> fWas.Left) or (fNow.Bottom <> fWas.Bottom) or
    (fNow.Right <> fWas.Right) or fByLines and (fRowsCut or fColumnsCut or (RowNow(0) <> 0) or (ColumnNow(0) <> 0)) or
    (fRule = TAreaRule.arAnchor) and (StartGone or EndGone);
end;

function TPlace.GetByRows: boolean;
begin
  Result := fMap.Change.ByRows;
end;

function TPlace.GetPushedOff: boolean;
begin
  Result := fGone and fMap.Change.Inserted;
end;

function TPlace.GetStays: boolean;
begin
  Result := (fMap.Rows.Now(fWas.Bottom) = fWas.Bottom) and (fMap.Columns.Now(fWas.Right) = fWas.Right);
end;

function TPlace.Deleted(aRow, aColumn: integer): boolean;
begin
  if fMap.Change.Inserted then
    Result := False
  else if ByRows then
    Result := fMap.Rows.Now(aRow) = 0
  else
    Result := fMap.Columns.Now(aColumn) = 0;
end;

function TPlace.GetStartGone: boolean;
begin
  Result := Deleted(fWas.Top, fWas.Left);
end;

function TPlace.GetEndGone: boolean;
begin
  Result := Deleted(fWas.Bottom, fWas.Right);
end;

function TPlace.GetAddress: string;
begin
  Result := fNow.CellsAddress;
end;

// an object lies over the cells: it stands in an area when one row of it holds the whole object, as Excel's sort takes it
procedure TPlace.Look(const aArea: TArea; var aFound: TArea);
begin
  if (fRule = TAreaRule.arAnchor) and ((fWas.Top <> fWas.Bottom) or (fWas.Left < aArea.Left) or (fWas.Right > aArea.Right)) then
    Exit;
  if fWas.Overlaps(aArea) and ((aFound.Top = 0) or (fWas.Top < aFound.Top) or
    (fWas.Top = aFound.Top) and (fWas.Left < aFound.Left)) then
    aFound := fWas;
end;

function TPlace.Aside(const aArea: TArea): boolean;
begin
  Result := fMap.Change.Aside(aArea);
end;

function TPlace.RowNow(aIndex: integer): integer;
begin
  Result := fMap.Rows.Now(fWas.Top + aIndex);
  if Result = 0 then
    Exit(-1);
  Dec(Result, fNow.Top);
end;

function TPlace.ColumnNow(aIndex: integer): integer;
begin
  Result := fMap.Columns.Now(fWas.Left + aIndex);
  if Result = 0 then
    Exit(-1);
  Dec(Result, fNow.Left);
end;

{ TAreasPlace }

destructor TAreasPlace.Destroy;
begin
  for var piece: TAddressPiece in fPieces do
    piece.Place.Free;
  inherited;
end;

procedure TAreasPlace.Move(aMap: TSheetMap);
begin
  fMap := aMap;
  fGone := True;
  for var piece: TAddressPiece in fPieces do
  begin
    if piece.Place <> nil then
      piece.Place.Move(aMap);
    fGone := fGone and (piece.Place <> nil) and piece.Place.fGone;
  end;
end;

function TAreasPlace.Changed: boolean;
begin
  Result := False;
  for var piece: TAddressPiece in fPieces do
    Result := Result or (piece.Place <> nil) and piece.Place.Changed;
end;

function TAreasPlace.GetAddress: string;
begin
  Result := '';
  for var piece: TAddressPiece in fPieces do
  begin
    var text: string := piece.Text;
    if (piece.Place <> nil) and piece.Place.fGone then
      Continue;
    if (piece.Place <> nil) and piece.Place.Changed then
      text := piece.Place.Address;
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + text;
  end;
end;

procedure TAreasPlace.Look(const aArea: TArea; var aFound: TArea);
begin
  for var piece: TAddressPiece in fPieces do
    if piece.Place <> nil then
      piece.Place.Look(aArea, aFound);
end;

{ TTablePlace }

function TTablePlace.LeftBare(const aChange: TSheetChange): boolean;
begin
  Result := aChange.ByRows and not aChange.Inserted and (fParts.DataTop > fParts.Top) and (fParts.DataTop <= fParts.DataBottom) and
    (aChange.First = fParts.DataTop) and (aChange.Last >= fParts.DataBottom);
end;

// under a shown header alone: Excel keeps a row there, deletes a table without one
function TTablePlace.KeepsFirst(const aChange: TSheetChange): boolean;
begin
  Result := LeftBare(aChange);
  fEmptied := Result;
end;

function TTablePlace.TakesRows(const aChange: TSheetChange): boolean;
begin
  Result := aChange.ByRows and aChange.Inserted and (aChange.Count > 0) and ((aChange.First = fParts.DataTop) or
    (aChange.First = fParts.DataBottom + 1) and ((aChange.First <= fParts.Bottom) or (aChange.PartOf(fWas) = TTablePart.tpBody)));
end;

procedure TTablePlace.Move(aMap: TSheetMap);
begin
  inherited;
  var change: TSheetChange := aMap.Change;
  fJoined := change.PartOf(fWas);
  if (fJoined = TTablePart.tpTotals) and (change.Count = 0) then // the row is shown or hidden where it stands
    Inc(fNow.Bottom, IfThen(change.Inserted, 1, -1));
  if fGone or not change.Inserted or (fJoined = TTablePart.tpNone) or (change.Count = 0) then
    Exit;
  if change.ByRows then
    fAtEdge := change.First = fWas.Bottom + 1
  else
    fAtEdge := (change.First = fWas.Left) or (change.First = fWas.Right + 1);
  if not fAtEdge then
    Exit;
  if change.ByRows then
    Inc(fNow.Bottom, change.Count)
  else if change.First = fWas.Left then
    fNow.Left := fWas.Left
  else
    Inc(fNow.Right, change.Count);
end;

function TTablePlace.Changed: boolean;
begin
  Result := inherited or fEmptied or (fJoined <> TTablePart.tpNone);
end;

function TTablePlace.GetBody: TArea;
begin
  Result := fNow;
  Inc(Result.Top, fParts.DataTop - fParts.Top);
  if TotalsGone then
    Exit;
  Dec(Result.Bottom, fParts.Bottom - fParts.DataBottom);
  if (fJoined = TTablePart.tpTotals) and fMap.Change.Inserted then
    Dec(Result.Bottom);
end;

function TTablePlace.GetAdded: TArea;
begin
  Result := fNow;
  var change: TSheetChange := fMap.Change;
  if change.ByRows then
  begin
    Result.Top := change.First;
    Result.Bottom := Min(change.Last, fNow.Bottom);
  end
  else
  begin
    Result.Left := change.First;
    Result.Right := Min(change.Last, fNow.Right);
  end;
end;

function TTablePlace.GetGrown: boolean;
begin
  var change: TSheetChange := fMap.Change;
  if fGone or not change.Inserted or (change.Count = 0) then
    Result := False
  else if change.ByRows then
    Result := (change.First >= fNow.Top) and (change.First <= fNow.Bottom)
  else
    Result := (change.First >= fNow.Left) and (change.First <= fNow.Right);
end;

function TTablePlace.GetHeaderGone: boolean;
begin
  Result := not fGone and ByRows and (fParts.DataTop > fParts.Top) and StartGone;
end;

function TTablePlace.GetTotalsGone: boolean;
begin
  Result := not fGone and ByRows and (fParts.Bottom > fParts.DataBottom) and
    (EndGone or (fJoined = TTablePart.tpTotals));
end;

{ TInTablePlace }

destructor TInTablePlace.Destroy;
begin
  fTable.Free;
  inherited;
end;

procedure TInTablePlace.Move(aMap: TSheetMap);
begin
  fTable.Move(aMap);
  if fTable.Grown and aMap.Change.ByRows then // a totals row is as no line: no range takes it in
    fRule := TAreaRule.arFormat;
  inherited;
  if not fWide or fGone or aMap.Change.ByRows or not fTable.fAtEdge then
    Exit;
  fNow.Left := fTable.fNow.Left;
  fNow.Right := fTable.fNow.Right;
end;

{ TPlaces }

constructor TPlaces.Create;
begin
  inherited Create;
  fItems := TObjectList<TPlace>.Create;
  fFormulas := TObjectList<TFormulaPlace>.Create;
end;

destructor TPlaces.Destroy;
begin
  fFormulas.Free;
  fItems.Free;
  inherited;
end;

procedure Put(aPlace: TPlace; const aArea: TArea; aRule: TAreaRule);
begin
  aPlace.fRule := aRule;
  aPlace.fWas := aArea;
  aPlace.fNow := aArea;
end;

function PlaceAt(const aArea: TArea; aRule: TAreaRule): TPlace;
begin
  Result := TPlace.Create;
  Put(Result, aArea, aRule);
end;

function TableAt(const aTable: TJoinedPart): TTablePlace;
begin
  Result := TTablePlace.Create;
  Result.fParts := aTable;
  Result.fByLines := True;
  Put(Result, TArea.Make(aTable.Top, aTable.Left, aTable.Bottom, aTable.Right), TAreaRule.arTable);
end;

// nil: aAddress does not read
function Placed(const aAddress: string; aRule: TAreaRule): TPlace;
begin
  Result := nil;
  var area: TArea;
  if TArea.TryParse(aAddress, area) then
    Result := PlaceAt(area, aRule);
end;

procedure TPlaces.Add(aItem: integer; const aAddress: string; aRule: TAreaRule);
begin
  var place: TPlace;
  if Pos(' ', aAddress) = 0 then
    place := Placed(aAddress, aRule)
  else
  begin
    var areas: TAreasPlace := TAreasPlace.Create;
    place := areas;
    var texts: TArray<string> := aAddress.Split([' '], TStringSplitOptions.ExcludeEmpty);
    SetLength(areas.fPieces, Length(texts));
    for var index: integer := 0 to High(texts) do
    begin
      areas.fPieces[index].Text := texts[index];
      areas.fPieces[index].Place := Placed(texts[index], aRule);
    end;
  end;
  if place = nil then
    Exit;
  place.fItem := aItem;
  fItems.Add(place);
end;

procedure TPlaces.Add(aItem: integer; const aArea: TArea; aRule: TAreaRule);
begin
  var place: TPlace := PlaceAt(aArea, aRule);
  place.fItem := aItem;
  fItems.Add(place);
end;

procedure TPlaces.AddWithLines(aItem: integer; const aArea: TArea; aRule: TAreaRule);
begin
  Add(aItem, aArea, aRule);
  fItems.Last.fByLines := True;
end;

procedure TPlaces.AddTable(aItem: integer; const aTable: TJoinedPart);
begin
  var place: TTablePlace := TableAt(aTable);
  place.fItem := aItem;
  fItems.Add(place);
end;

procedure TPlaces.AddInTable(aItem: integer; const aAddress: string; const aTable: TJoinedPart; aWide: boolean);
begin
  var area: TArea;
  if not TArea.TryParse(aAddress, area) then
    Exit;
  var place: TInTablePlace := TInTablePlace.Create;
  Put(place, area, TAreaRule.arTable);
  place.fTable := TableAt(aTable);
  place.fWide := aWide;
  place.fItem := aItem;
  fItems.Add(place);
end;

procedure PutFormula(aPlace: TFormulaPlace; aOwner: TObject; aItem: integer; const aText: string);
begin
  aPlace.fOwner := aOwner;
  aPlace.fItem := aItem;
  aPlace.fWas := aText;
  aPlace.fNow := aText;
end;

procedure TPlaces.AddFormula(aOwner: TObject; aItem: integer; const aText: string; aRow: integer);
begin
  if aText = '' then
    Exit;
  var place: TFormulaPlace := TFormulaPlace.Create;
  PutFormula(place, aOwner, aItem, aText);
  place.fTextRow := aRow;
  fFormulas.Add(place);
end;

procedure TPlaces.AddSheetName(aOwner: TObject; aItem: integer; const aSheet: string);
begin
  var place: TSheetNamePlace := TSheetNamePlace.Create;
  PutFormula(place, aOwner, aItem, aSheet);
  fFormulas.Add(place);
end;

procedure TPlaces.AddCellFormula(aOwner: TObject; aItem: integer; const aText: string; aRow, aColumn: integer; const aRef: string);
begin
  if aText = '' then
    Exit;
  var place: TCellFormulaPlace := TCellFormulaPlace.Create;
  PutFormula(place, aOwner, aItem, aText);
  place.fTextRow := aRow;
  place.fRow := aRow;
  place.fColumn := aColumn;
  place.fRowNow := aRow;
  place.fColumnNow := aColumn;
  place.fRef := aRef;
  if (aRef <> '') and TArea.TryParse(aRef, place.fArea) then
    place.fAreaNow := place.fArea;
  fFormulas.Add(place);
end;

procedure TPlaces.Looked;
begin
end;

procedure TPlaces.FormulaMoved(aFormula: TFormulaPlace);
begin
end;

function TPlaces.Say(aFormula: TFormulaPlace; const aWhat: string): string;
begin
  Result := Format('a formula %s (%s)', [aWhat, aFormula.Was]);
end;

function TPlaces.PlaceOf(aItem: integer): TPlace;
begin
  for var place: TPlace in fItems do
    if place.Item = aItem then
      Exit(place);
  Result := nil;
end;

function TPlaces.ItemGone(aItem: integer): boolean;
begin
  var place: TPlace := PlaceOf(aItem);
  Result := (place <> nil) and place.IsGone;
end;

function TPlaces.Goes(aFormula: TFormulaPlace): boolean;
begin
  Result := False;
end;

const
  cAlone = ', Calcite does not move the table''s cells alone yet';

procedure TPlaces.Shift(const aMap: TFormulaMap);
begin
  for var place: TFormulaPlace in fFormulas do
  begin
    var why: string;
    var reads: boolean := place.Move(aMap, why);
    if fFormulaWhy <> '' then
      Continue;
    if not reads then
      fFormulaWhy := Say(place, 'does not read: ' + why)
    else if (place.fLost <> '') and not Goes(place) then
      if aMap.Lines.Change.ByRows then
        fFormulaWhy := Say(place, Format('refers to %s beside the table: it would go with the whole sheet rows', [place.fLost]) + cAlone)
      else
        fFormulaWhy := Say(place, Format('refers to %s above or under the table: it would go with the whole sheet column',
          [place.fLost]) + cAlone);
  end;
end;

function TPlaces.NamesGone(const aText: string): boolean;
begin
  var gone: TFormulaMap := fMap;
  gone.Lines := nil;
  var shifted: TShiftedFormula;
  Result := not ShiftFormula(aText, gone, shifted) or (shifted.Text <> aText);
end;

function TPlaces.TextNow(const aText: string): string;
begin
  var shifted: TShiftedFormula;
  ShiftFormula(aText, fMap, shifted);
  Result := shifted.Text;
end;

procedure TPlaces.AllLooked(const aBookNames: TArray<string>);
begin
end;

procedure TPlaces.TellFormulas;
begin
  for var index: integer := fFormulas.Count - 1 downto 0 do
    if fFormulas[index].fNow <> fFormulas[index].fWas then
      FormulaMoved(fFormulas[index]);
end;

procedure TPlaces.Refuse(const aWhy: string);
begin
  if fWhy = '' then
    fWhy := aWhy;
end;

procedure TPlaces.Note(const aText: string);
begin
  fNotes := fNotes + [aText];
end;

procedure TPlaces.List;
begin
end;

procedure TPlaces.ListFormulas;
begin
end;

procedure TPlaces.Before(aPlace: TPlace);
begin
end;

procedure TPlaces.Moved(aPlace: TPlace);
begin
end;

procedure TPlaces.Gone(aPlace: TPlace);
begin
end;

function TPlaces.GoneNames(aPlace: TPlace): TArray<string>;
begin
  Result := nil;
end;

function TPlaces.Refusal(aPlace: TPlace): string;
begin
  Result := '';
end;

procedure TPlaces.Written;
begin
end;

procedure TPlaces.Look(const aArea: TArea; var aFound: TArea);
begin
  List;
  for var place: TPlace in fItems do
    place.Look(aArea, aFound);
end;

function TPlaces.Told: boolean;
begin
  Result := False;
  for var index: integer := fItems.Count - 1 downto 0 do
  begin
    var place: TPlace := fItems[index];
    if not place.Changed then
      Continue;
    Result := True;
    if place.fGone then
      Gone(place)
    else
      Moved(place);
  end;
end;

{ TFormulaPlace }

function TFormulaPlace.Move(const aMap: TFormulaMap; out aWhy: string): boolean;
begin
  var shifted: TShiftedFormula;
  if aMap.Cells <> nil then
  begin
    var mine: TFormulaMap := aMap;
    mine.Row := fTextRow;
    mine.InCell := Self is TCellFormulaPlace;
    Result := ShiftFormula(fWas, mine, shifted);
  end
  else
    Result := ShiftFormula(fWas, aMap, shifted);
  fNamesCell := shifted.NamesCell;
  aWhy := shifted.Why;
  if not Result and (aMap.Cells <> nil) then
    Exit(not AnsiContainsText(fWas, aMap.Cells.Name));
  if not Result and (aMap.Names <> nil) then
    Exit(not aMap.Names.MayBeIn(fWas));
  if not Result and (aMap.SheetNames <> nil) then
    Exit(not TUtility.MayNameSheet(fWas, aMap.Sheet));
  if not Result then
    Exit(not aMap.OnSheet and not TUtility.MayNameSheet(fWas, aMap.Sheet));
  fNow := shifted.Text;
  fBookNames := shifted.BookNames;
  fLost := shifted.Lost;
  if fNow <> fWas then
    fMap := aMap;
end;

function TFormulaPlace.CellsNow(out aIndexes: TArray<integer>; out aCount: integer): boolean;
begin
  Result := (fMap.SheetNames = nil) and MovedCells(fWas, fNow, fMap, aIndexes, aCount); // a sheet renamed: each where it was
end;

{ TSheetNamePlace }

function TSheetNamePlace.Move(const aMap: TFormulaMap; out aWhy: string): boolean;
begin
  var now: string;
  if (aMap.SheetNames <> nil) and aMap.SheetNames.Find(fWas, now) then
    fNow := now;
  Result := True;
end;

{ TCellFormulaPlace }

function TCellFormulaPlace.Move(const aMap: TFormulaMap; out aWhy: string): boolean;
begin
  if aMap.OnSheet and (aMap.Lines <> nil) then
  begin
    fRowNow := aMap.Lines.Rows.Now(fRow);
    fColumnNow := aMap.Lines.Columns.Now(fColumn);
    if (fArea.Top > 0) and not aMap.Lines.Moved(fAreaNow, TAreaRule.arMerged) then
      fAreaNow := Default(TArea);
  end;
  fNamesCell := True;
  Result := IsGone or inherited Move(aMap, aWhy);
end;

function TCellFormulaPlace.GetIsGone: boolean;
begin
  Result := (fRowNow = 0) or (fColumnNow = 0);
end;

function TCellFormulaPlace.GetCell: string;
begin
  Result := TUtility.CellName(fRow, fColumn);
end;

function TCellFormulaPlace.AreaNow(out aArea: TArea): boolean;
begin
  aArea := fAreaNow;
  Result := fAreaNow.Top > 0;
end;

function TCellFormulaPlace.Changed: boolean;
begin
  Result := (fNow <> fWas) or (fRowNow <> fRow) or (fColumnNow <> fColumn) or (fAreaNow.Top <> fArea.Top) or
    (fAreaNow.Left <> fArea.Left) or (fAreaNow.Bottom <> fArea.Bottom) or (fAreaNow.Right <> fArea.Right);
end;

{ TPlacesRun }

constructor TPlacesRun.Create(const aChange: TSheetChange; const aSheet: string);
begin
  inherited Create;
  fFeatures := TList<TFeature>.Create;
  fChange := aChange;
  fMap := TSheetMap.Create;
  fFormulaMap.Sheet := aSheet;
end;

constructor TPlacesRun.CreateUnmoved(const aMap: TFormulaMap);
begin
  Create(Default(TSheetChange), aMap.Sheet);
  fFormulaMap := aMap;
end;

destructor TPlacesRun.Destroy;
begin
  for var feature: TFeature in fFeatures do
    feature.Places.Free;
  fFeatures.Free;
  fMap.Free;
  inherited;
end;

function TPlacesRun.Asks: boolean;
begin
  Result := (fChange.Count <> 0) or fFormulaMap.ChangesNames;
end;

procedure TPlacesRun.Enlist(aPlaces: TPlaces; const aSheet: string; aNames: boolean);
begin
  var feature: TFeature;
  feature.Places := aPlaces;
  feature.Sheet := aSheet;
  feature.Names := aNames;
  fFeatures.Add(feature);
end;

procedure TPlacesRun.Add(aPlaces: TPlaces);
begin
  Enlist(aPlaces, fFormulaMap.Sheet);
  aPlaces.List;
end;

procedure TPlacesRun.AddFormulas(aPlaces: TPlaces; const aSheet: string);
begin
  Enlist(aPlaces, aSheet);
end;

procedure TPlacesRun.AddNames(aPlaces: TPlaces);
begin
  Enlist(aPlaces, '', True);
end;

procedure TPlacesRun.KeepFirst;
begin
  var keeps: boolean := False;
  for var feature: TFeature in fFeatures do
    for var place: TPlace in feature.Places.fItems do
      if place.KeepsFirst(fChange) then // TRAP: every place is asked, each remembers its answer
        keeps := True;
  if not keeps then
    Exit;
  Inc(fChange.First);
  Dec(fChange.Count);
  for var feature: TFeature in fFeatures do
    for var place: TPlace in feature.Places.fItems do
      if place.LeftBare(fChange) then
        feature.Places.Refuse(Format('the table at %s would be left a header alone: a table beside it loses all its rows and keeps the ' +
          'one that header is in. Delete one of the two tables first', [place.Address]));
end;

procedure TPlacesRun.StartPlaces;
begin
  KeepFirst;
  var joined: TArray<TJoinedPart> := nil;
  for var feature: TFeature in fFeatures do
    for var place: TPlace in feature.Places.fItems do
      if (place is TTablePlace) and TTablePlace(place).TakesRows(fChange) then
        joined := joined + [TTablePlace(place).fParts];
  fMap.Take(fChange, joined);
  for var feature: TFeature in fFeatures do
    for var place: TPlace in feature.Places.fItems do
    begin
      place.Move(fMap);
      if not place.Changed then
        Continue;
      feature.Places.Before(place);
      fGoneNames := fGoneNames + feature.Places.GoneNames(place);
    end;
end;

procedure TPlacesRun.TellBookNames;
begin
  var names: TDictionary<string, boolean> := TDictionary<string, boolean>.Create(TIStringComparer.Ordinal); // each once
  try
    for var feature: TFeature in fFeatures do
      if not feature.Names then
        for var formula: TFormulaPlace in feature.Places.fFormulas do
          for var name: string in formula.fBookNames do
            names.AddOrSetValue(name, True);
    for var feature: TFeature in fFeatures do
      feature.Places.AllLooked(names.Keys.ToArray);
  finally
    names.Free;
  end;
end;

function TPlacesRun.Start: TSheetChange;
begin
  if not fFormulaMap.ChangesNames then
  begin
    StartPlaces;
    fFormulaMap := TFormulaMap.Moved(fFormulaMap.Sheet, fMap, fGoneNames);
  end;
  var map: TFormulaMap := fFormulaMap;
  if Asks then
    for var feature: TFeature in fFeatures do
    begin
      map.OnSheet := feature.Sheet = map.Sheet; // the walk's own names, spelled the same
      map.InName := feature.Names;
      feature.Places.fTablesStay := not map.ChangesNames;
      feature.Places.fMap := map;
      feature.Places.ListFormulas;
      feature.Places.Shift(map);
      feature.Places.Looked;
    end;
  if fFormulaMap.SheetGone then
    TellBookNames;
  Result := fChange;
end;

function TPlacesRun.Refusal: string;
begin
  Result := '';
  for var feature: TFeature in fFeatures do
  begin
    if feature.Places.fWhy <> '' then
      Exit(feature.Places.fWhy);
    for var place: TPlace in feature.Places.fItems do
    begin
      Result := feature.Places.Refusal(place);
      if Result <> '' then
        Exit;
    end;
  end;
  for var feature: TFeature in fFeatures do
    if feature.Places.fFormulaWhy <> '' then
      Exit(feature.Places.fFormulaWhy);
end;

function TPlacesRun.Notes: TArray<string>;
begin
  Result := nil;
  for var feature: TFeature in fFeatures do
    Result := Result + feature.Places.fNotes;
end;

procedure TPlacesRun.Apply;
begin
  for var feature: TFeature in fFeatures do
    feature.Places.TellFormulas;
  var written: TList<TPlaces> := TList<TPlaces>.Create;
  try
    for var feature: TFeature in fFeatures do
      if feature.Places.Told then
        written.Add(feature.Places);
    // from the last to the first, as the items: a table's part goes after its filter and its sort
    for var index: integer := written.Count - 1 downto 0 do
      written[index].Written;
  finally
    written.Free;
  end;
end;

end.
