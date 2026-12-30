unit ProRock.Calcite.Xlsx.RawText;

{ INTERNAL: use ProRock.Calcite; this unit may change in any release }

interface

uses System.SysUtils, ProRock.Xmlite, ProRock.Xmlite.Schema.Ooxml.Sml, ProRock.Calcite.Utility, ProRock.Calcite.Shift;

type
  // pkUnknown: what is not looked into - the row's objects answer
  TPeeked = (pkCell, pkEnd, pkUnknown);

  // a cell as its row's text tells it; Value points into that text
  TPeekCell = record
    Column: integer;
    Style: cardinal;
    Kind: TCellTypeST;
    Value: PChar;
    // -1: no v
    ValueSize: integer;
    // its f from after the name to its end, nil: none; FormulaIn looks into it
    Formula: PChar;
    FormulaSize: integer;
    function ValueText: string;
  end;

  // a cell's own formula; Text '': a shared one's, told by the group's first cell; Index: its si; Ref: the area it fills, '' none
  TPeekFormula = record
    Kind: TCellFormulaTypeST;
    Index: cardinal;
    Ref: string;
    Text: string;
    // Text as the row's text has it, nil: none
    Source: PChar;
    SourceSize: integer;
  end;

  // a row's formulas one after another, whatever its cells hold besides
  TFormulaPeek = record
  private
    fCursor, fFinish: PChar;
  public
    procedure Start(aText: PChar; aLength: integer);
    function Next(out aFormula: TPeekFormula): TPeeked;
  end;

  // a formula of the file (as FormulaIn gives it) as it is now
  TFormulaNow = function(const aText: string): string of object;

  // a row's text at once
  TRowShape = record
    // a waiting row's: as the text tells it
    Number: integer;
    // its first and last cell's columns, 0 without cells; a waiting row's: as they stand now
    First, Last: word;
    // the last one's as the text tells it
    FileLast: word;
    // False: it has none
    MayHoldFormula: boolean;
    // False: no array formula, no data table, no shared formula's first cell
    MayHoldArea: boolean;
    // True: the row is read and its formulas are plain ones that name no cell
    NoCell: boolean;
    // an ht or a customHeight
    Height: boolean;
    // column moves may have changed the row since: its cells are the text's as aColumns puts them
    function Moved(aColumns: TBandMap): boolean;
  end;

  // a row's cells one after another
  TRowPeek = record
  private
    fCursor, fFinish: PChar;
    // where the cell told last starts, or what ends the row; its r
    fCell, fName: PChar;
    fNameSize: integer;
    fColumn: integer;
  public
    // the row's number; 0: its start tag is not looked into
    function Start(aText: PChar; aLength: integer): cardinal;
    function Next(out aCell: TPeekCell): TPeeked;
  end;

  // where the last look at a row stopped: a cell further in the row is found from there
  TPeekPlace = record
  private
    fWalk: TRowPeek;
    fLast: TPeekCell;
    fBefore: integer;
    fState: TPeeked;
  public
    // the row's text, nil: no row kept
    Text: PChar;
    Index: integer;
    procedure Start(aText: PChar; aLength, aIndex: integer);
    // the walk has passed the column: Start again
    function Passed(aColumn: integer): boolean;
    // pkEnd: the row has no cell there
    function Find(aColumn: integer; out aCell: TPeekCell): TPeeked;
  end;

  // a sheet's columns after its column moves, and the style each gives its empty cells now
  TColumnMoves = record
    Bands: TBandMap;
    StyleOf: function(aColumn: integer): cardinal of object;
  end;

  // where the moves put a row's cells, told one after another from the left, and which added column has one
  TCellMoves = record
  private
    fColumns: TColumnMoves;
    fWalk: TBandWalk;
    fFormatted: boolean;
    fRowStyle, fStyle: cardinal;
  public
    // aFormatted: the row has a style of its own, aStyle
    procedure Start(const aColumns: TColumnMoves; aFormatted: boolean; aStyle: cardinal);
    // the column of the row's next cell now, 0: gone; aStyle: the cell's
    function Take(aColumn: integer; aStyle: cardinal): integer;
    // the next added column that has a cell as the one taken last, for its style is not shown there anyway; 0: no more
    function Added: integer;
    // the style an empty cell of the row shows in a column of aStyle
    function Shown(aStyle: cardinal): cardinal;
    // of the cell taken last
    property Style: cardinal read fStyle;
  end;

  // a row's cells as column moves put them, left to right: those of deleted columns left out, the added columns' in
  TMovedPeek = record
  private
    fWalk: TRowPeek;
    fMoves: TCellMoves;
  public
    // False: the row's start tag is not looked into
    function Start(aText: PChar; aLength: integer; const aColumns: TColumnMoves): boolean;
    // aCell.Column: where it stands now; aAdded: an added column's cell, its style only
    function Next(out aCell: TPeekCell; out aAdded: boolean): TPeeked;
    function Shown(aStyle: cardinal): cardinal;
  end;

