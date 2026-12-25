---
icon: lucide/sheet
---

# Excel (Calcite)

Calcite reads, writes and changes Excel workbooks (.xlsx) in plain Delphi: no Excel installed, no COM, no generator. It
speaks Excel's own language - `Range`, `Cells`, `Value`, `Formula`, `NumberFormat`, `Rows`, `Columns`, `Insert`, `Delete` -
and when you change a workbook, everything you did not change is saved as it was.

```pascal
uses ProRock.Calcite;

// a new workbook, as Excel's: Sheet1 and nothing in it
var workbook := TWorkbook.Create;
try
  workbook.Worksheets[1]['A1'].Value := 'Hello, Excel';
  // Open and Save answer False and say why; they do not raise
  if not workbook.SaveAs('hello.xlsx') then
    ShowMessage(workbook.Error);
finally
  workbook.Free;
end;
```

Nothing to create first: no rows, columns or cells. Write to any cell and Calcite makes what it needs on the fly; read an
empty one and you get `Empty`, with nothing added to the file.

!!! warning "Numbered from 1, the row first - as Excel's `Cells(row, column)`"
    - `sheet.Cells[1, 1]` is A1: rows, columns and sheets count from 1
    - `Cells[row, column]`, also `Cells[5, 'B']` as Excel's `Cells(5, "B")` - not the column first as in a `TStringGrid`
    - or an address, as Excel writes it: `sheet['B5']`, `sheet['A1:C10']`

