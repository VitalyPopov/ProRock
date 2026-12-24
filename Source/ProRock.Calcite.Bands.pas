unit ProRock.Calcite.Bands;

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
    // the lines before it stand where they did, and so does every area that ends before it; MaxInt: nothing moved
    fStill: integer;
    // the band Now found last, looked at first: lines are mostly asked for in order; may be any after a change
    fNear: integer;
    procedure FindStill;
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
    // nothing moved
    procedure Clear;
    // aGrown: the areas that take the new lines in besides those around them; aFirst from 1 to the limit
    procedure Insert(aFirst, aCount: integer; const aGrown: TArray<TAreaBounds> = nil); overload;
    procedure Insert(aFirst, aCount: integer; const aGrown: TArray<TAreaBounds>; const aLook: TBandLook); overload;
    procedure Delete(aFirst, aCount: integer);
    // True: the change is after aLast, a line or an area that ends there stays as it is
    function Stands(aLast: integer): boolean; inline;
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
    // up to it every line stands where it did, new ones may stand right after it; MaxInt: nothing moved
    property Still: integer read fStill;
  end;

  // the file's lines asked one after another, from the first: as TBandMap.Now, no search for each
  TBandWalk = record
  private
    fMap: TBandMap;
    fIndex, fFile, fAdded, fTaken: integer;
  public
    procedure Start(aMap: TBandMap);
    // where it stands now, 0: gone
    function Now(aFile: integer): integer;
    // the next of the new lines whose Source is the one asked last, gone or not; 0: no more
    function Added: integer;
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
    // an insert: the part they join; a delete: tpTotals - the totals row is hidden, its labels stay
    Joins: TTablePart;
    // whose own operation it is, Right 0: the sheet's
    Table: TJoinedPart;
    class function Insert(aByRows: boolean; aFirst, aCount: integer): TSheetChange; static;
    class function Delete(aByRows: boolean; aFirst, aCount: integer): TSheetChange; static;
    // the last row or column of it
    function Last: integer;
    // rows or columns added (> 0) or taken (< 0)
    function Delta: integer;
    // the sheet's last row or column
    function Limit: integer;
    // new lines at the first line of the body they join: as the one after them in the table's lines
    function LeadsBody: boolean;
    // the part of the table over aArea that it joins, tpNone when it joins another or none
    function PartOf(const aArea: TArea): TTablePart;
    // a table's own, and aArea is not wholly in its columns (rows, when columns change)
    function Aside(const aArea: TArea): boolean;
    // lines of aFirst..aLast deleted, or new ones between them
    function Cuts(aFirst, aLast: integer): boolean;
    // a table's own delete: what goes with the whole lines but is not the table's must not be lost
    function Guards: boolean;
    // all of aArea goes so, no cell of it the table's
    function Loses(const aArea: TArea): boolean;
  end;

  // a sheet's rows and columns: every address in the file as it is now
  TSheetMap = class
  private
    fRows, fColumns: TBandMap;
    fChange: TSheetChange;
    fJoined: TArray<TJoinedPart>;
    // the areas that grow with the part: in its columns, over all its data rows and nothing beyond it
    function GrownWith(const aPart: TJoinedPart): TAreaSet;
    function LookOf(const aChange: TSheetChange): TBandLook;
    function GrownWithAll(const aParts: TArray<TJoinedPart>): TArray<TAreaBounds>;
  public
    constructor Create;
    destructor Destroy; override;
    // nothing moved
    procedure Clear;
    // aJoined: the tables whose body the new rows join (none for columns)
    procedure Insert(aByRows: boolean; aFirst, aCount: integer; const aJoined: TArray<TJoinedPart> = nil);
    procedure Delete(aByRows: boolean; aFirst, aCount: integer);
    // one change; aJoined: the tables whose body its new rows join, by what the formulas grow
    procedure Take(const aChange: TSheetChange; const aJoined: TArray<TJoinedPart> = nil);
    // the change aOther took last, after those taken here
    procedure TakeFrom(aOther: TSheetMap);
    // an area in the file's numbers as it stands now, False: nothing of it is left
    function Moved(var aArea: TArea; aRule: TAreaRule): boolean;
    // the last one taken
    property Change: TSheetChange read fChange;
    property Rows: TBandMap read fRows;
    property Columns: TBandMap read fColumns;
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
  Clear;
end;

procedure TBandMap.Clear;
begin
  fBands.Clear;
  var every: TBand := Default(TBand);
  every.First := 1;
  every.Count := fLimit;
  every.FileFirst := 1;
  fBands.Add(every);
  FindStill;
end;

procedure TBandMap.FindStill;
begin
  fStill := 0;
  if (fBands.Count = 0) or (fBands.List[0].FileFirst <> 1) then
    Exit;
  fStill := fBands.List[0].Count;
  if fStill = fLimit then
    fStill := MaxInt;
end;

function TBandMap.Stands(aLast: integer): boolean;
begin
  Result := aLast < fStill;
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
  FindStill;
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
  FindStill;