// a row's text: every row and c has an r that reads, cells in column order; False too for what is not looked into
function RowNumbered(aText: PChar; aLength: integer; out aShape: TRowShape): boolean;
// a numbered row's text as row aNumber, its first aSize characters of aInto; False: it tells so already
function Renumbered(aText: PChar; aLength, aNumber: integer; var aInto: string; out aSize: integer): boolean;
// a row's text as aEntry (the number now) and aColumns tell it, aFit: an automatic ht left out; aDry: nothing put; False: not looked into
function Rewritten(aText: PChar; aLength: integer; const aEntry: TRowShape; const aColumns: TColumnMoves; aFit, aDry: boolean;
  var aInto: string; out aSize: integer): boolean;
// the style a row gives its empty cells, aFormatted False: none; False for what is not looked into
function RowStyle(aText: PChar; aLength: integer; out aFormatted: boolean; out aStyle: cardinal): boolean;
// the formula of a cell that has one; False for what is not looked into: a data table, a word that is not known
function FormulaIn(const aCell: TPeekCell; out aFormula: TPeekFormula): boolean;
// a row's text with its formulas as they are now; aDry: nothing put; False: none changed
function Reformulated(aText: PChar; aLength: integer; const aNow: TFormulaNow; aDry: boolean; var aInto: string;
  out aSize: integer): boolean;
// a shared string item's text: one t of plain characters, as the file holds it; False for what is not looked into
function SharedText(aText: PChar; aLength: integer; out aValue: string): boolean;

implementation

type
  TLooked = (loOther, loRow, loCell, loFormula);

function Named(const aAttribute: TXmlAttribute; aLetter: char): boolean;
begin
  Result := (aAttribute.NameSize = 1) and (aAttribute.Name^ = aLetter);
end;

// the reader takes a prefix of the class's own namespace for none
function Prefixed(const aAttribute: TXmlAttribute; aLetter: char): boolean;
begin
  Result := (aAttribute.NameSize >= 2) and (aAttribute.Name[aAttribute.NameSize - 1] = aLetter) and
    (aAttribute.Name[aAttribute.NameSize - 2] = ':');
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

function Spelled(aValue: PChar; aSize: integer; const aWord: string): boolean;
begin
  Result := (aSize = Length(aWord)) and Starts(aValue, aValue + aSize, aWord);
end;

// the name ends so: the attribute itself, or a longer or prefixed one
function EndsWith(const aAttribute: TXmlAttribute; const aWord: string): boolean;
begin
  Result := (aAttribute.NameSize >= Length(aWord)) and
    Spelled(aAttribute.Name + aAttribute.NameSize - Length(aWord), Length(aWord), aWord);
end;

// the reader's scan; False with aCursor nil also where no space stands before the attribute
function NextAttribute(var aCursor: PChar; aFinish: PChar; out aAttribute: TXmlAttribute): boolean;
begin
  Result := TReaderXmlite.NextAttribute(aCursor, aFinish, aAttribute);
  if Result and not aAttribute.Spaced then
  begin
    aCursor := nil;
    Result := False;
  end;
end;

// plain characters passed, to a tag, a reference or a line end: these are the reader's to turn into characters
procedure PassPlain(var aCursor: PChar; aFinish: PChar);
begin
  while (aCursor < aFinish) and (aCursor^ >= ' ') and (aCursor^ <> '<') and (aCursor^ <> '&') do
    Inc(aCursor);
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

