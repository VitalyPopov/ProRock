unit ProRock.Calcite.Places;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.Generics.Collections, ProRock.Calcite.Utility;

type
  // how an area takes the moves, by what it is
  TAreaRule = (
    arFormula, // a formula's range: the only one that grows with the rows a table takes in
    arFormat, // a conditional format's, validation's: new rows right after its end join it
    arPlain, // a link's, ignored errors', a protected range's
    arMerged, // a merged area, a sort, a pivot table: at the sheet's end it leaves the end when it moves up whole
    arTable, // a table, its sort: the sheet's end is a row as any other
    // a drawing's object, never gone: each end goes with its own cell, a deleted one's to what follows, one pushed off to the last
    arAnchor
  );

  // an area's four ends: its first and last line along the axis, and across it
  TAreaEnd = (aeFirst, aeLast, aeAcrossFirst, aeAcrossLast);

  // the areas with each end between Low and High, in the file's numbers
  TAreaBounds = record
    Low, High: array[TAreaEnd] of integer;
    class function Every: TAreaBounds; static;
    // False: an end has no place left
    function Possible: boolean;
    function Common(const aOther: TAreaBounds): TAreaBounds;
    function Contains(const aInner: TAreaBounds): boolean;
    function Holds(aFirst, aLast, aAcrossFirst, aAcrossLast: integer): boolean;
  end;

  // the areas that hold a line, as a list of bounds: an area is in when one of them has it
  TAreaSet = record
    Items: TArray<TAreaBounds>;
    procedure Add(const aBounds: TAreaBounds);
    procedure AddAll(const aOther: TAreaSet);
    function Common(const aOther: TAreaSet): TAreaSet;
    function Without(const aOther: TAreaSet): TAreaSet;
    function Holds(aFirst, aLast, aAcrossFirst, aAcrossLast: integer): boolean;
  end;

  // the line that new ones are as: the one before them, the one after, none
  TLineLook = (llBefore, llAfter, llNone);

  // what new lines are as, for areas within Low..High across them (the file's numbers); beside those as the line before
  TBandLook = record
    Line: TLineLook;
    Low, High: integer;
    function LineFor(aAcrossFirst, aAcrossLast: integer): TLineLook;
    function Same(const aOther: TBandLook): boolean;
  end;

  // lines (rows, or columns) that kept together since the file, or new ones inserted together
  TBand = record
    // where its first line stands now
    First, Count: integer;
    // the file's number of its first line, 0: new lines
    FileFirst: integer;
    // new lines: in every area that starts at Above or before and ends at Below or after
    Above, Below: integer;
    // new lines: the formulas' areas that hold them, nil: as Above and Below tell
    Areas: TArray<TAreaBounds>;
    // new lines: the formats' areas that take them in
    Look: TBandLook;
    function Next: integer; inline;
    // of its last line; a file's line is its own
    function LastAbove: integer;
    // of its first line
    function FirstBelow: integer;
    function SameAreas(const aOther: TBand): boolean;
    // new lines: a format's area takes them in, the line they are as is in it
    function LooksIn(aFirst, aLast, aAcrossFirst, aAcrossLast: integer): boolean;
  end;

  // the file's rows or columns as they stand now, and back; TRAP: after many moves not exact for areas to the sheet's last line
  TBandMap = class
  private
    fLimit: integer;
    // by First, and so by the file's numbers too; past the last one: empty lines come in at the sheet's end
    fBands: TList<TBand>;
    // the first band that ends at aLine or after it
    function IndexOf(aLine: integer): integer;
    // the first band whose lines' Above gets to aFile
    function IndexOfFile(aFile: integer): integer;
    // a band starts at aLine; its index
    function Split(aLine: integer): integer;
    procedure Shift(aIndex, aCount: integer);
    // the band and the one before it made one when they are
    procedure Join(aIndex: integer);
    procedure CutAtLimit;
    // the band's lines in the area, False: none
    function InArea(const aBand: TBand; aRule: TAreaRule; aFirst, aLast, aAcrossFirst, aAcrossLast: integer;
      out aLow, aHigh: integer): boolean;
  public
    // aLimit: the sheet's last row or column
    constructor Create(aLimit: integer);
    destructor Destroy; override;
    // aGrown: the areas that take the new lines in besides those around them; aFirst from 1 to the limit
    procedure Insert(aFirst, aCount: integer; const aGrown: TArray<TAreaBounds> = nil); overload;
    procedure Insert(aFirst, aCount: integer; const aGrown: TArray<TAreaBounds>; const aLook: TBandLook); overload;
    procedure Delete(aFirst, aCount: integer);
    // where the file's line stands now, 0: deleted or pushed off the sheet
    function Now(aFile: integer): integer;
    // where the file's line stands now; a deleted one's: what follows it, one pushed off the sheet: the last line
    function Follows(aFile: integer): integer;
    // the file's line that stands at aLine now, 0: a new one
    function InFile(aLine: integer): integer;
    // the file's line whose look the line at aLine has: its own, a new one's the line before it; 0: none
    function Source(aLine: integer): integer;
    // the first line of the file after aLine, or the one there
    function Below(aLine: integer): integer;
    // the formulas' areas that hold the line at aLine now
    function AreasAt(aLine: integer): TAreaSet;
    // the file's lines aFirst..aLast as they stand now, False: none is left; across: the area's other two ends, in the file's numbers
    function Moved(var aFirst, aLast: integer; aRule: TAreaRule; aAcrossFirst: integer = 1; aAcrossLast: integer = MaxInt): boolean;
    // how many bands it takes
    function Count: integer;
  end;

  // a table's rows (Top its header, Bottom its totals, if shown) and columns before the change
  TJoinedPart = record
    Top, DataTop, DataBottom, Bottom, Left, Right: integer;
  end;

  // what of a table new rows or columns are, tpNone: nothing
  TTablePart = (tpNone, tpBody, tpTotals);

  // rows or columns inserted or deleted: Count of them at First; 0: nothing moves, a table alone changes by what Joins says
  TSheetChange = record
    ByRows, Inserted: boolean;
    First, Count: integer;
    // an insert: the part they join, and of which table; a delete: tpTotals - the totals row is hidden, its labels stay
    Joins: TTablePart;
    Table: TJoinedPart;
    class function Insert(aByRows: boolean; aFirst, aCount: integer): TSheetChange; static;
    class function Delete(aByRows: boolean; aFirst, aCount: integer): TSheetChange; static;
    // the last row or column of it
    function Last: integer;
    // new lines at the first line of the body they join: as the one after them in the table's lines
    function LeadsBody: boolean;
    // the part of the table over aArea that it joins, tpNone when it joins another or none
    function PartOf(const aArea: TArea): TTablePart;
    // lines of aFirst..aLast deleted, or new ones between them
    function Cuts(aFirst, aLast: integer): boolean;
  end;

  // a sheet's rows and columns: every address in the file as it is now
  TSheetMap = class
  private
    fRows, fColumns: TBandMap;
    fChange: TSheetChange;
    // the areas that grow with the part: in its columns, over all its data rows and nothing beyond it
    function GrownWith(const aPart: TJoinedPart): TAreaSet;
    function LookOf(const aChange: TSheetChange): TBandLook;
  public
    constructor Create;
    destructor Destroy; override;
    // aJoined: the tables whose body the new rows join (none for columns)
    procedure Insert(aByRows: boolean; aFirst, aCount: integer; const aJoined: TArray<TJoinedPart> = nil);
    procedure Delete(aByRows: boolean; aFirst, aCount: integer);
    // TRAP: the look alone of what an insert joins; a table's formulas do not grow by it yet
    procedure Take(const aChange: TSheetChange);
    // an area in the file's numbers as it stands now, False: nothing of it is left
    function Moved(var aArea: TArea; aRule: TAreaRule): boolean;
    property Rows: TBandMap read fRows;
    property Columns: TBandMap read fColumns;
  end;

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
    // its first (last) row or column was deleted
    property StartGone: boolean read GetStartGone;
    property EndGone: boolean read GetEndGone;
    // where its row (column) aIndex stands in it now, both from 0; -1: gone
    function RowNow(aIndex: integer): integer;
    function ColumnNow(aIndex: integer): integer;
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
    function KeepsFirst(const aChange: TSheetChange): boolean; override;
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

  // a feature's addresses on the changed sheet: it lists them and writes what it is told, it works out none itself
  TPlaces = class
  private
    fItems: TObjectList<TPlace>;
    fWhy: string;
    // Moved and Gone for what changed, False: nothing did
    function Told: boolean;
  protected
    // one area or several with spaces between; one that does not read as an address is left as it is
    procedure Add(aItem: integer; const aAddress: string; aRule: TAreaRule); overload;
    procedure Add(aItem: integer; const aArea: TArea; aRule: TAreaRule); overload;
    // a filter's, a table's: told also when lines of it move or go and its address stays (one to the sheet's end)
    procedure AddWithLines(aItem: integer; const aAddress: string; aRule: TAreaRule); overload;
    procedure AddWithLines(aItem: integer; const aArea: TArea; aRule: TAreaRule); overload;
    procedure AddTable(aItem: integer; const aTable: TJoinedPart);
    // a range over aTable's data; aWide: over all its columns
    procedure AddInTable(aItem: integer; const aAddress: string; const aTable: TJoinedPart; aWide: boolean);
    // in List: the change cannot be made whatever it is (a part that does not read); the first why stays
    procedure Refuse(const aWhy: string);
    // Add for each address, the items in their order
    procedure List; virtual; abstract;
    // before anything moves, for a place that will change: what Moved needs of the sheet as it was
    procedure Before(aPlace: TPlace); virtual;
    // why the change cannot be made, '' when it can: asked of every place before anything is written
    function Refusal(aPlace: TPlace): string; virtual;
    // told from the last item to the first, only of those that changed; TRAP: other features' addresses may still be the old ones
    procedure Moved(aPlace: TPlace); virtual; abstract;
    // nothing of it is left
    procedure Gone(aPlace: TPlace); virtual; abstract;
    // after them, when there was any, and after every other feature's: what needs the sheet as it is now, cells
    procedure Written; virtual;
  public
    constructor Create;
    destructor Destroy; override;
    // apart from a change: which of its addresses stands over aArea; aFound: the topmost so far (Top 0: none)
    procedure Look(const aArea: TArea; var aFound: TArea);
  end;

  // one change through the sheet's features: Add lists a feature's addresses, Start finds where they will stand, Apply writes
  TPlacesRun = class
  private
    fChange: TSheetChange;
    fMap: TSheetMap;
    fFeatures: TObjectList<TPlaces>;
  public
    constructor Create(const aChange: TSheetChange);
    destructor Destroy; override;
    // aPlaces is the run's from here on
    procedure Add(aPlaces: TPlaces);
    // after the last Add: the change as it will be made, one row shorter when a table keeps its first data row
    function Start: TSheetChange;
    // the first why of the features in their order, '' when none refuses
    function Refusal: string;
    // every feature's addresses, then every feature's Written from the last to the first
    procedure Apply;
  end;