end;

function TBandMap.Now(aFile: integer): integer;
begin
  Result := 0;
  var start: integer; // no copy of the band: asked for each reference of a formula
  if fNear < fBands.Count then
  begin
    start := fBands.List[fNear].FileFirst;
    if (start > 0) and (start <= aFile) and (aFile - start < fBands.List[fNear].Count) then
      Exit(fBands.List[fNear].First + aFile - start);
  end;
  // the new lines right after a deleted line have its number as their Above
  for var index: integer := IndexOfFile(aFile) to fBands.Count - 1 do
  begin
    start := fBands.List[index].FileFirst;
    if start = 0 then
      Continue;
    fNear := index;
    if start <= aFile then
      Result := fBands.List[index].First + aFile - start;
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
  if Stands(aLast) then
    Exit(True);
  Result := False;
  if fBands.Count = 0 then
    Exit;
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

{ TBandWalk }

procedure TBandWalk.Start(aMap: TBandMap);
begin
  fMap := aMap;
  fIndex := 0;
  fFile := 0;
end;

function TBandWalk.Now(aFile: integer): integer;
begin
  Result := 0;
  while (fIndex < fMap.fBands.Count) and (fMap.fBands.List[fIndex].LastAbove < aFile) do
    Inc(fIndex);
  fFile := aFile;
  fAdded := fIndex;
  fTaken := 0;
  if fIndex = fMap.fBands.Count then
    Exit;
  var start: integer := fMap.fBands.List[fIndex].FileFirst;
  if start = 0 then // the line is gone, the new ones after it are not
    Exit;
  Inc(fAdded);
  if start <= aFile then
    Result := fMap.fBands.List[fIndex].First + aFile - start;
end;

function TBandWalk.Added: integer;
begin
  Result := 0;
  if fFile = 0 then
    Exit;
  while (fAdded < fMap.fBands.Count) and (fMap.fBands.List[fAdded].FileFirst = 0) and (fMap.fBands.List[fAdded].Above = fFile) do
  begin
    if fTaken < fMap.fBands.List[fAdded].Count then
    begin
      Result := fMap.fBands.List[fAdded].First + fTaken;
      Inc(fTaken);
      Exit;
    end;
    Inc(fAdded);
    fTaken := 0;
  end;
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

procedure TSheetMap.Clear;
begin
  fRows.Clear;
  fColumns.Clear;
  fChange := Default(TSheetChange);
  fJoined := nil;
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

function TSheetMap.GrownWithAll(const aParts: TArray<TJoinedPart>): TArray<TAreaBounds>;
begin
  var grown: TAreaSet;
  grown.Items := nil;
  for var part: TJoinedPart in aParts do
    grown.AddAll(GrownWith(part));
  Result := grown.Items;
end;

procedure TSheetMap.Insert(aByRows: boolean; aFirst, aCount: integer; const aJoined: TArray<TJoinedPart>);
begin
  if aByRows then
    fRows.Insert(aFirst, aCount, GrownWithAll(aJoined))
  else
    fColumns.Insert(aFirst, aCount);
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

procedure TSheetMap.Take(const aChange: TSheetChange; const aJoined: TArray<TJoinedPart>);
begin
  fChange := aChange;
  fJoined := aJoined;
  if not aChange.Inserted then
    Delete(aChange.ByRows, aChange.First, aChange.Count)
  else if aChange.ByRows then
    fRows.Insert(aChange.First, aChange.Count, GrownWithAll(aJoined), LookOf(aChange))
  else
    fColumns.Insert(aChange.First, aChange.Count, nil, LookOf(aChange));
end;

procedure TSheetMap.TakeFrom(aOther: TSheetMap);
begin
  Take(aOther.fChange, aOther.fJoined);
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

function TSheetChange.Delta: integer;
begin
  Result := IfThen(Inserted, Count, -Count);
end;

function TSheetChange.Limit: integer;
begin
  Result := IfThen(ByRows, TUtility.cMaxRow, TUtility.cMaxColumn);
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

function TSheetChange.Aside(const aArea: TArea): boolean;
begin
  if Table.Right = 0 then
    Result := False
  else if ByRows then
    Result := (aArea.Left < Table.Left) or (aArea.Right > Table.Right)
  else
    Result := (aArea.Top < Table.Top) or (aArea.Bottom > Table.Bottom);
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

function TSheetChange.Guards: boolean;
begin
  Result := not Inserted and (Count > 0) and (Table.Right > 0);
end;

function TSheetChange.Loses(const aArea: TArea): boolean;
begin
  if ByRows then
    Result := (aArea.Top >= First) and (aArea.Bottom <= Last) and ((aArea.Right < Table.Left) or (aArea.Left > Table.Right))
  else
    Result := (aArea.Left >= First) and (aArea.Right <= Last) and ((aArea.Bottom < Table.Top) or (aArea.Top > Table.Bottom));
  Result := Result and Guards;
end;

end.