// an index, as s and si hold it; False: not read here
function IndexIn(const aAttribute: TXmlAttribute; out aIndex: cardinal): boolean;
begin
  aIndex := NumberOf(aAttribute.Value, aAttribute.ValueSize, 9);
  Result := (aIndex > 0) or Spelled(aAttribute.Value, aAttribute.ValueSize, '0');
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
function AttributesNumbered(var aCursor: PChar; aFinish: PChar; aLooked: TLooked; out aNumber: integer;
  var aShape: TRowShape): boolean;
begin
  aNumber := 0;
  var numbered: boolean := aLooked in [loRow, loCell];
  var found: boolean := not numbered;
  var attribute: TXmlAttribute;
  while NextAttribute(aCursor, aFinish, attribute) do
  begin
    if (aLooked = loRow) and (attribute.NameSize >= 2) and (attribute.Name[attribute.NameSize - 2] = 'h') and
      (attribute.Name[attribute.NameSize - 1] = 't') then
      aShape.Height := True;
    // a shared formula's other cells tell t="shared" and no ref
    if (aLooked = loFormula) and (EndsWith(attribute, 'ref') or
      EndsWith(attribute, 't') and not Spelled(attribute.Value, attribute.ValueSize, 'shared')) then
      aShape.MayHoldArea := True;
    if not numbered or not (Named(attribute, 'r') or Prefixed(attribute, 'r')) then
      Continue;
    if Prefixed(attribute, 'r') then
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

function RowNumbered(aText: PChar; aLength: integer; out aShape: TRowShape): boolean;
begin
  Result := False;
  aShape := Default(TRowShape);
  aShape.MayHoldFormula := True; // not known when False
  var formula: boolean := False;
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
    begin
      looked := loFormula;
      formula := True;
    end
    else if (cursor - name = 6) and Starts(name, finish, 'extLst') then
      Exit; // what is in there may be named as a cell
    var number: integer;
    if not AttributesNumbered(cursor, finish, looked, number, aShape) then
      Exit;
    if looked = loRow then
      aShape.Number := number
    else if looked = loCell then
    begin
      if number <= aShape.Last then
        Exit;
      aShape.Last := number;
      if aShape.First = 0 then
        aShape.First := number;
    end;
  end;
  aShape.FileLast := aShape.Last;
  aShape.MayHoldFormula := formula;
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
  var attribute: TXmlAttribute;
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
    PassPlain(cursor, finish);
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
function CellAttributes(var aCursor: PChar; aFinish: PChar; var aCell: TPeekCell; out aName: PChar; out aNameSize: integer): boolean;
begin
  Result := False;
  aName := nil;
  aNameSize := 0;
  var attribute: TXmlAttribute;
  while NextAttribute(aCursor, aFinish, attribute) do
    if Named(attribute, 'r') then
    begin
      aCell.Column := ColumnIn(attribute.Value, attribute.ValueSize);
      aName := attribute.Value;
      aNameSize := attribute.ValueSize;
    end
    else if Named(attribute, 's') then
    begin
      if not IndexIn(attribute, aCell.Style) then
        Exit;
    end
    else if Named(attribute, 't') then
    begin
      if not KindOf(attribute.Value, attribute.ValueSize, aCell.Kind) then
        Exit;
    end
    else if Prefixed(attribute, 'r') or Prefixed(attribute, 's') or Prefixed(attribute, 't') then
      Exit;
  Result := aCursor <> nil;
end;

// a formula element passed, from after its name
function FormulaPassed(var aCursor: PChar; aFinish: PChar): boolean;
begin
  Result := False;
  var attribute: TXmlAttribute;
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
      PassPlain(aCursor, aFinish);
      aCell.ValueSize := aCursor - aCell.Value;
      if (aCell.ValueSize = 0) or not Starts(aCursor, aFinish, '</v>') then
        Exit;
      Inc(aCursor, 4);
    end
    else if Starts(aCursor, aFinish, '<f') and NameEnds(aCursor + 2, aFinish) then
    begin
      if aCell.Formula <> nil then
        Exit;
      Inc(aCursor, 2);
      aCell.Formula := aCursor;
      if not FormulaPassed(aCursor, aFinish) then
        Exit;
      aCell.FormulaSize := aCursor - aCell.Formula;
    end
    else
      Exit;
  end;