implementation

uses System.SysUtils, System.Math;

{ TAreaBounds }

class function TAreaBounds.Every: TAreaBounds;
begin
  for var item: TAreaEnd := System.Low(TAreaEnd) to System.High(TAreaEnd) do
  begin
    Result.Low[item] := 1;
    Result.High[item] := MaxInt;
  end;
end;

function TAreaBounds.Possible: boolean;
begin
  Result := True;
  for var item: TAreaEnd := System.Low(TAreaEnd) to System.High(TAreaEnd) do
    Result := Result and (Low[item] <= High[item]);
end;

function TAreaBounds.Common(const aOther: TAreaBounds): TAreaBounds;
begin
  for var item: TAreaEnd := System.Low(TAreaEnd) to System.High(TAreaEnd) do
  begin
    Result.Low[item] := Max(Low[item], aOther.Low[item]);
    Result.High[item] := Min(High[item], aOther.High[item]);
  end;
end;

function TAreaBounds.Contains(const aInner: TAreaBounds): boolean;
begin
  Result := True;
  for var item: TAreaEnd := System.Low(TAreaEnd) to System.High(TAreaEnd) do
    Result := Result and (Low[item] <= aInner.Low[item]) and (High[item] >= aInner.High[item]);
end;

function TAreaBounds.Holds(aFirst, aLast, aAcrossFirst, aAcrossLast: integer): boolean;
begin
  Result := (aFirst >= Low[TAreaEnd.aeFirst]) and (aFirst <= High[TAreaEnd.aeFirst]) and
    (aLast >= Low[TAreaEnd.aeLast]) and (aLast <= High[TAreaEnd.aeLast]) and
    (aAcrossFirst >= Low[TAreaEnd.aeAcrossFirst]) and (aAcrossFirst <= High[TAreaEnd.aeAcrossFirst]) and
    (aAcrossLast >= Low[TAreaEnd.aeAcrossLast]) and (aAcrossLast <= High[TAreaEnd.aeAcrossLast]);