Every example below is one button of the sample [ProRock.Calcite.Basics](https://github.com/VitalyPopov/ProRock/tree/main/Samples/ProRock.Calcite.Basics):
click it, see the sheet it wrote, read its handler. In the examples `sheet` is a `TWorksheet` -
`workbook.Worksheets[1]`, `workbook.Worksheets['Prices']` or `workbook.Worksheets.Find('Prices')` - `Log` is your own
output (a memo, `Writeln`) and `fFolder` the sample's folder.

## Files

??? example "Create a workbook and save it"
    ```pascal
    var workbook := TWorkbook.Create;
    try
      var sheet := workbook.Worksheets[1];
      sheet.Name := 'Prices';
      sheet['A1'].Value := 'Item';
      sheet['B1'].Value := 'Price';
      sheet['A2'].Value := 'Coffee';
      sheet['B2'].Value := 2.5;
      sheet['A3'].Value := 'Tea';
      sheet['B3'].Value := 1.8;
      if workbook.SaveAs(fFolder + 'Prices.xlsx') then
        Log('Saved ' + workbook.FileName)
      else
        Log(workbook.Error);
    finally
      workbook.Free;
    end;
    ```

??? example "Open a workbook and read it"
    `UsedRange` is Excel's: from the first cell to the last one the sheet has. Reading never changes the file.

    ```pascal
    var workbook := TWorkbook.Create;
    try
      if not workbook.Open(fFolder + 'Prices.xlsx') then
      begin
        Log(workbook.Error); // the file is not there: Create and save first
        Exit;
      end;
      var sheet := workbook.Worksheets['Prices'];
      for var row := 2 to sheet.UsedRange.LastRow do
        Log(sheet.Cells[row, 'A'].AsString + ': ' +
          FloatToStr(sheet.Cells[row, 'B'].AsFloat));
    finally
      workbook.Free;
    end;
    ```

??? example "Open, change, save"
    Only what you change is written again: every other part of the file - charts, pictures, macros, what Calcite does not
    know - is saved as the same bytes.

    ```pascal
    var workbook := TWorkbook.Create;
    try
      if not workbook.Open(fFolder + 'Prices.xlsx') then
      begin
        Log(workbook.Error);
        Exit;
      end;
      var sheet := workbook.Worksheets[1];
      // what is not changed is saved as it was
      sheet['B2'].Value := sheet['B2'].AsFloat + 0.1;
      if workbook.Save then
        Log('Coffee costs ' + FloatToStr(sheet['B2'].AsFloat) + ' now')
      else
        Log(workbook.Error);
    finally
      workbook.Free;
    end;
    ```

??? example "Title, author and dates (File > Info)"
    `Save` sets `Modified` when anything changed, as Excel does. The dates are in UTC.

    ```pascal
    var workbook := TWorkbook.Create;
    try
      if not workbook.Open(fFolder + 'Prices.xlsx') then
      begin
        Log(workbook.Error);
        Exit;
      end;
      workbook.Properties.Title := 'Price list';
      workbook.Properties.Creator := 'The ProRock sample';
      if workbook.Save then
        Log('Title: ' + workbook.Properties.Title + ', modified ' +
          DateTimeToStr(workbook.Properties.Modified) + ' UTC')
      else
        Log(workbook.Error);
    finally
      workbook.Free;
    end;
    ```

## Values

??? example "Text, numbers, dates, booleans"
    `Value` stores what it is given: text stays text (`'00123'` is no number, `'=A1'` no formula). A date into a cell
    without a date format gets Excel's short date, which Excel shows in the user's own form (31.12.2026, 12/31/2026);
    `workbook.DateFormat := 'dd.mm.yyyy'` fixes one for everyone.

    ```pascal
    sheet['A1'].Value := 'Text';
    sheet['B1'].Value := 'Calcite';
    sheet['A2'].Value := 'Number';
    sheet['B2'].Value := 1250.5;
    sheet['A3'].Value := 'Date';
    sheet['B3'].Value := Date; // a date gets a date format, as in Excel
    sheet['A4'].Value := 'Date and time';
    sheet['B4'].Value := Now;
    sheet['A5'].Value := 'Boolean';
    sheet['B5'].Value := True;
    sheet['A6'].Value := 'Text, not a number';
    sheet['B6'].Value := '00123'; // text stays text
    ```

??? example "Read values"
    `AsString`, `AsFloat`, `AsInteger`, `AsDateTime`, `AsBoolean` read the first cell; `AsString` gives a number as
    invariant text (1250.5) and a date as ISO 8601. A text or an error (#N/A) read as a number is 0, and `Issues` names
    the cell. `ValueType` tells a date from a number, as Excel keeps both as numbers.

    ```pascal
    for var row := 1 to sheet.UsedRange.LastRow do
      Log(sheet.Cells[row, 'A'].AsString + ' = ' +
        sheet.Cells[row, 'B'].AsString);
    if sheet['B3'].ValueType = cvDate then
      Log('B3 is a date: ' + DateToStr(sheet['B3'].AsDateTime));
    ```

??? example "Cells by row and column"
    `sheet.Cells[row, column]` from 1, in Excel's order; `sheet.Cells[5, 'B']` and `sheet['B5']` are the same cell.

    ```pascal
    for var row := 1 to 5 do
      for var column := 1 to 5 do
        // D1:H5, rows and columns from 1
        sheet.Cells[row, column + 3].Value := row * column;
    ```

??? example "A block of values at once"
    A range's `Value` is a Variant array `[1..rows, 1..columns]`, read and written in one go.

    ```pascal
    var values := VarArrayCreate([1, 3, 1, 2], varVariant); // [row, column]
    values[1, 1] := 'North';
    values[1, 2] := 120;
    values[2, 1] := 'South';
    values[2, 2] := 95;
    values[3, 1] := 'West';
    values[3, 2] := 210;
    sheet['J1:K3'].Value := values;
    var block := sheet['J1:K3'].Value; // read the same way
    Log('J3 holds ' + VarToStr(block[3, 1]));
    ```

??? example "Clear contents"
    ```pascal
    sheet['D1:H5'].ClearContents; // formats stay, as in Excel
    ```

## Formulas

??? example "Write formulas"
    `Formula` is Excel's own: English function names and `,` between arguments, whatever the language of the user's Excel. A formula
    written has no value until Excel calculates it, which it does when it opens the file. One Excel would not open (a
    bracket left open, `ROUND(1)`) is refused: the cell keeps its value and `Issues` says why.

    ```pascal
    sheet['A1'].Value := 10;
    sheet['A2'].Value := 20;
    sheet['A3'].Value := 30;
    sheet['A4'].Formula := '=SUM(A1:A3)';
    sheet['B1'].Formula := '=A1*2';
    // English names and commas, as Excel's Formula
    sheet['C1'].Formula := '=IF(A4>50,"big","small")';
    Log('Excel calculates the formulas when it opens the file');
    ```

??? example "Read a formula"
    ```pascal
    if sheet['A4'].HasFormula then
      Log('A4: ' + sheet['A4'].Formula);
    ```

??? example "Array formula"
    ```pascal
    // one formula over the three cells
    sheet['E1:E3'].FormulaArray := '=A1:A3*10';
    Log('E2 is in the array ' + sheet['E2'].CurrentArray.Address);
    ```

## Formats

??? example "Number formats"
    Excel's codes, in English: `'0.00'`, `'#,##0.00'`, `'0%'`, `'dd.mm.yyyy'`, `'@'` for text. Excel shows them with
    the separators of the user's language: `'#,##0.00'` is 1,234.50 in English, 1.234,50 in German.

    ```pascal
    sheet['A1'].Value := 1234.5;
    sheet['A1'].NumberFormat := '#,##0.00';
    sheet['A2'].Value := 0.25;
    sheet['A2'].NumberFormat := '0%';
    sheet['A3'].Value := Date;
    sheet['A3'].NumberFormat := 'dd.mm.yyyy';
    // text: Excel takes what is typed there as it is
    sheet['A4'].NumberFormat := '@';
    sheet['A4'].Value := '2026-11-27';
    ```

??? example "Font"
    `Font.Style := [fsBold, fsItalic]` sets the four styles at once, as Delphi's `TFont`.

    ```pascal
    sheet['C1'].Value := 'Bold';
    sheet['C1'].Font.Bold := True;
    sheet['C2'].Value := 'Italic red';
    sheet['C2'].Font.Style := [fsItalic];
    sheet['C2'].Font.Color := clRed;
    sheet['C3'].Value := 'Consolas 14';
    sheet['C3'].Font.Name := 'Consolas';
    sheet['C3'].Font.Size := 14;
    ```

??? example "Fill"
    Colors are Delphi's `TColor`: `clYellow` and `RGB(...)` in a VCL program (Vcl.Graphics, Winapi.Windows), `TColorRec.Yellow`
    without the VCL (System.UITypes). `clNone` removes the fill.

    ```pascal
    sheet['E1:E3'].Interior.Color := clYellow;
    // TColor, as Excel's Color
    sheet['E2'].Interior.Color := RGB(198, 239, 206);
    ```

??? example "Borders"
    ```pascal
    // every edge, the inside ones too
    sheet['A6:E8'].Borders.LineStyle := lsContinuous;
    sheet['A6:E8'].BorderAround(lsContinuous, bwMedium);
    sheet['A6:E6'].Borders[beBottom].LineStyle := lsDouble;
    ```

??? example "Alignment and wrap"
    ```pascal
    sheet['G1'].Value := 'Centered';
    sheet['G1'].HorizontalAlignment := haCenter;
    sheet['G2'].Value := 'A long text wrapped in its cell';
    sheet['G2'].WrapText := True;
    sheet['G2'].VerticalAlignment := vaTop;
    ```

??? example "Merge cells"
    The first value stays in the top-left cell, as in Excel; `UnMerge` splits the area again.

    ```pascal
    sheet['A10'].Value := 'A title over five columns';
    sheet['A10:E10'].Merge;
    sheet['A10'].HorizontalAlignment := haCenter;
    Log('C10 is in the merged area ' + sheet['C10'].MergeArea.Address);
    ```

??? example "A range, a row, a column"
    Every format works on a range, a whole row or a whole column, as Excel's `Range` does: one write formats every cell.
    Read from a range with mixed formats, a property gives its first cell's.

    ```pascal
    sheet['A12:D12'].Value := VarArrayOf(['North', 'South', 'East', 'West']);
    // one write formats every cell of the range
    sheet['A12:D12'].Font.Bold := True;
    sheet['A12:D12'].HorizontalAlignment := haCenter;
    sheet['A13:D14'].Value := 1250.5;
    sheet['A13:D14'].NumberFormat := '#,##0.00';
    // a whole row or column: cells written there later get it too, as in Excel
    sheet.Rows[15].Interior.Color := clSilver;
    sheet.Columns['F'].NumberFormat := '0.0%';
    sheet['F13'].Value := 0.125;
    sheet['A15'].Value := 'A whole row';
    ```

## Rows and columns

`Insert` and `Delete` work on whole rows and columns, as Excel's: cells, formulas on every sheet, merged areas,
conditional formats, validation, tables, charts, pictures, notes and form controls move as Excel moves them (checked against Excel's own
results). What Excel refuses raises `EInvalidOpException` with nothing changed (see [Errors and issues](#errors-and-issues)).

??? example "Insert rows"
    ```pascal
    // formulas follow, as in Excel: the total's SUM grows
    sheet.Rows['3:4'].Insert;
    var used := sheet.UsedRange;
    var total := sheet.Cells[used.LastRow, used.LastColumn];
    Log('The total in ' + total.Address + ': ' + total.Formula);
    ```

??? example "Delete rows"
    ```pascal
    sheet.Rows['3:4'].Delete;
    var used := sheet.UsedRange;
    var total := sheet.Cells[used.LastRow, used.LastColumn];
    Log('The total in ' + total.Address + ': ' + total.Formula);
    ```

??? example "Insert a column"
    ```pascal
    sheet.Columns['B'].Insert;
    sheet['B1'].Value := 'Inserted';
    var used := sheet.UsedRange;
    // the formulas moved right with their cells
    var amount := sheet.Cells[2, used.LastColumn];
    Log(amount.Address + ': ' + amount.Formula);
    ```

??? example "Hide a column"
    `Hidden` works on whole rows and columns (`sheet.Rows[5]`, `sheet['B5'].EntireColumn`), as in Excel.

    ```pascal
    sheet.Columns['C'].Hidden := not sheet.Columns['C'].Hidden;
    ```

??? example "Width and height"
    ```pascal
    sheet.Columns['A'].ColumnWidth := 20; // characters
    sheet.Rows[1].RowHeight := 24; // points
    ```

??? example "AutoFit"
    Calcite measures no fonts: the widths are Excel's for Latin letters, digits and signs in Calibri and Aptos Narrow, close
    for others. `Rows.AutoFit` leaves the heights to Excel, which fits them when it opens the file.

    ```pascal
    sheet.UsedRange.Columns.AutoFit;
    ```

??? example "Freeze the header"
    ```pascal
    sheet.FreezePanes := 'A2'; // the first row stays put
    Log('Frozen above and left of ' + sheet.FreezePanes);
    ```

## Tables

Excel's tables (Insert > Table): a header, rows that format themselves, a filter, totals, formulas by name. `sheet.Tables['Sales']`
is a `TTable`, with its `Columns` and `Rows`; there is nothing to free.

Three ways to use one:

- **Over data you have**: write the cells, then `Tables.Add('A1:C4', 'Sales')`.
- **Empty, then filled**: `Tables.Add` over the header alone, then `Rows.Add`.
- **From a template**: a designer makes the workbook in Excel, your program opens it and adds the rows.

??? example "Make a table"
    The first row gives the columns their names. Without a name the table is `Table1`, `Table2`... `Style` takes Excel's names:
    `TableStyleLight1` to `21`, `TableStyleMedium1` to `28`, `TableStyleDark1` to `11`; `''` is none.

    ```pascal
    sheet['A1:C1'].Value := VarArrayOf(['Item', 'Qty', 'Price']);
    sheet['A2:C2'].Value := VarArrayOf(['Tea', 10, 1.8]);
    sheet['A3:C3'].Value := VarArrayOf(['Coffee', 4, 2.5]);
    sheet['A4:C4'].Value := VarArrayOf(['Sugar', 7, 0.9]);
    // the first row is the header
    var table := sheet.Tables.Add('A1:C4', 'Sales');
    table.Style := 'TableStyleMedium9';
    Log(table.Name + ' in ' + table.Range.Address + ', rows: ' +
      IntToStr(table.Rows.Count));
    ```

??? example "A formula for the column, a total"
    `[@Qty]` is the row's own `Qty`, as in Excel. `Total` takes Excel's list: `ttSum`, `ttAverage`, `ttCount`, `ttMax` and the others; the
    total gets the number format its column has at that moment, so set the format first.

    ```pascal
    var table := sheet.Tables['Sales'];
    var amount: TTableColumn;
    if not table.Columns.Find('Amount', amount) then
      amount := table.Columns.Add('Amount');
    // the whole column; rows added later get it too
    amount.Formula := '=[@Qty]*[@Price]';
    // the totals row is shown with the first total
    amount.Total := ttSum;
    table.Columns[1].TotalText := 'Total';
    Log('The totals row: ' + table.Totals.Address);
    ```

??? example "Add rows"
    A new row has the format and the formulas of the one above. `Rows.Insert(2)` puts one in the middle, `Rows.Delete(2)` takes one out.

    Many rows: `Rows.Add(1000)` at once is much faster than one by one; then write to `Rows[i]`, or a whole block to `table.Body`.

    ```pascal
    var table := sheet.Tables['Sales'];
    // under the last row, above the totals
    var row := table.Rows.Add;
    row[1].Value := 'Milk'; // a cell by the column's number
    row['Qty'].Value := 12; // or by its name
    row['Price'].Value := 1.2;
    Log('Row ' + IntToStr(row.Number) + ' is ' + row.Range.Address);
    ```

??? example "Read the rows"
    `table.Body` is the range of the rows, `table.Header` and `table.Totals` the other two, `table.Range` all of it.

    ```pascal
    var table := sheet.Tables['Sales'];
    // the rows between the header and the totals
    for var row in table.Rows do
      Log(row[1].AsString + ': ' + row['Qty'].AsString);
    Log('The first price: ' + table[1, 'Price'].AsString);
    ```

??? example "Sort"
    In Excel's order: numbers, texts, `FALSE`, `TRUE`, errors, empty cells last. Formulas are sorted by the results Excel last saved.

    ```pascal
    var table := sheet.Tables['Sales'];
    // Sort(['Price', 'Qty']) for two columns, the first one first
    table.Sort(['Qty'], [soDescending]);
    Log('The most: ' + table[1, 1].AsString);
    ```

??? example "Add a column"
    ```pascal
    var table := sheet.Tables['Sales'];
    var paid: TTableColumn;
    if not table.Columns.Find('Paid', paid) then
      paid := table.Columns.Add('Paid'); // Insert(2, 'Paid') puts it second
    paid.Body.Value := False; // every row
    Log('Paid is in ' + paid.Body.Address);
    ```

??? example "Rename a column, or the table"
    `table.Name := 'Orders'` works the same way. A name inside a text, as in `INDIRECT("Sales[Qty]")`, stays, as in Excel.

    ```pascal
    var column := sheet.Tables['Sales'].Columns[1];
    sheet['H1'].Formula := '=COUNTA(Sales[' + column.Name + '])';
    column.Name := 'Product';
    // the header and every formula that names the column follow
    Log('H1: ' + sheet['H1'].Formula);
    ```

??? example "Convert to range"
    Excel's Convert to Range: `Sales[Amount]` in a formula becomes `Data!$D$2:$D$9`. `table.Delete` clears the cells too.

    ```pascal
    // the cells stay and look the same, the table is gone
    sheet.Tables['Sales'].ConvertToRange;
    Log('Tables on the sheet: ' + IntToStr(sheet.Tables.Count));
    ```

??? example "Make a template"
    Only so that the sample has one: yours is made in Excel, with your logo and layout.

    ```pascal
    var workbook := TWorkbook.Create;
    try
      var sheet := workbook.Worksheets[1];
      sheet.Name := 'Invoice';
      sheet['A1'].Value := 'Invoice';
      sheet['A1'].Font.Bold := True;
      sheet['A3:D3'].Value := VarArrayOf(['Item', 'Qty', 'Price', 'Amount']);
      // the header alone: a table with no rows yet
      var lines := sheet.Tables.Add('A3:D3', 'Lines');
      lines.Columns['Price'].Body.NumberFormat := '#,##0.00';
      // the format first: the total takes it from the column
      lines.Columns['Amount'].Body.NumberFormat := '#,##0.00';
      lines.Columns['Amount'].Formula := '=[@Qty]*[@Price]';
      lines.Columns['Amount'].Total := ttSum;
      lines.Columns['Item'].TotalText := 'Total';
      if workbook.SaveAs(fFolder + 'Invoice template.xlsx') then
        Log('Saved ' + workbook.FileName)
      else
        Log(workbook.Error);
    finally
      workbook.Free;
    end;
    ```

??? example "Fill the template"
    What stands under the table moves down with each row, and the totals row stays under the last one.

    ```pascal
    var workbook := TWorkbook.Create;
    try
      if not workbook.Open(fFolder + 'Invoice template.xlsx') then
      begin
        Log(workbook.Error); // the file is not there: Make a template first
        Exit;
      end;
      var lines := workbook.Worksheets['Invoice'].Tables['Lines'];
      for var i := 1 to 3 do
      begin
        var row := lines.Rows.Add; // formatted, its Amount calculated
        row['Item'].Value := 'Service ' + IntToStr(i);
        row['Qty'].Value := i;
        row['Price'].Value := 99.5;
      end;
      if workbook.SaveAs(fFolder + 'Invoice.xlsx') then
        Log('Saved ' + workbook.FileName)
      else
        Log(workbook.Error);
    finally
      workbook.Free;
    end;
    ```

!!! note "Whole rows and columns of the sheet move"
    Excel moves only the cells under a table (for a column: right of it); Calcite inserts and deletes whole rows and columns of the sheet.

    - Something beside the table moves too: done, with a warning in `Issues` that names it.
    - Something beside the table would be deleted, or a formula needs a cell there: refused, nothing changed.
    - Pictures and charts beside the table stay where they are.

    A table with nothing beside it is the easy case; put the next one on a sheet of its own.

## Sheets

??? example "Add a sheet"
    `Add('Report')` names it; a name Excel would not open (over 31 characters, `[ ] : * ? / \`, taken) gets the next
    `SheetN` and an issue.

    ```pascal
    // Excel's next name: Sheet2, Sheet3...
    var sheet := fWorkbook.Worksheets.Add;
    sheet['A1'].Value := 'Added as ' + sheet.Name;
    ```

??? example "Rename a sheet"
    Any sheet, at any time: formulas on every sheet, defined names, charts, pivot tables and controls follow, as in Excel. So do links
    into the workbook, which Excel leaves broken.

    A sheet's name inside a text stays: `INDIRECT("Data!A1")`, `HYPERLINK("#Data!A1")`. A name Excel would not take is an Error in
    `Issues`, the sheet keeps its own.

    ```pascal
    var data := fWorkbook.Worksheets.Add;
    data['A1'].Value := 42;
    sheet['A1'].Formula := '=' + data.Name + '!A1';
    // the formulas that name the sheet follow, as in Excel
    data.Name := 'Data ' + IntToStr(fWorkbook.Worksheets.Count);
    Log('A1: ' + sheet['A1'].Formula);
    ```

??? example "List the sheets"
    ```pascal
    for var sheet in fWorkbook.Worksheets do
      if sheet.Visible = svVisible then
        Log(sheet.Name)
      else
        Log(sheet.Name + ' (hidden)');
    ```

??? example "Hide a sheet"
    `svVeryHidden` hides it from Excel's Unhide too.

    ```pascal
    var sheet := fWorkbook.Worksheets[fWorkbook.Worksheets.Count];
    sheet.Visible := svHidden;
    if sheet.Visible = svHidden then
      Log(sheet.Name + ' hidden')
    else
      Log(sheet.Name + ' stays: the last visible sheet, as in Excel'); // a warning in Issues
    ```

??? example "Delete a sheet"
    ```pascal
    var sheet := fWorkbook.Worksheets[fWorkbook.Worksheets.Count];
    var deleted := sheet.Name;
    try
      sheet.Delete; // formulas naming it become #REF!, as in Excel
      Log(deleted + ' deleted');
    except
      on E: EInvalidOpException do
        Log(E.Message); // the last visible sheet stays, as in Excel
    end;
    ```

## A DataSet to a sheet

??? example "Export a DataSet"
    In `ProRock.Calcite.Data`: the visible fields with their `DisplayLabel`, each value as its type, a number format from the
    field (`DisplayFormat`, currency, a date's kind). `ExportDataSet(Query, sheet, 'B3')` starts elsewhere.
    One cell by hand: `sheet['B3'].Value := Field.Value` takes a number, a text or a date field as it is.

    A null is left empty, blobs and other binary fields are left out, and the data set is back at its record after.

    ```pascal
    // a bold header, a row a record, the columns fitted, the header frozen
    var exported := ExportDataSet(fOrders, sheet);
    Log('Exported to ' + exported.Address);
    ```

## Errors and issues

!!! success "Calcite's three promises"
    - **The file stays valid**: Excel opens it without a repair prompt.
    - **Nothing is lost silently**: what Calcite does not know is saved as it was, or the change is refused and reported.
    - **Every request is done or reported**: a refusal is an issue or an exception, never silence.

How it reports:

- `Open` and `Save` answer `False` and say why in `Error`: a file that is not there, open in Excel, not a workbook. They
  do not raise.
- Calcite refuses a write Excel would refuse: the cell keeps its value, and `Workbook.Issues` gets an Error.
- A setting Excel would not take (a row 500 points high, a font size of 0) is left as it was, with a warning in `Issues`.
- `AsFloat`, `AsInteger`, `AsDateTime` and `AsBoolean` of a cell that holds something else give 0 or `False`, with one
  warning a cell: one "n/a" does not stop an import. A total is then too low by that cell, so look at `Issues` after
  reading; `Value` gives what the cell holds.
- `Insert`, `Delete` and `Sheet.Delete` raise `EInvalidOpException` with nothing changed where Excel refuses (and list an
  Error too): your next addresses would be wrong otherwise. The same for a table made, deleted or converted, and for its rows
  and columns.
- A table's style, sort or total that cannot be done is a warning, a name or a column's formula an Error: the table stays as it was.
- `Workbook.Issues` keeps the newest 1000. `TWorkbook.MaxIssues` sets another number for every workbook (0: no limit),
  `Issues.Dropped` counts the older ones, and `OnIssue` gets every issue.
- Asking for what is not there raises, as in a list: `Worksheets[9]` of three sheets, an address like `'B'`.

??? example "A refused write"
    ```pascal
    // a bracket missing: Calcite refuses it, as Excel would; an issue tells why
    sheet['A1'].Formula := '=SUM(B1:B3';
    // Issues: since Open, the newest last
    Log(fWorkbook.Issues[fWorkbook.Issues.Count - 1].ToString);
    ```

??? example "Issues as they come"
    ```pascal
    fWorkbook.OnIssue :=
      procedure(const aIssue: TIssue)
      begin
        Log('As it comes: ' + aIssue.ToString);
      end;
    Log('Issues are logged as they come now');
    ```

??? example "A file that will not open"
    ```pascal
    var workbook := TWorkbook.Create;
    try
      if not workbook.Open(fFolder + 'No such file.xlsx') then
        // Open and Save answer False and Error; they never raise
        Log(workbook.Error);
    finally
      workbook.Free;
    end;
    ```

??? example "A refused insert"
    ```pascal
    sheet['XFD1'].Value := 'The last column';
    try
      sheet.Columns['B'].Insert; // would push XFD1 off the sheet
    except
      on E: EInvalidOpException do
        Log('Refused, nothing changed: ' + E.Message);
    end;
    ```

## The xlsx objects

For what Calcite does not cover yet, `workbook.Xlsx` and `sheet.Xlsx` hand out the file's own objects, typed from the
official SpreadsheetML schemas. Calcite reads them back after your change.

!!! warning "At your own risk"
    Nothing checks what you write there: a wrong value can make Excel refuse the file.

??? example "A sheet tab color"
    ```pascal
    sheet['A1'].Value := 'This sheet''s tab is red';
    sheet.Xlsx.Worksheet.SheetPr.TabColor.Rgb := 'FFC00000'; // ARGB
    ```

## Current limitations

Calcite grows by what users need: [open an issue](https://github.com/VitalyPopov/ProRock/issues/new/choose) with what
you miss, and a file that shows it if you can.

- xlsx only (and .xlsm, .xltx, .xltm); no .xls, .ods or .csv
- no calculation: Excel calculates formulas when it opens the file
- inserting or deleting rows and columns on a sheet with Excel 2010's conditional formats, validation or sparklines,
  threaded comments, scenarios, or a table from an XML map: Calcite cannot move those yet, so it refuses the change and leaves
  the sheet as it was; the same for deleting a sheet with slicers or timelines
- tables:
    - one with a slicer is not deleted or converted; one from a query takes no new column and loses none
    - none is made over the sheet's own filter, or over a merged area that crosses its edge
    - no rows inserted or deleted inside a table whose filter hides rows
    - rows with links, notes, pictures or merged cells are not sorted; no case-sensitive sort
    - a table or column a formula names is not checked to exist
- cells shifted within rows or columns, copy and paste, creating or editing defined names: later (existing names already move
  on insert and delete)