end;

function FormulaIn(const aCell: TPeekCell; out aFormula: TPeekFormula): boolean;
begin
  Result := False;
  aFormula.Kind := stcftNormal;
  aFormula.Index := 0;
  aFormula.Ref := '';
  aFormula.Text := '';
  aFormula.Source := nil;
  aFormula.SourceSize := 0;
  var cursor: PChar := aCell.Formula;
  var finish: PChar := cursor + aCell.FormulaSize;
  var attribute: TXmlAttribute;
  while NextAttribute(cursor, finish, attribute) do
    if Named(attribute, 't') then
    begin
      if Spelled(attribute.Value, attribute.ValueSize, 'shared') then
        aFormula.Kind := stcftShared
      else if Spelled(attribute.Value, attribute.ValueSize, 'array') then
        aFormula.Kind := stcftArray
      else
        Exit;
    end
    else if Spelled(attribute.Name, attribute.NameSize, 'si') then
    begin
      if not IndexIn(attribute, aFormula.Index) then
        Exit;
    end
    else if Spelled(attribute.Name, attribute.NameSize, 'ref') then
      SetString(aFormula.Ref, attribute.Value, attribute.ValueSize)
    else if Prefixed(attribute, 't') or EndsWith(attribute, ':si') or EndsWith(attribute, ':ref') then
      Exit;
  if cursor^ = '/' then
    Exit(True);
  Inc(cursor);
  Dec(finish, Length('</f>'));
  aFormula.Source := cursor;
  aFormula.SourceSize := finish - cursor;
  SetString(aFormula.Text, cursor, finish - cursor);
  if aFormula.Text.IndexOf('&') >= 0 then
  begin
    var escaped: string := aFormula.Text;
    if not TReaderXmlite.UnescapeText(escaped, aFormula.Text) then
      Exit;
  end;
  Result := True;
end;

function RowStyle(aText: PChar; aLength: integer; out aFormatted: boolean; out aStyle: cardinal): boolean;
begin
  Result := False;
  aFormatted := False;
  aStyle := 0;
  var cursor: PChar := aText;
  var finish: PChar := aText + aLength;
  while (cursor < finish) and not NameEnds(cursor, finish) do
    Inc(cursor);
  var attribute: TXmlAttribute;
  while NextAttribute(cursor, finish, attribute) do
    if Named(attribute, 's') then
    begin
      if not IndexIn(attribute, aStyle) then
        Exit;
    end
    else if EndsWith(attribute, 'customFormat') then
    begin
      aFormatted := Spelled(attribute.Value, attribute.ValueSize, '1') or Spelled(attribute.Value, attribute.ValueSize, 'true');
      if (attribute.NameSize > Length('customFormat')) or not aFormatted and
        not Spelled(attribute.Value, attribute.ValueSize, '0') and not Spelled(attribute.Value, attribute.ValueSize, 'false') then
        Exit;
    end
    else if Prefixed(attribute, 's') then
      Exit;
  Result := cursor <> nil;
end;

function Renumbered(aText: PChar; aLength, aNumber: integer; var aInto: string; out aSize: integer): boolean;
var
  size: integer;

  procedure Put(aFrom: PChar; aCount: integer);
  begin
    if size + aCount > Length(aInto) then
      SetLength(aInto, (size + aCount) * 2);
    Move(aFrom^, PChar(Pointer(aInto))[size], aCount * SizeOf(char));
    Inc(size, aCount);
  end;