end;

{ TAreaSet }

// what another one has already is left out
procedure TAreaSet.Add(const aBounds: TAreaBounds);
begin
  if not aBounds.Possible then
    Exit;
  for var item: TAreaBounds in Items do
    if item.Contains(aBounds) then
      Exit;
  var kept: TArray<TAreaBounds> := nil;
  for var item: TAreaBounds in Items do
    if not aBounds.Contains(item) then
      kept := kept + [item];
  Items := kept + [aBounds];
end;

procedure TAreaSet.AddAll(const aOther: TAreaSet);
begin
  for var item: TAreaBounds in aOther.Items do
    Add(item);
end;

function TAreaSet.Common(const aOther: TAreaSet): TAreaSet;
begin
  Result.Items := nil;
  for var item: TAreaBounds in Items do
    for var other: TAreaBounds in aOther.Items do
      Result.Add(item.Common(other));
end;

function TAreaSet.Without(const aOther: TAreaSet): TAreaSet;
begin
  Result.Items := Items;
  for var other: TAreaBounds in aOther.Items do
  begin
    var left: TAreaSet;
    left.Items := nil;
    for var item: TAreaBounds in Result.Items do
    begin
      var rest: TAreaBounds := item;
      if not rest.Common(other).Possible then
      begin
        left.Add(rest);
        Continue;
      end;
      // what stands outside other is taken off one end after another
      for var place: TAreaEnd := Low(TAreaEnd) to High(TAreaEnd) do
      begin
        var piece: TAreaBounds := rest;
        piece.High[place] := Min(rest.High[place], other.Low[place] - 1);
        left.Add(piece);
        if other.High[place] < rest.High[place] then
        begin
          piece := rest;
          piece.Low[place] := Max(rest.Low[place], other.High[place] + 1);
          left.Add(piece);
        end;
        rest.Low[place] := Max(rest.Low[place], other.Low[place]);
        rest.High[place] := Min(rest.High[place], other.High[place]);
      end;
    end;
    Result := left;
  end;
