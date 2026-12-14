unit ProRock.Calcite.XlsxPeek;

// a worksheet row's text looked at without its objects: its number, its cells; a shared string's text (internal)

interface

uses System.SysUtils, ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Calcite.Utility;

type
  // a cell as its row's text tells it; Value points into that text
  TPeekCell = record
    Column: integer;
    Style: cardinal;
    Kind: TCellTypeST;
    Value: PChar;
    // -1: no v
    ValueSize: integer;
    Formula: boolean;
    function ValueText: string;
  end;

  // pkUnknown: what is not looked into - the row's objects answer
  TPeeked = (pkCell, pkEnd, pkUnknown);

  // a row's cells one after another
  TRowPeek = record
  private
    fCursor, fFinish: PChar;
    fColumn: integer;
  public
    // the row's number; 0: its start tag is not looked into
    function Start(aText: PChar; aLength: integer): cardinal;
    function Next(out aCell: TPeekCell): TPeeked;
  end;

  // where the last look at a row stopped: a cell further in the row is found from there
  TPeekPlace = record
  private
    fSize: integer;
    fWalk: TRowPeek;
    fLast: TPeekCell;
    fBefore: integer;
    fState: TPeeked;
  public
    // the row's text, nil: no row kept
    Text: PChar;
    Index: integer;
    Row: cardinal;
    procedure Start(aText: PChar; aLength, aIndex: integer);
    // pkEnd: the row has no cell there
    function Find(aColumn: integer; out aCell: TPeekCell): TPeeked;
  end;

// a row's text: every row and c has an r that reads, cells in column order; False too for what is not looked into
function RowNumbered(aText: PChar; aLength: integer; out aFormula: boolean): boolean;
// a shared string item's text: one t of plain characters, as the file holds it; False for what is not looked into
function SharedText(aText: PChar; aLength: integer; out aValue: string): boolean;

implementation

type
  TLooked = (loOther, loRow, loCell);

  TAttribute = record
    Name, Value: PChar;
    NameSize, ValueSize: integer;
    function Named(aLetter: char): boolean;
    // the reader takes a prefixed attribute for a plain one
    function Prefixed(aLetter: char): boolean;
  end;

function TAttribute.Named(aLetter: char): boolean;
begin
  Result := (NameSize = 1) and (Name^ = aLetter);
end;

function TAttribute.Prefixed(aLetter: char): boolean;
begin
  Result := (NameSize >= 2) and (Name[NameSize - 1] = aLetter) and (Name[NameSize - 2] = ':');
end;

function Starts(aCursor, aFinish: PChar; const aWord: string): boolean;
begin
  Result := (aFinish - aCursor >= Length(aWord)) and CompareMem(aCursor, PChar(aWord), Length(aWord) * SizeOf(char));
end;

// a start tag's name is over
function NameEnds(aCursor, aFinish: PChar): boolean;
begin
  Result := (aCursor < aFinish) and ((aCursor^ <= ' ') or (aCursor^ = '/') or (aCursor^ = '>'));
end;