begin
  Result := False;
  size := 0;
  var number: string := IntToStr(aNumber);
  var copied: PChar := aText;
  var cursor: PChar := aText;
  var finish: PChar := aText + aLength;
  while cursor < finish do
  begin
    Inc(cursor);
    if (cursor[-1] <> '<') or (cursor >= finish) or (cursor^ = '/') then
      Continue;
    var name: PChar := cursor;
    while (cursor < finish) and (cursor^ > ' ') and (cursor^ <> '/') and (cursor^ <> '>') do
    begin
      if cursor^ = ':' then
        name := cursor + 1;
      Inc(cursor);
    end;
    var row: boolean := (cursor - name = 3) and (name[0] = 'r') and (name[1] = 'o') and (name[2] = 'w');
    if not row and ((cursor - name <> 1) or (name^ <> 'c')) then
      Continue;
    var tag: PChar := cursor;
    var attribute: TXmlAttribute;
    while NextAttribute(tag, finish, attribute) do
    begin
      if not Named(attribute, 'r') then
        Continue;
      var value: PChar := attribute.Value;
      var valueEnd: PChar := value + attribute.ValueSize;
      if not row then // the column's letters stay
        while (value < valueEnd) and (value^ >= 'A') and (value^ <= 'Z') do
          Inc(value);
      if Spelled(value, valueEnd - value, number) then
        Continue;
      Put(copied, value - copied);
      Put(PChar(number), Length(number));
      copied := valueEnd;
      Result := True;
    end;
    if tag <> nil then
      cursor := tag;
  end;
  if Result then
    Put(copied, finish - copied);
  aSize := size;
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
  var attribute: TXmlAttribute;
  while NextAttribute(cursor, fFinish, attribute) do
    if Named(attribute, 'r') then
      number := NumberOf(attribute.Value, attribute.ValueSize, 7)
    else if Prefixed(attribute, 'r') then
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
  aCell.Formula := nil;
  aCell.FormulaSize := 0;
  var cursor: PChar := fCursor;
  if cursor = nil then
    Exit;
  fCursor := nil; // what is not looked into stays so
  while (cursor < fFinish) and (cursor^ <= ' ') do
    Inc(cursor);
  fCell := cursor;
  if (cursor >= fFinish) or Starts(cursor, fFinish, '</') then
  begin
    fCursor := fFinish;
    Exit(pkEnd);
  end;
  if not Starts(cursor, fFinish, '<c') or not NameEnds(cursor + 2, fFinish) then
    Exit;
  Inc(cursor, 2);
  // cells in the order of their columns, as the search among a row's objects takes them
  if not CellAttributes(cursor, fFinish, aCell, fName, fNameSize) or (aCell.Column <= fColumn) then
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

{ TRowShape }

// the last cell is right of a moved column, or an added one right after it got a cell
function TRowShape.Moved(aColumns: TBandMap): boolean;
begin
  Result := (FileLast > aColumns.Still) or (FileLast <> Last);
end;

{ TCellMoves }

procedure TCellMoves.Start(const aColumns: TColumnMoves; aFormatted: boolean; aStyle: cardinal);
begin
  fColumns := aColumns;
  fWalk.Start(aColumns.Bands);
  fFormatted := aFormatted;
  fRowStyle := aStyle;
end;

function TCellMoves.Take(aColumn: integer; aStyle: cardinal): integer;
begin
  fStyle := aStyle;
  Result := fWalk.Now(aColumn);
end;

function TCellMoves.Added: integer;
begin
  repeat
    Result := fWalk.Added;
  until (Result = 0) or (fStyle <> Shown(fColumns.StyleOf(Result)));
end;

function TCellMoves.Shown(aStyle: cardinal): cardinal;
begin
  if fFormatted then
    Result := fRowStyle
  else
    Result := aStyle;
end;

{ TMovedPeek }

function TMovedPeek.Start(aText: PChar; aLength: integer; const aColumns: TColumnMoves): boolean;
begin
  var formatted: boolean;
  var style: cardinal;
  Result := RowStyle(aText, aLength, formatted, style) and (fWalk.Start(aText, aLength) > 0);
  fMoves.Start(aColumns, formatted, style);
end;

function TMovedPeek.Shown(aStyle: cardinal): cardinal;
begin
  Result := fMoves.Shown(aStyle);
end;

function TMovedPeek.Next(out aCell: TPeekCell; out aAdded: boolean): TPeeked;
begin
  var column: integer := fMoves.Added;
  aAdded := column > 0;
  while column = 0 do
  begin
    Result := fWalk.Next(aCell);
    if Result <> pkCell then
      Exit;
    column := fMoves.Take(aCell.Column, aCell.Style);
    if column > 0 then
      Break;
    column := fMoves.Added; // a deleted column's cell gives its style on
    aAdded := column > 0;
  end;
  if aAdded then
  begin
    aCell := Default(TPeekCell);
    aCell.Style := fMoves.Style;
    aCell.Kind := stctN;
    aCell.ValueSize := -1;
  end;
  aCell.Column := column;
  Result := pkCell;