end;

function TAreaSet.Holds(aFirst, aLast, aAcrossFirst, aAcrossLast: integer): boolean;
begin
  Result := False;
  for var item: TAreaBounds in Items do
    Result := Result or item.Holds(aFirst, aLast, aAcrossFirst, aAcrossLast);
end;

{ TBandLook }

function TBandLook.LineFor(aAcrossFirst, aAcrossLast: integer): TLineLook;
begin
  Result := TLineLook.llBefore;
  if (aAcrossFirst >= Low) and (aAcrossLast <= High) then
    Result := Line;
end;

function TBandLook.Same(const aOther: TBandLook): boolean;
begin
  Result := (Line = aOther.Line) and (Low = aOther.Low) and (High = aOther.High);
end;

{ TBand }

function TBand.Next: integer;
begin
  Result := First + Count;
end;

function TBand.LastAbove: integer;
begin
  if FileFirst > 0 then
    Result := FileFirst + Count - 1
  else
    Result := Above;
end;

function TBand.FirstBelow: integer;
begin
  if FileFirst > 0 then
    Result := FileFirst
  else
    Result := Below;
end;

function TBand.SameAreas(const aOther: TBand): boolean;
begin
  Result := (Above = aOther.Above) and (Below = aOther.Below) and (Length(Areas) = Length(aOther.Areas)) and
    Look.Same(aOther.Look);
  for var index: integer := 0 to High(Areas) do
    Result := Result and Areas[index].Contains(aOther.Areas[index]) and aOther.Areas[index].Contains(Areas[index]);
end;

function TBand.LooksIn(aFirst, aLast, aAcrossFirst, aAcrossLast: integer): boolean;
begin
  case Look.LineFor(aAcrossFirst, aAcrossLast) of
    TLineLook.llBefore:
      Result := (aFirst <= Above) and (Above <= aLast);
    TLineLook.llAfter:
      Result := (aFirst <= Below) and (Below <= aLast);
  else
    Result := False;
  end;
end;

{ TBandMap }

constructor TBandMap.Create(aLimit: integer);
begin
  inherited Create;
  fLimit := aLimit;
  fBands := TList<TBand>.Create;
  var every: TBand := Default(TBand);
  every.First := 1;
  every.Count := aLimit;
  every.FileFirst := 1;
  fBands.Add(every);
end;

destructor TBandMap.Destroy;
begin
  fBands.Free;
  inherited;
end;

function TBandMap.IndexOf(aLine: integer): integer;
begin
  Result := 0;
  var finish: integer := fBands.Count;
  while Result < finish do
  begin
    var middle: integer := (Result + finish) div 2;
    if fBands.List[middle].Next <= aLine then
      Result := middle + 1
    else
      finish := middle;
  end;
end;

function TBandMap.IndexOfFile(aFile: integer): integer;
begin
  Result := 0;
  var finish: integer := fBands.Count;
  while Result < finish do
  begin
    var middle: integer := (Result + finish) div 2;
    if fBands.List[middle].LastAbove < aFile then
      Result := middle + 1
    else
      finish := middle;
  end;
end;

function TBandMap.Split(aLine: integer): integer;
begin
  Result := IndexOf(aLine);
  if (Result = fBands.Count) or (fBands.List[Result].First >= aLine) then
    Exit;
  var rest: TBand := fBands.List[Result];
  var kept: integer := aLine - rest.First;
  fBands.List[Result].Count := kept;
  Inc(rest.First, kept);
  Dec(rest.Count, kept);
  if rest.FileFirst > 0 then
    Inc(rest.FileFirst, kept);
  Inc(Result);
  fBands.Insert(Result, rest);
end;

procedure TBandMap.Shift(aIndex, aCount: integer);
begin
  for var index: integer := aIndex to fBands.Count - 1 do
    Inc(fBands.List[index].First, aCount);