// a start tag's next attribute; False at the tag's / or > (aCursor on it), and where the tag does not read (aCursor nil)
function NextAttribute(var aCursor: PChar; aFinish: PChar; out aAttribute: TAttribute): boolean;
begin
  Result := False;
  var cursor: PChar := aCursor;
  aCursor := nil;
  var spaced: boolean := (cursor < aFinish) and (cursor^ <= ' ');
  while (cursor < aFinish) and (cursor^ <= ' ') do
    Inc(cursor);
  if cursor >= aFinish then
    Exit;
  if (cursor^ = '/') or (cursor^ = '>') then
  begin
    aCursor := cursor;
    Exit;
  end;
  if not spaced then
    Exit;
  aAttribute.Name := cursor;
  while (cursor < aFinish) and (cursor^ > ' ') and (cursor^ <> '=') and (cursor^ <> '>') do
    Inc(cursor);
  aAttribute.NameSize := cursor - aAttribute.Name;
  while (cursor < aFinish) and (cursor^ <= ' ') do
    Inc(cursor);
  if (cursor >= aFinish) or (cursor^ <> '=') then
    Exit;
  Inc(cursor);
  while (cursor < aFinish) and (cursor^ <= ' ') do
    Inc(cursor);
  if (cursor >= aFinish) or ((cursor^ <> '"') and (cursor^ <> '''')) then
    Exit;
  var quote: char := cursor^;
  Inc(cursor);
  aAttribute.Value := cursor;
  while (cursor < aFinish) and (cursor^ <> quote) do
    Inc(cursor);
  if cursor >= aFinish then
    Exit;
  aAttribute.ValueSize := cursor - aAttribute.Value;
  aCursor := cursor + 1;
  Result := True;
end;

// digits only, the first one not 0, at most aDigits of them; 0 otherwise
function NumberOf(aValue: PChar; aSize, aDigits: integer): cardinal;
begin
  Result := 0;
  if (aSize = 0) or (aSize > aDigits) or (aValue^ = '0') then
    Exit;
  for var i: integer := 0 to aSize - 1 do
  begin
    if (aValue[i] < '0') or (aValue[i] > '9') then
      Exit(0);
    Result := Result * 10 + cardinal(Ord(aValue[i]) - Ord('0'));
  end;
end;

// a cell's r as TUtility.ColumnOf takes it, capital letters and a digit after them only; 0 otherwise
function ColumnIn(aValue: PChar; aSize: integer): integer;
begin
  Result := 0;
  var i: integer := 0;
  while (i < aSize) and (aValue[i] >= 'A') and (aValue[i] <= 'Z') and (Result <= TUtility.cMaxColumn) do
  begin
    Result := Result * 26 + Ord(aValue[i]) - Ord('A') + 1;
    Inc(i);
  end;
  if (Result > TUtility.cMaxColumn) or (i >= aSize) or (aValue[i] < '0') or (aValue[i] > '9') then
    Result := 0;
end;

// a start tag's attributes, to its >; False: not read here, or a row's or a cell's r missing; aNumber: that r's number
function AttributesNumbered(var aCursor: PChar; aFinish: PChar; aLooked: TLooked; out aNumber: integer): boolean;
begin
  aNumber := 0;
  var found: boolean := aLooked = loOther;
  var attribute: TAttribute;
  while NextAttribute(aCursor, aFinish, attribute) do
  begin
    if (aLooked = loOther) or not (attribute.Named('r') or attribute.Prefixed('r')) then
      Continue;
    if attribute.Prefixed('r') then
      Exit(False);
    if aLooked = loRow then
      aNumber := NumberOf(attribute.Value, attribute.ValueSize, 7)
    else
      aNumber := ColumnIn(attribute.Value, attribute.ValueSize);
    found := aNumber > 0;
    if not found then
      Exit(False);
  end;
  if aCursor = nil then
    Exit(False);
  if aCursor^ = '/' then
    Inc(aCursor);
  Result := found and (aCursor < aFinish) and (aCursor^ = '>');
end;

function RowNumbered(aText: PChar; aLength: integer; out aFormula: boolean): boolean;
begin
  Result := False;
  aFormula := True; // not known when False
  var formula: boolean := False;
  var column: integer := 0;
  var cursor: PChar := aText;
  var finish: PChar := aText + aLength;
  while cursor < finish do
  begin
    if cursor^ <> '<' then
    begin
      Inc(cursor);
      Continue;
    end;
    Inc(cursor);
    if (cursor >= finish) or (cursor^ = '!') or (cursor^ = '?') then
      Exit;
    if cursor^ = '/' then
      Continue; // an end tag: no < before its >
    var name: PChar := cursor;
    while (cursor < finish) and (cursor^ > ' ') and (cursor^ <> '/') and (cursor^ <> '>') do
    begin
      if cursor^ = ':' then
        name := cursor + 1;
      Inc(cursor);
    end;
    var looked: TLooked := loOther;
    if (cursor - name = 3) and (name[0] = 'r') and (name[1] = 'o') and (name[2] = 'w') then
      looked := loRow
    else if (cursor - name = 1) and (name^ = 'c') then
      looked := loCell
    else if (cursor - name = 1) and (name^ = 'f') then
      formula := True;
    var number: integer;
    if not AttributesNumbered(cursor, finish, looked, number) then
      Exit;
    if looked = loCell then
    begin
      if number <= column then
        Exit;
      column := number;
    end;
  end;
  aFormula := formula;
  Result := True;
end;

function SharedText(aText: PChar; aLength: integer; out aValue: string): boolean;
begin
  Result := False;
  aValue := '';
  var cursor: PChar := aText;
  var finish: PChar := aText + aLength;
  if not Starts(cursor, finish, '<si>') then
    Exit;
  Inc(cursor, 4);
  while (cursor < finish) and (cursor^ <= ' ') do
    Inc(cursor);
  if not Starts(cursor, finish, '<t') or not NameEnds(cursor + 2, finish) then
    Exit;
  Inc(cursor, 2);
  var attribute: TAttribute;
  while NextAttribute(cursor, finish, attribute) do
    if (attribute.NameSize <> 9) or not Starts(attribute.Name, finish, 'xml:space') then
      Exit;
  if cursor = nil then
    Exit;
  if cursor^ = '/' then
  begin
    if not Starts(cursor, finish, '/>') then
      Exit;
    Inc(cursor, 2);
  end
  else
  begin
    Inc(cursor);
    var value: PChar := cursor;
    // a reference or a line end is the reader's to turn into characters
    while (cursor < finish) and (cursor^ >= ' ') and (cursor^ <> '<') and (cursor^ <> '&') do
      Inc(cursor);
    if not Starts(cursor, finish, '</t>') then
      Exit;
    SetString(aValue, value, cursor - value);
    Inc(cursor, 4);
  end;
  while (cursor < finish) and (cursor^ <= ' ') do
    Inc(cursor);
  Result := Starts(cursor, finish, '</si>') and (cursor + 5 = finish);
  if not Result then
    aValue := '';
end;

{ TPeekCell }

function TPeekCell.ValueText: string;
begin
  if ValueSize > 0 then
    SetString(Result, Value, ValueSize)
  else
    Result := '';
end;

// t as the reader takes it; False: an inline string, or a word that is not known
function KindOf(aWord: PChar; aSize: integer; out aKind: TCellTypeST): boolean;
begin
  Result := True;
  if (aSize = 3) and Starts(aWord, aWord + 3, 'str') then
    aKind := stctStr
  else if aSize <> 1 then
    Result := False
  else
    case aWord^ of
      's': aKind := stctS;
      'n': aKind := stctN;
      'b': aKind := stctB;
      'e': aKind := stctE;
    else
      Result := False;
    end;
end;

// a cell's r, s and t; False: one that does not read here, or the tag
function CellAttributes(var aCursor: PChar; aFinish: PChar; var aCell: TPeekCell): boolean;
begin
  Result := False;
  var attribute: TAttribute;
  while NextAttribute(aCursor, aFinish, attribute) do
    if attribute.Named('r') then
      aCell.Column := ColumnIn(attribute.Value, attribute.ValueSize)
    else if attribute.Named('s') then
    begin
      aCell.Style := NumberOf(attribute.Value, attribute.ValueSize, 9);
      if (aCell.Style = 0) and not ((attribute.ValueSize = 1) and (attribute.Value^ = '0')) then
        Exit;
    end
    else if attribute.Named('t') then
    begin
      if not KindOf(attribute.Value, attribute.ValueSize, aCell.Kind) then
        Exit;
    end
    else if attribute.Prefixed('r') or attribute.Prefixed('s') or attribute.Prefixed('t') then
      Exit;
  Result := aCursor <> nil;
end;

// a formula element passed, from after its name
function FormulaPassed(var aCursor: PChar; aFinish: PChar): boolean;
begin
  Result := False;
  var attribute: TAttribute;
  while NextAttribute(aCursor, aFinish, attribute) do
    ;
  if aCursor = nil then
    Exit;
  if aCursor^ = '/' then
  begin
    Result := Starts(aCursor, aFinish, '/>');
    Inc(aCursor, 2);
    Exit;
  end;
  while (aCursor < aFinish) and (aCursor^ <> '<') do
    Inc(aCursor);
  Result := Starts(aCursor, aFinish, '</f>');
  Inc(aCursor, 4);
end;

// a cell's children, to after its end tag: one v of plain characters, one f; False for anything else
function CellContent(var aCursor: PChar; aFinish: PChar; var aCell: TPeekCell): boolean;
begin
  Result := False;
  while True do
  begin
    while (aCursor < aFinish) and (aCursor^ <= ' ') do
      Inc(aCursor);
    if Starts(aCursor, aFinish, '</c>') then
    begin
      Inc(aCursor, 4);
      Exit(True);
    end;
    if Starts(aCursor, aFinish, '<v>') then
    begin
      if aCell.ValueSize >= 0 then
        Exit;
      Inc(aCursor, 3);
      aCell.Value := aCursor;
      // a reference or a line end is the reader's to turn into characters
      while (aCursor < aFinish) and (aCursor^ >= ' ') and (aCursor^ <> '<') and (aCursor^ <> '&') do
        Inc(aCursor);
      aCell.ValueSize := aCursor - aCell.Value;
      if (aCell.ValueSize = 0) or not Starts(aCursor, aFinish, '</v>') then
        Exit;
      Inc(aCursor, 4);
    end
    else if Starts(aCursor, aFinish, '<f') and NameEnds(aCursor + 2, aFinish) then
    begin
      if aCell.Formula then
        Exit;
      aCell.Formula := True;
      Inc(aCursor, 2);
      if not FormulaPassed(aCursor, aFinish) then
        Exit;
    end
    else
      Exit;
  end;
end;

{ TRowPeek }

function TRowPeek.Start(aText: PChar; aLength: integer): cardinal;
begin
  Result := 0;
  fColumn := 0;
  fFinish := aText + aLength;
  fCursor := nil;
  var cursor: PChar := aText;
  if (cursor >= fFinish) or (cursor^ <> '<') then
    Exit;
  while not NameEnds(cursor, fFinish) do
  begin
    if cursor >= fFinish then
      Exit;
    Inc(cursor);
  end;
  var number: cardinal := 0;
  var attribute: TAttribute;
  while NextAttribute(cursor, fFinish, attribute) do
    if attribute.Named('r') then
      number := NumberOf(attribute.Value, attribute.ValueSize, 7)
    else if attribute.Prefixed('r') then
      Exit;
  if (cursor = nil) or (number = 0) then
    Exit;
  if cursor^ = '/' then
    fCursor := fFinish
  else
    fCursor := cursor + 1;
  Result := number;
end;

function TRowPeek.Next(out aCell: TPeekCell): TPeeked;
begin
  Result := pkUnknown;
  aCell.Column := 0;
  aCell.Style := 0;
  aCell.Kind := stctN;
  aCell.Value := nil;
  aCell.ValueSize := -1;
  aCell.Formula := False;
  var cursor: PChar := fCursor;
  if cursor = nil then
    Exit;
  fCursor := nil; // what is not looked into stays so
  while (cursor < fFinish) and (cursor^ <= ' ') do
    Inc(cursor);
  if (cursor >= fFinish) or Starts(cursor, fFinish, '</') then
  begin
    fCursor := fFinish;
    Exit(pkEnd);
  end;
  if not Starts(cursor, fFinish, '<c') or not NameEnds(cursor + 2, fFinish) then
    Exit;
  Inc(cursor, 2);
  // cells in the order of their columns, as the search among a row's objects takes them
  if not CellAttributes(cursor, fFinish, aCell) or (aCell.Column <= fColumn) then
    Exit;
  if cursor^ = '/' then
  begin
    if not Starts(cursor, fFinish, '/>') then
      Exit;
    Inc(cursor, 2);
  end
  else
  begin
    Inc(cursor);
    if not CellContent(cursor, fFinish, aCell) then
      Exit;
  end;
  fColumn := aCell.Column;
  fCursor := cursor;
  Result := pkCell;
end;

{ TPeekPlace }

procedure TPeekPlace.Start(aText: PChar; aLength, aIndex: integer);
begin
  Text := aText;
  fSize := aLength;
  Index := aIndex;
  Row := fWalk.Start(aText, aLength);
  fLast.Column := 0;
  fBefore := 0;
  if Row = 0 then
    fState := pkUnknown
  else
    fState := pkCell;
end;

function TPeekPlace.Find(aColumn: integer; out aCell: TPeekCell): TPeeked;
begin
  aCell := fLast;
  if aColumn <= 0 then
    Exit(pkEnd);
  // behind what the walk has passed: from the row's start again
  if (fState <> pkUnknown) and (aColumn <= fBefore) then
    Start(Text, fSize, Index);
  while (fState = pkCell) and (fLast.Column < aColumn) do
  begin
    fBefore := fLast.Column;
    fState := fWalk.Next(fLast);
    if fState = pkEnd then
      fLast.Column := MaxInt;
  end;
  aCell := fLast;
  if fState = pkUnknown then
    Result := pkUnknown
  else if fLast.Column = aColumn then
    Result := pkCell
  else
    Result := pkEnd;
end;

end.