end;

type
  // a row's text put together anew; Dry: counted only
  TRewrite = record
    Into: PString;
    Size: integer;
    Dry: boolean;
    Number: string;
    procedure Put(aFrom: PChar; aCount: integer);
    procedure PutText(const aValue: string);
    // a cell's r in the row
    procedure PutName(aColumn: integer);
  end;

procedure TRewrite.Put(aFrom: PChar; aCount: integer);
begin
  if not Dry then
  begin
    if Size + aCount > Length(Into^) then
      SetLength(Into^, (Size + aCount) * 2);
    Move(aFrom^, PChar(Pointer(Into^))[Size], aCount * SizeOf(char));
  end;
  Inc(Size, aCount);
end;

procedure TRewrite.PutText(const aValue: string);
begin
  Put(PChar(aValue), Length(aValue));
end;

procedure TRewrite.PutName(aColumn: integer);
var
  letters: array [0 .. 2] of char;
begin
  var first: integer := 3;
  while (aColumn > 0) and (first > 0) do
  begin
    Dec(first);
    letters[first] := char(Ord('A') + (aColumn - 1) mod 26);
    aColumn := (aColumn - 1) div 26;
  end;
  Put(@letters[first], 3 - first);
  PutText(Number);
end;

// a row's start tag to before its end: r, spans and ht as Rewritten tells; aCursor from after the name to that end
function TagRewritten(aText: PChar; var aCursor: PChar; aFinish: PChar; const aEntry: TRowShape; aMoved, aFit: boolean;
  var aOut: TRewrite): boolean;
begin
  Result := False;
  var attribute: TXmlAttribute;
  var custom: boolean := False;
  var tag: PChar := aCursor;
  while NextAttribute(tag, aFinish, attribute) do
    if Spelled(attribute.Name, attribute.NameSize, 'customHeight') then
      custom := not Spelled(attribute.Value, attribute.ValueSize, '0') and not Spelled(attribute.Value, attribute.ValueSize, 'false')
    else if EndsWith(attribute, ':customHeight') or EndsWith(attribute, ':ht') or EndsWith(attribute, ':spans') then
      Exit;
  var copied: PChar := aText;
  var passed: PChar := aCursor;
  while NextAttribute(aCursor, aFinish, attribute) do
  begin
    var value: PChar := attribute.Value;
    var valueEnd: PChar := value + attribute.ValueSize;
    var spans: boolean := aMoved and Spelled(attribute.Name, attribute.NameSize, 'spans');
    if Named(attribute, 'r') or spans and (aEntry.First > 0) then
    begin
      aOut.Put(copied, value - copied);
      if spans then
        aOut.PutText(IntToStr(aEntry.First) + ':' + IntToStr(aEntry.Last))
      else
        aOut.PutText(aOut.Number);
      copied := valueEnd;
    end
    else if spans or aFit and not custom and Spelled(attribute.Name, attribute.NameSize, 'ht') then
    begin
      aOut.Put(copied, passed - copied);
      copied := valueEnd + 1;
    end;
    passed := valueEnd + 1;
  end;
  if aCursor = nil then
    Exit;
  aOut.Put(copied, aCursor - copied);
  Result := True;
end;

function Rewritten(aText: PChar; aLength: integer; const aEntry: TRowShape; const aColumns: TColumnMoves; aFit, aDry: boolean;
  var aInto: string; out aSize: integer): boolean;