end;

procedure TBandMap.Join(aIndex: integer);
begin
  if (aIndex < 1) or (aIndex >= fBands.Count) then
    Exit;
  var before: TBand := fBands.List[aIndex - 1];
  var band: TBand := fBands.List[aIndex];
  var one: boolean;
  if (before.FileFirst > 0) and (band.FileFirst > 0) then
    one := before.FileFirst + before.Count = band.FileFirst
  else
    one := (before.FileFirst = band.FileFirst) and before.SameAreas(band);
  if not one then
    Exit;
  Inc(fBands.List[aIndex - 1].Count, band.Count);
  fBands.Delete(aIndex);
end;

procedure TBandMap.CutAtLimit;
begin
  while (fBands.Count > 0) and (fBands.List[fBands.Count - 1].First > fLimit) do
    fBands.Delete(fBands.Count - 1);
  if fBands.Count > 0 then
  begin
    var last: integer := fBands.Count - 1;
    fBands.List[last].Count := Min(fBands.List[last].Count, fLimit - fBands.List[last].First + 1);
  end;
end;

procedure TBandMap.Insert(aFirst, aCount: integer; const aGrown: TArray<TAreaBounds>);
begin
  Insert(aFirst, aCount, aGrown, Default(TBandLook));
end;

procedure TBandMap.Insert(aFirst, aCount: integer; const aGrown: TArray<TAreaBounds>; const aLook: TBandLook);
begin
  var before: integer := IndexOf(aFirst - 1);
  // past the last band all lines are empty anyway
  if (aCount < 1) or (before = fBands.Count) then
    Exit;
  var band: TBand := Default(TBand);
  band.First := aFirst;
  band.Count := aCount;
  band.Look := aLook;
  band.Above := Source(aFirst - 1);
  band.Below := Below(aFirst);
  var after: integer := IndexOf(aFirst);
  if (aGrown <> nil) or (fBands.List[before].Areas <> nil) or
    (after < fBands.Count) and (fBands.List[after].Areas <> nil) then
  begin
    var areas: TAreaSet := AreasAt(aFirst - 1).Common(AreasAt(aFirst));
    var grown: TAreaSet;
    grown.Items := aGrown;
    areas.AddAll(grown);
    band.Areas := areas.Items;
  end;
  var index: integer := Split(aFirst);
  Shift(index, aCount);
  fBands.Insert(index, band);
  Join(index + 1);
  Join(index);
  CutAtLimit;
end;

procedure TBandMap.Delete(aFirst, aCount: integer);
begin
  if aCount < 1 then
    Exit;
  var index: integer := Split(aFirst);
  var finish: integer := Split(aFirst + aCount);
  fBands.DeleteRange(index, finish - index);
  Shift(index, -aCount);
  Join(index);
end;

function TBandMap.Now(aFile: integer): integer;
begin
  Result := 0;
  // the new lines right after a deleted line have its number as their Above
  for var index: integer := IndexOfFile(aFile) to fBands.Count - 1 do
  begin
    var band: TBand := fBands.List[index];
    if band.FileFirst = 0 then
      Continue;
    if band.FileFirst <= aFile then
      Result := band.First + aFile - band.FileFirst;
    Exit;
  end;
end;

function TBandMap.Follows(aFile: integer): integer;
begin
  Result := 1;
  if fBands.Count = 0 then
    Exit;
  var index: integer := IndexOfFile(aFile);
  if index = fBands.Count then
    Exit(Min(fBands.List[index - 1].Next, fLimit));
  var band: TBand := fBands.List[index];
  Result := band.First;
  if band.FileFirst > 0 then
    Inc(Result, Max(aFile - band.FileFirst, 0));
end;

function TBandMap.InFile(aLine: integer): integer;
begin
  Result := 0;
  var index: integer := IndexOf(aLine);
  if (index < fBands.Count) and (fBands.List[index].FileFirst > 0) then
    Result := fBands.List[index].FileFirst + aLine - fBands.List[index].First;
end;

function TBandMap.Source(aLine: integer): integer;
begin
  Result := 0;
  if aLine < 1 then
    Exit;
  var index: integer := IndexOf(aLine);
  if index = fBands.Count then
    Exit;
  Result := InFile(aLine);
  if Result = 0 then
    Result := fBands.List[index].Above;
end;

function TBandMap.Below(aLine: integer): integer;
begin
  var index: integer := IndexOf(aLine);
  if index = fBands.Count then
    Exit(MaxInt);
  Result := InFile(aLine);
  if Result = 0 then
    Result := fBands.List[index].Below;
end;

function TBandMap.AreasAt(aLine: integer): TAreaSet;
begin
  Result.Items := nil;
  if aLine < 1 then
    Exit;
  var index: integer := IndexOf(aLine);
  if index = fBands.Count then
    Exit;
  if fBands.List[index].Areas <> nil then
  begin
    Result.Items := fBands.List[index].Areas;
    Exit;
  end;
  var around: TAreaBounds := TAreaBounds.Every;
  around.High[TAreaEnd.aeFirst] := Source(aLine);
  around.Low[TAreaEnd.aeLast] := Below(aLine);
  Result.Add(around);
end;

function TBandMap.InArea(const aBand: TBand; aRule: TAreaRule; aFirst, aLast, aAcrossFirst, aAcrossLast: integer;
  out aLow, aHigh: integer): boolean;
begin
  aLow := aBand.First;
  aHigh := aBand.Next - 1;
  if aBand.FileFirst > 0 then
  begin
    var offset: integer := aBand.First - aBand.FileFirst;
    aLow := Max(aLow, aFirst + offset);
    aHigh := Min(aHigh, aLast + offset);
    Exit(aLow <= aHigh);
  end;
  Result := (aFirst <= aBand.Above) and (aBand.Below <= aLast) or
    (aRule = TAreaRule.arFormat) and aBand.LooksIn(aFirst, aLast, aAcrossFirst, aAcrossLast);
  if not Result and (aRule = TAreaRule.arFormula) then
    for var item: TAreaBounds in aBand.Areas do
      Result := Result or item.Holds(aFirst, aLast, aAcrossFirst, aAcrossLast);
end;

function TBandMap.Moved(var aFirst, aLast: integer; aRule: TAreaRule; aAcrossFirst, aAcrossLast: integer): boolean;
begin
  Result := False;
  if fBands.Count = 0 then
    Exit;
  // nothing moved along this axis
  if (fBands.List[0].FileFirst = 1) and (fBands.List[0].Count = fLimit) then
    Exit(True);
  // every line stays every line
  if (aFirst = 1) and (aLast = fLimit) then
  begin
    if aRule = TAreaRule.arTable then
      aLast := fBands.List[fBands.Count - 1].Next - 1;
    Exit(True);
  end;
  var low, high, other: integer;
  // new lines a table took in may stand before the area's first line in the file
  var index: integer := IndexOfFile(aFirst);
  while (index > 0) and (fBands.List[index - 1].FileFirst = 0) do
    Dec(index);
  var finish: integer := Min(IndexOfFile(aLast + 1), fBands.Count - 1);
  while not Result and (index <= finish) do
  begin
    Result := InArea(fBands.List[index], aRule, aFirst, aLast, aAcrossFirst, aAcrossLast, low, other);
    Inc(index);
  end;
  if not Result then
    Exit;
  while not InArea(fBands.List[finish], aRule, aFirst, aLast, aAcrossFirst, aAcrossLast, other, high) do
    Dec(finish);
  if aLast = fLimit then
  begin
    var standsAt: integer := Now(aFirst);
    if (aRule <> TAreaRule.arTable) and ((aRule <> TAreaRule.arMerged) or (standsAt = 0) or (standsAt >= aFirst)) then
      high := fLimit;
  end;
  aFirst := low;
  aLast := high;
end;

function TBandMap.Count: integer;
begin
  Result := fBands.Count;
end;

{ TSheetMap }

constructor TSheetMap.Create;
begin
  inherited Create;
  fRows := TBandMap.Create(TUtility.cMaxRow);
  fColumns := TBandMap.Create(TUtility.cMaxColumn);
end;

destructor TSheetMap.Destroy;
begin
  fColumns.Free;
  fRows.Free;
  inherited;
end;

function TSheetMap.GrownWith(const aPart: TJoinedPart): TAreaSet;
begin
  Result := fRows.AreasAt(aPart.DataTop).Common(fRows.AreasAt(aPart.DataBottom));
  Result := Result.Without(fRows.AreasAt(aPart.Top - 1)).Without(fRows.AreasAt(aPart.Bottom + 1));
  var inside: TAreaBounds := TAreaBounds.Every;
  inside.Low[TAreaEnd.aeAcrossFirst] := fColumns.Source(aPart.Left - 1) + 1;
  inside.High[TAreaEnd.aeAcrossLast] := fColumns.Below(aPart.Right + 1) - 1;
  var columns: TAreaSet;
  columns.Items := [inside];
  Result := Result.Common(columns);
end;

procedure TSheetMap.Insert(aByRows: boolean; aFirst, aCount: integer; const aJoined: TArray<TJoinedPart>);
begin
  if not aByRows then
  begin
    fColumns.Insert(aFirst, aCount);
    Exit;
  end;
  var grown: TAreaSet;
  grown.Items := nil;
  for var part: TJoinedPart in aJoined do
    grown.AddAll(GrownWith(part));
  fRows.Insert(aFirst, aCount, grown.Items);