begin
  Result := False;
  aSize := 0;
  var text: TRewrite;
  text.Into := @aInto;
  text.Size := 0;
  text.Dry := aDry;
  text.Number := IntToStr(aEntry.Number);
  var finish: PChar := aText + aLength;
  var walk: TMovedPeek;
  if not walk.Start(aText, aLength, aColumns) then
    Exit;
  var cursor: PChar := aText;
  while not NameEnds(cursor, finish) do
    Inc(cursor);
  if not TagRewritten(aText, cursor, finish, aEntry, aEntry.Moved(aColumns.Bands), aFit, text) then
    Exit;
  if cursor^ = '/' then
  begin
    text.Put(cursor, finish - cursor);
    aSize := text.Size;
    Exit(True);
  end;
  var copied: PChar := cursor + 1;
  text.Put(cursor, 1);
  var cell: TPeekCell;
  var added: boolean;
  var state: TPeeked := walk.Next(cell, added);
  while state = pkCell do
  begin
    if added then
    begin
      text.PutText('<c r="');
      text.PutName(cell.Column);
      text.PutText('" s="' + IntToStr(cell.Style) + '"/>');
    end
    else
    begin
      var start: PChar := walk.fWalk.fCell;
      // the space before it stays, not what stood before deleted cells
      while (start > copied) and (start[-1] <= ' ') do
        Dec(start);
      text.Put(start, walk.fWalk.fName - start);
      text.PutName(cell.Column);
      copied := walk.fWalk.fName + walk.fWalk.fNameSize;
      text.Put(copied, walk.fWalk.fCursor - copied);
      copied := walk.fWalk.fCursor;
    end;
    state := walk.Next(cell, added);
  end;
  if state <> pkEnd then
    Exit;
  var tail: PChar := walk.fWalk.fCell;
  while (tail > copied) and (tail[-1] <= ' ') do
    Dec(tail);
  text.Put(tail, finish - tail);
  aSize := text.Size;
  Result := True;
end;

{ TFormulaPeek }

procedure TFormulaPeek.Start(aText: PChar; aLength: integer);
begin
  fCursor := aText;
  fFinish := aText + aLength;
end;

function TFormulaPeek.Next(out aFormula: TPeekFormula): TPeeked;
begin
  while fCursor < fFinish do
  begin
    Inc(fCursor);
    if fCursor[-1] <> '<' then
      Continue;
    var name: PChar := fCursor;
    while (fCursor < fFinish) and (fCursor^ > ' ') and (fCursor^ <> '/') and (fCursor^ <> '>') do
      Inc(fCursor);
    if (fCursor = name) or (fCursor[-1] <> 'f') or (fCursor - name > 1) and (fCursor[-2] <> ':') then
      Continue;
    if fCursor - name > 1 then
      Exit(pkUnknown);
    var cell: TPeekCell;
    cell.Formula := fCursor;
    if not FormulaPassed(fCursor, fFinish) then
      Exit(pkUnknown);
    cell.FormulaSize := fCursor - cell.Formula;
    if not FormulaIn(cell, aFormula) then
      Exit(pkUnknown);
    Exit(pkCell);
  end;
  Result := pkEnd;
end;

function Reformulated(aText: PChar; aLength: integer; const aNow: TFormulaNow; aDry: boolean; var aInto: string;
  out aSize: integer): boolean;
begin
  Result := False;
  var text: TRewrite;
  text.Into := @aInto;
  text.Size := 0;
  text.Dry := aDry;
  var copied: PChar := aText;
  var walk: TFormulaPeek;
  walk.Start(aText, aLength);
  var formula: TPeekFormula;
  while walk.Next(formula) = pkCell do
  begin
    if formula.Source = nil then
      Continue;
    var now: string := aNow(formula.Text);
    if now = formula.Text then
      Continue;
    Result := True;
    if aDry then
      Break;
    text.Put(copied, formula.Source - copied);
    text.PutText(TWriterXmlite.EscapeText(now));
    copied := formula.Source + formula.SourceSize;
  end;
  if Result then
    text.Put(copied, aText + aLength - copied);
  aSize := text.Size;
end;

{ TPeekPlace }

procedure TPeekPlace.Start(aText: PChar; aLength, aIndex: integer);
begin
  Text := aText;
  Index := aIndex;
  fLast.Column := 0;
  fBefore := 0;
  if fWalk.Start(aText, aLength) = 0 then
    fState := pkUnknown
  else
    fState := pkCell;
end;

function TPeekPlace.Passed(aColumn: integer): boolean;
begin
  Result := (aColumn > 0) and (aColumn <= fBefore);
end;

function TPeekPlace.Find(aColumn: integer; out aCell: TPeekCell): TPeeked;
begin
  aCell := fLast;
  if aColumn <= 0 then
    Exit(pkEnd);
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