end;

procedure TSheetMap.Delete(aByRows: boolean; aFirst, aCount: integer);
begin
  if aByRows then
    fRows.Delete(aFirst, aCount)
  else
    fColumns.Delete(aFirst, aCount);
end;

// at the first line of a table's body as the line after them, a totals row as none
function TSheetMap.LookOf(const aChange: TSheetChange): TBandLook;
begin
  Result := Default(TBandLook);
  var table: TJoinedPart := aChange.Table;
  var across: TBandMap := fColumns;
  var low: integer := table.Left;
  var high: integer := table.Right;
  if not aChange.ByRows then
  begin
    across := fRows;
    low := table.Top;
    high := table.Bottom;
  end;
  if aChange.Joins = TTablePart.tpTotals then
    Result.Line := TLineLook.llNone
  else if aChange.LeadsBody then
    Result.Line := TLineLook.llAfter
  else
    Exit;
  Result.Low := across.Source(low - 1) + 1;
  Result.High := across.Below(high + 1) - 1;
end;

procedure TSheetMap.Take(const aChange: TSheetChange);
begin
  fChange := aChange;
  if not aChange.Inserted then
    Delete(aChange.ByRows, aChange.First, aChange.Count)
  else if aChange.ByRows then
    fRows.Insert(aChange.First, aChange.Count, nil, LookOf(aChange))
  else
    fColumns.Insert(aChange.First, aChange.Count, nil, LookOf(aChange));
end;

function TSheetMap.Moved(var aArea: TArea; aRule: TAreaRule): boolean;
begin
  if aRule = TAreaRule.arAnchor then
  begin
    aArea.Top := fRows.Follows(aArea.Top);
    aArea.Bottom := fRows.Follows(aArea.Bottom);
    aArea.Left := fColumns.Follows(aArea.Left);
    aArea.Right := fColumns.Follows(aArea.Right);
    Exit(True);
  end;
  var now: TArea := aArea;
  Result := fRows.Moved(now.Top, now.Bottom, aRule, aArea.Left, aArea.Right) and
    fColumns.Moved(now.Left, now.Right, aRule, aArea.Top, aArea.Bottom);
  if Result then
    aArea := now;
end;

{ TSheetChange }

class function TSheetChange.Insert(aByRows: boolean; aFirst, aCount: integer): TSheetChange;
begin
  Result := Delete(aByRows, aFirst, aCount);
  Result.Inserted := True;
end;

class function TSheetChange.Delete(aByRows: boolean; aFirst, aCount: integer): TSheetChange;
begin
  Result := Default(TSheetChange);
  Result.ByRows := aByRows;
  Result.First := aFirst;
  Result.Count := aCount;
end;

function TSheetChange.Last: integer;
begin
  Result := First + Count - 1;
end;

function TSheetChange.LeadsBody: boolean;
begin
  Result := Inserted and (Joins = TTablePart.tpBody);
  if ByRows then // under a header alone there is no row to be as
    Result := Result and (First = Table.DataTop) and (First <= Table.Bottom)
  else
    Result := Result and (First = Table.Left);
end;

function TSheetChange.PartOf(const aArea: TArea): TTablePart;
begin
  Result := TTablePart.tpNone;
  if (Table.Top = aArea.Top) and (Table.Left = aArea.Left) then
    Result := Joins;
end;

function TSheetChange.Cuts(aFirst, aLast: integer): boolean;
begin
  if Count = 0 then
    Result := False
  else if Inserted then
    Result := (First > aFirst) and (First <= aLast)
  else
    Result := (First <= aLast) and (First + Count > aFirst);
end;

{ TPlace }

function TPlace.KeepsFirst(const aChange: TSheetChange): boolean;
begin
  Result := False;
end;

procedure TPlace.Move(aMap: TSheetMap);
begin
  fMap := aMap;
  fGone := not aMap.Moved(fNow, fRule);
  fRowsCut := ByRows and aMap.fChange.Cuts(fWas.Top, fWas.Bottom);
  fColumnsCut := not ByRows and aMap.fChange.Cuts(fWas.Left, fWas.Right);
end;

function TPlace.Changed: boolean;
begin
  Result := fGone or (fNow.Top <> fWas.Top) or (fNow.Left <> fWas.Left) or (fNow.Bottom <> fWas.Bottom) or
    (fNow.Right <> fWas.Right) or fByLines and (fRowsCut or fColumnsCut or (RowNow(0) <> 0) or (ColumnNow(0) <> 0)) or
    (fRule = TAreaRule.arAnchor) and (StartGone or EndGone);
end;

function TPlace.GetByRows: boolean;
begin
  Result := fMap.fChange.ByRows;
end;

function TPlace.GetPushedOff: boolean;
begin
  Result := fGone and fMap.fChange.Inserted;
end;

function TPlace.GetStays: boolean;
begin
  Result := (fMap.Rows.Now(fWas.Bottom) = fWas.Bottom) and (fMap.Columns.Now(fWas.Right) = fWas.Right);
end;

function TPlace.Deleted(aRow, aColumn: integer): boolean;
begin
  if fMap.fChange.Inserted then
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

procedure TPlace.Look(const aArea: TArea; var aFound: TArea);
begin
  if fWas.Overlaps(aArea) and ((aFound.Top = 0) or (fWas.Top < aFound.Top) or
    (fWas.Top = aFound.Top) and (fWas.Left < aFound.Left)) then
    aFound := fWas;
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

// under a shown header alone: Excel keeps a row there, deletes a table without one
function TTablePlace.KeepsFirst(const aChange: TSheetChange): boolean;
begin
  Result := aChange.ByRows and not aChange.Inserted and (fParts.DataTop > fParts.Top) and (fParts.DataTop <= fParts.DataBottom) and
    (aChange.First = fParts.DataTop) and (aChange.Last >= fParts.DataBottom);
  fEmptied := Result;
end;

procedure TTablePlace.Move(aMap: TSheetMap);
begin
  inherited;
  var change: TSheetChange := aMap.fChange;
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
  if (fJoined = TTablePart.tpTotals) and fMap.fChange.Inserted then
    Dec(Result.Bottom);
end;

function TTablePlace.GetAdded: TArea;
begin
  Result := fNow;
  var change: TSheetChange := fMap.fChange;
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
  var change: TSheetChange := fMap.fChange;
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
  if fTable.Grown and aMap.fChange.ByRows then // a totals row is as no line: no range takes it in
    fRule := TAreaRule.arFormat;
  inherited;
  if not fWide or fGone or aMap.fChange.ByRows or not fTable.fAtEdge then
    Exit;
  fNow.Left := fTable.fNow.Left;
  fNow.Right := fTable.fNow.Right;
end;

{ TPlaces }

constructor TPlaces.Create;
begin
  inherited Create;
  fItems := TObjectList<TPlace>.Create;
end;

destructor TPlaces.Destroy;
begin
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

procedure TPlaces.AddWithLines(aItem: integer; const aAddress: string; aRule: TAreaRule);
begin
  var next: integer := fItems.Count;
  Add(aItem, aAddress, aRule);
  if fItems.Count > next then
    fItems[next].fByLines := True;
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

procedure TPlaces.Refuse(const aWhy: string);
begin
  if fWhy = '' then
    fWhy := aWhy;
end;

procedure TPlaces.Before(aPlace: TPlace);
begin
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

{ TPlacesRun }

constructor TPlacesRun.Create(const aChange: TSheetChange);
begin
  inherited Create;
  fFeatures := TObjectList<TPlaces>.Create;
  fChange := aChange;
  fMap := TSheetMap.Create;
end;

destructor TPlacesRun.Destroy;
begin
  fMap.Free;
  fFeatures.Free;
  inherited;
end;

procedure TPlacesRun.Add(aPlaces: TPlaces);
begin
  fFeatures.Add(aPlaces);
  aPlaces.List;
end;

function TPlacesRun.Start: TSheetChange;
begin
  var keeps: boolean := False;
  for var feature: TPlaces in fFeatures do
    for var place: TPlace in feature.fItems do
      if place.KeepsFirst(fChange) then // TRAP: every place is asked, each remembers its answer
        keeps := True;
  if keeps then
  begin
    Inc(fChange.First);
    Dec(fChange.Count);
  end;
  fMap.Take(fChange);
  for var feature: TPlaces in fFeatures do
    for var place: TPlace in feature.fItems do
    begin
      place.Move(fMap);
      if place.Changed then
        feature.Before(place);
    end;
  Result := fChange;
end;

function TPlacesRun.Refusal: string;
begin
  Result := '';
  for var feature: TPlaces in fFeatures do
  begin
    if feature.fWhy <> '' then
      Exit(feature.fWhy);
    for var place: TPlace in feature.fItems do
    begin
      Result := feature.Refusal(place);
      if Result <> '' then
        Exit;
    end;
  end;
end;

procedure TPlacesRun.Apply;
begin
  var written: TList<TPlaces> := TList<TPlaces>.Create;
  try
    for var feature: TPlaces in fFeatures do
      if feature.Told then
        written.Add(feature);
    // from the last to the first, as the items: a table's part goes after its filter and its sort
    for var index: integer := written.Count - 1 downto 0 do
      written[index].Written;
  finally
    written.Free;
  end;
end;

end.
