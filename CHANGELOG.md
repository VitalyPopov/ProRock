# Changelog

All notable changes to ProRock (runtime library) and ProRocket (code generator: Lite and its CLI) are documented here. Both
share one version number since 1.1.0.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Highlights

- Reading and writing XML about twice as fast: the FHIR sample's Bundle of 1,003 resources read 274 -> 163 ms and
  written 282 -> 120 ms, a UBL invoice read 0.37 -> 0.15 ms

### ProRock (library)

#### Added
- `ProRock.Calcite`, Excel workbooks (.xlsx), first steps: a workbook opened and saved with nothing lost - a part not changed
  is saved as the same bytes, a changed one from its generated objects (`Workbook.Xlsx.Workbook`, `.Styles`,
  `.SharedStrings`, `Worksheets[1].Xlsx.Worksheet`). `Open` and `Save` return False with the reason in `Error` (no such file, a
  file open in Excel, not a workbook), they do not raise. `Open` knows the format by the content, `SaveAs` refuses a name Excel would not
  open: a workbook with macros as .xlsx, a template as .xlsm, another format's .ods or .csv
- Calcite's cells: `Sheet['B5']`, `Sheet['A1:C10']`, `Sheet.Cells[5, 'B']` (Excel's order, from 1; a range's `LastRow` and
  `LastColumn`) read and write `Value` (a Variant) or
  `AsString`, `AsFloat`, `AsInteger`, `AsDateTime`, `AsBoolean`, as Excel keeps them - text as a shared string found or
  added, a date as a number in a date format (when the cell had none: Excel's built-in short date, `nfShortDate`, which each
  reader sees in their own form, 31.12.2026 or 12/31/2026; `Workbook.DateFormat := 'dd.mm.yyyy'` and `DateTimeFormat` fix
  one for every reader, `ExportDataSet` takes them too), Excel recalculating formulas on open;
  text stays text (`'=A1'`, `'00123'`). `ClearContents` keeps a formatted cell
- Calcite's formulas, as Excel's own properties: `Formula` reads `=SUM(A1:A3)` (a shared formula's cells too, moved from its
  first one) and writes one, the `=` optional; one formula written to several cells moves its relative references to each, as
  Excel fills, a reference off the sheet becoming `#REF!`; `HasFormula`, `HasArray`, `CurrentArray` and `FormulaArray` for array
  formulas, changed only as a whole as in Excel. A formula Excel would not open (a bracket left open, `ROUND(1)`: Excel's own
  functions take their numbers of arguments, `ROW(1)`: some take only references) is refused and listed in `Issues`; a
  function Excel does not have (`SUMME`: names are English) is written with a warning. Excel's prefixes (`_xlfn.XLOOKUP`, a
  `LET`'s `_xlpm.x`) are added on write and dropped on read, as Excel's `Formula` shows it. A formula written has no value
  until Excel calculates it, which it does when the file opens
- Calcite's new workbooks: `TWorkbook.Create` gives one as Excel's own new workbook - `Sheet1`, ready to write and `SaveAs`
  (`Open` replaces it; a failed `Open` leaves it). `Worksheets.Add` adds a sheet at the end, named or Excel's next `SheetN`; a
  name Excel would not open (more than 31 characters, `[ ] : * ? / \`, `'` at either end, taken in any case) is listed in
  `Issues` and the sheet gets the next `SheetN`. A sheet made this way can be renamed until formulas are written
- Calcite's formatting, as Excel's own properties: `NumberFormat` (`'0.00'`, `'#,##0.00'`, `'dd.mm.yyyy'`; Excel's built-in
  ones found by their names, others added once and found again, a whole column or row formatted as Excel does it; a format
  Excel would not open, like `[Foo]0` or digits and dates in one section, is refused and listed in `Issues`; one typed in
  another language's notation, `TT.MM.JJJJ`, `aaaa-mm-dd`, `#.##0,00`, gets a warning: the codes are English, as in Delphi's
  `FormatFloat`, and each reader sees them in their own), `Font.Bold`,
  `ColumnWidth` in Excel's characters, `Columns.AutoFit` (Excel's widths for Latin letters, digits and signs in Calibri and Aptos
  Narrow, other fonts as Calibri, other scripts estimated; numbers and dates a digit wider, never `####`),
  and `Sheet.FreezePanes := 'A2'`, written as Excel writes it
- Calcite's cell formatting, as Excel's own properties: `Font` (`Name`, `Size`, `Color`, `Bold`, `Italic`, `Underline` with
  Excel's five kinds, `Strikethrough`, and `Style` for the four at once with Delphi's `fsBold`...), `Interior.Color` (a solid
  fill; `clNone` removes it), `Borders[beLeft]` and the other edges, the inside ones too (`LineStyle`, `Weight`, `Color`, paired
  as Excel pairs them; an edge shared with the neighbouring cell, as Excel keeps it), `Borders` for all of them, `BorderAround`,
  `HorizontalAlignment`, `VerticalAlignment`, `WrapText`. Colors are `TColor`, Excel's own order; theme colors with their
  tints and the old palette read as Excel shows them. Each format is found in the workbook's styles or added once
- Calcite's whole columns and rows, as Excel's: `Sheet.Columns[2]`, `Columns['B:D']`, `Sheet.Rows[200]`, `Rows['5:7']`, a
  range's own (`Range['C1:E5'].Columns[2]` is D1:D5), `EntireRow`, `EntireColumn` - formatted before they hold anything;
  their `Address` is Excel's, `B:D` and `5:7`
- Calcite's layout, as Excel's own properties: `RowHeight` in points (0 hides), `Rows.AutoFit` (Excel fits the rows when it
  opens the file; hidden rows shown again, as `Columns.AutoFit` shows hidden columns, as Excel does), `Hidden` for whole
  rows and columns (a height or width comes back when shown again), a sheet's `Visible`
  (`svHidden`, `svVeryHidden`; the last visible sheet stays, hiding the active one makes the next active). Merged cells:
  `Merge` (across too), `UnMerge`, `MergeCells`, `MergeArea` - the first value kept in the top-left cell, every cell given its
  format, merged areas met joined into one (Excel opens no file with overlapping ones); a value written to a covered cell is
  not written (a warning), `ClearContents` clears a merged area it touches whole; merging over an array formula, a table or
  a pivot table is refused
- Calcite's `Insert` and `Delete` of whole rows and columns, as Excel's (`Sheet.Rows['5:7'].Insert`,
  `Range['B5'].EntireColumn.Delete`): cells, heights, widths, merged areas, conditional formats, data validation, hyperlinks,
  the autofilter and frozen panes move; formulas on every sheet (tables' calculated columns and totals, Excel 2010's
  conditional formats and validation on the other sheets too), defined names, print areas and titles change as Excel
  changes them (a deleted reference becomes `#REF!`); new rows and columns take the format of the row above or the column
  left. Tables, pivot tables and their sources, drawings, charts' series (on every sheet and chart sheet) and notes move as
  Excel moves them (a table from a query keeps its fields as Excel keeps them). A dynamic array moves with its formula's cell and spills from there as before (gone with that cell;
  folded into it when a delete leaves its formula naming `#REF!`, as Excel shows it);
  automatic row heights left for Excel to fit again when columns move cells, as Excel fits them. Refused with nothing
  changed (`EInvalidOpException`, an Error in `Issues` too), as Excel refuses: part of a legacy array formula, cells pushed off the sheet, a
  table's header row, part of a pivot table; refused for now: Excel 2010's conditional formats, validation and sparklines,
  a table from an XML map, embedded objects, controls, threaded comments, Excel 2016's chart kinds, a part of a kind Calcite does not know (cells
  mapped to XML, named sheet views, real-time data and a shared workbook's revisions among them). An extension Calcite does
  not know on the sheet is kept as it was or dropped (`Workbook.UnknownExtensions`), a warning in `Issues` either way. Cells
  shifted within rows or columns come later
- Calcite's `Sheet.Delete`, as Excel's `Worksheet.Delete`: what names the sheet on the other sheets - formulas, defined
  names, charts, conditional formats and validation (Excel 2010's too), tables' formulas - becomes `#REF!` as Excel writes it
  (a 3-D range's end on it moves to the next worksheet, a name of it another sheet uses stays as the workbook's, a dynamic
  array naming it gives `#REF!` alone); its names, print areas, tables, pivot tables, drawings, notes and the pivot caches
  only it used go with it; the next visible sheet becomes active. The sheet object is freed. Refused with nothing changed
  (`EInvalidOpException`, an Error in `Issues` too), as Excel refuses: the last visible sheet, a very hidden one;
  refused for now: a sheet with slicers or timelines
- `ProRock.Calcite.Data`: `ExportDataSet(DataSet, Sheet)` writes a TDataSet's visible fields to a sheet - a bold header from
  `DisplayLabel`, each value as its type (null left empty), number formats from the fields (`DisplayFormat`, currency,
  decimals, dates), the columns fitted and the header frozen
- `ToXml` and `ToXmlFile` take write options for that call, whatever `TBasite.Pretty` says: `[]` compact, `[woPretty]`
  indented, `woBooleanDigits` writes `xs:boolean` as `1` and `0`, as Office does
- `TXmliteClass = class of TXmlite`: an object of a class known only at run time, without ProRock.Basite
- The readers tell what went wrong: `FromXml`, `FromXmlInPlace`, `FromXmlFile` and `FromXmlBytes` take a `TIssues` (a record,
  nothing to free) and list why a read returned False with its line and column, values kept that do not fit their type and
  content not in the schema; these overloads answer instead of raising (a missing file is False too), `OnIssue` hears each
- Calcite's `Issues` and `OnIssue`: a write Excel would refuse (a part of an array formula, a table's header, NaN) leaves the
  cell as it was and is listed, the rest is saved
- Sample `ProRock.Calcite.Basics`: Excel workbooks with Calcite - a tab for each feature, a button for each thing, each
  handler the code to copy ([the Calcite page](https://prorock.rocks/calcite/) shows them word for word)
- `ProRock.Office.Ooxml`, Office files (.xlsx, .docx, .pptx - any OPC package): `TPackageOoxml` opens and saves one with
  nothing lost - a part is read on first use into its generated classes (`Part<T>`, `EditPart<T>`), a part not changed is saved
  as the same bytes; `Relationships`, `HasPart`, `ContentType`, `AddPart`, `RemovePart`, `Signed`; `Version` changes when a part's objects read before may be gone. `Properties`: the core properties Office
  shows in File > Info as plain values (dates in UTC, an empty value removes the element); a save that changes something sets
  `Modified`, as Office does
- Calcite's `Workbook.Properties`: the workbook's title, author, dates and the rest of File > Info, as plain values
  (`Workbook.Xlsx.CoreProperties` for the rest of the part)

#### Changed
- `RegisterNamespace` raises when a namespace is registered again (two units for one namespace in a program): the second unit's
  classes were left unknown to the reader without a word
- The SpreadsheetML, DrawingML, package relationships and document properties (core, app, Dublin Core) units moved from the
  samples to `Source`: if your project lists the samples' copies, remove them from it
- The samples ship no third-party schemas or WSDLs any more, only the units generated from them: each sample's README
  says where to get the files and the command that generates its units again
- The samples' projects are named without `ProRock.` and `Sample`: `Calcite.Basics`, `Soapite.Calculator` and so on; their
  folders keep their names
- The sample `ProRock.Xmlite.Spreadsheet` is gone: `ProRock.Calcite.Basics` shows Excel workbooks now; the SpreadsheetML
  units it read them into are in `Source`
- The DocumentProperties sample is built on `ProRock.Office.Ooxml`: its `OfficeDocument.pas` is gone; app.xml is still read
  into its generated classes
- `XmlContent` is read-only (`Count`, `Items[]`, `for in`): `Add<T>`, `AddText` and `Remove` change it, as before. Its items
  are `TXmliteContentItem` of kinds `xckText`, `xckElement`, `xckKept`; `TXmliteNode`, `TXmliteNodeKind` and `xnk...` stay
  as deprecated names until 2.0
- Reading XML is about a third faster: an element that declares no namespaces shares its parent's `Xmlns` (the namespaces in
  scope, for prefixed values) instead of a copy of its own. `Xmlns` is read-only: `Xmlns['x']`, `TryGetValue`, `ContainsKey`,
  `Count` and `for in` as before; it is no dictionary to change any more. `SameAs` leaves out the declarations
  around an element, as its written XML does: the same font under two producers' roots is the same. A start tag cut short
  inside a document reports where it ends (`the text ends inside <item>`)
- `TReaderXmlite` moved from `ProRock.Xmlite.Utility` to `ProRock.Xmlite`
- Writing XML is more than twice as fast: UTF-8 goes straight into a buffer. `TWriterXmlite` is no longer a `TStreamWriter`:
  `Write`, `WriteLine`, `Flush` and `Text` stay
- `IsPresent`, `SetPresent` and `Clear` by a property's name in the code (`IsPresent('UnitPrice')`) find it as fast as by its
  data name; writing cells in Calcite is about a third faster
- Creating objects, and with it reading, is about 15% faster: no enumerator object for each loop over a class's properties,
  no bookkeeping for nested objects in a class whose objects are all created on first use

#### Fixed
- Compiling ProRock.Xmlite gives no hints any more (H2443, an inline function not expanded)
- `xs:double` and `xs:float` are read and written exactly on every platform: on Win64 a 17-digit value (Excel writes many) could
  read as the next Double, and some were written as text that reads back as another; a Single always gets the nearest value
- Namespaces in one unit that refer to each other's global elements or attributes (VML and Office): a member naming one of
  the namespace registered second took its owner's namespace, so it was written with the wrong prefix (Office's `o:lock` in a
  VML shape as `v:lock`). Such members are now bound when their namespace registers; units generated before need no change
- `[TName]` on a class of no namespace names its element too (a document's own root, as `<xml>` of Excel's VML); it was
  written by its class name
- An ordered element (`[TOrdered]`, `[TMixed]`): a child deleted through its list (`Clear`, `Delete`, `Extract`) now leaves
  the order as `Remove` does. Before, it could crash on write or in `InnerText` (mostly on Win64), and a child added next
  could be written in its place; `Clear` tells the element once, so a long list clears as fast as before
- A tag with a prefix and no name (`<a:>`) fails the read as not well-formed; it was read as an element without a name

### ProRocket (generator)

#### Added
- `--skip-namespace <uri>` (CLI): an imported namespace is not followed and not reported missing - its elements are left out
  (kept as read in a document), its types are strings. For a schema importing a large one it does not need: VML for Excel
  without WordprocessingML, which the unit's header names

#### Changed
- Transitional VML's namespaces get their own unit names: `Ooxml.Vml` (with Office's, they import each other), `Ooxml.VmlExcel`,
  `Ooxml.VmlWord`, `Ooxml.VmlPowerpoint`. Namespaces that import each other, none of them given, share the unit of the one a
  given schema imports: from `vml-main.xsd`, WordprocessingML is `Ooxml.Wml`, the same unit as from `wml.xsd` alone
- A generated unit opens folded where there is nothing to read: the forward declarations and the method bodies (getters, SOAP
  calls) are regions, the classes and their properties stay open. Units generated before need no regeneration

#### Fixed
- Namespaces sharing one unit no longer declare a Delphi name twice: VML's and Office's `ST_FillType`, WordprocessingML's and
  its drawing's `CT_TxbxContent` - such a unit did not compile. The second keeps its whole name, `TSTFillTypeST`
- A group or attribute group of another namespace is read with its own schema's prefixes: its types fell back to `string`
  (OOXML Math's runs, VML's `v:ext` in Office's shapes)
- A namespace used only inside nested groups, choices or sequences counts as imported: OOXML Math and WordprocessingML, which
  import each other that way, come out in one unit and compile

## [1.7.0] - 2026-11-11

### Highlights

- Generated units compile much faster: UBL 2.4 about 7 minutes -> 13 s
- Generated units create only the objects a document has: a UBL invoice read 73 -> 0.44 ms, 161,839 -> 148 objects
- ProRock: a value that does not fit its type is kept and written back, a missing required element is no longer made up on save
- More schemas generate and compile: no `targetNamespace`, `xs:redefine`, local `schemaLocation` followed (HL7 CDA, MSBuild,
  GAEB DA XML)
- Nicer type names: `TInvoiceLineCT`, not `TInvoiceLineTypeCT`; the old ones stay as `deprecated` aliases until 2.0
- ProRock: an e-invoicing sample, an EN 16931 invoice in CII (ZUGFeRD, Factur-X, XRechnung) and UBL (Peppol)
- ProRock: `FromXmlFile` reads a document in its own encoding (UTF-16, ISO-8859-1, windows-1252)
- Generated units warn when a later ProRock is worth regenerating for

### ProRock (library)

#### Added
- Sample `ProRock.Xmlite.EInvoice`: one EN 16931 invoice in CII and in UBL, read into units generated from the official schemas
- `FromXmlFile` and `FromXmlBytes` read a document in its own encoding, `ToXmlFile` writes UTF-8
- `IsPresent`, `SetPresent` and `Clear` take the property's name too: `Clear('PriceList')`

#### Changed
- A value that does not fit its type, like `12,50` in a decimal, is kept and written back as it came; the property is not
  present. Before, it became `0` or the enumeration's first item
- A required element a document lacked is not written back; before, it was made up on save, an amount as `0`. Objects built in
  code still write every required element

#### Fixed
- Reading lost data: after an empty element like `<title/>`; in an element repeated where the schema has it once; in text
  starting with CDATA or a comment, as in `<cbc:ID><![CDATA[INV-1]]></cbc:ID>`; in children of an element whose attributes start
  on a new line
- Reading followed XML's rules loosely: spaces around numbers, raw CR LF line ends, tabs and line ends in attribute values;
  `NaN` and `INF` on 10.3 - 11; a too large `Comp` value
- Writing gave invalid XML: `xs:decimal` with an exponent, `NAN`, an undeclared `xsi:type` prefix, `xml:space` outside Office
- Writing left out: very small numbers set from code, like `1E-20`; a choice member after `SetPresent`; a `[TRequired]` hand-written
  object with a getter
- A member inherited from a type of another namespace was read and written in the inheriting namespace's naming
- The compiler crashed on a hand-written class deriving directly from `TBasite` (F2084, since 1.6.0); three samples did not compile
  on 10.3 and 10.4

### ProRocket (generator)

#### When you regenerate
Units generated by ProRocket 1.6 and earlier work with ProRock 1.7 as they are. A unit regenerated with 1.7 can need these
changes in your code:

- Old type names are `deprecated` aliases until 2.0; Delphi warns where your code uses them
- A member hiding an inherited one takes a trailing `_`, as FHIR's `Meta_`; two schema names of one Delphi name are numbered,
  `Item` and `Item2`. Code using an old name does not compile
- An optional object no longer takes `@`: `Obj.Clear('X')`, not `Clear(@Obj.X)`; its getter never returns nil, test `HasContent`
- A global element of an inline simple type is a value, not a class: BMEcat's `<GENERATOR_INFO>`
- Some unit names changed: GPX 1.1 `Gpx11`, XAdES `Xades` and `Xades141`

#### Added
- Schemas without `targetNamespace`, and "chameleon" includes that join the including namespace
- `xs:redefine`: every GAEB DA XML 3.3 schema generates from its file alone
- A local relative `schemaLocation` is followed (never a URL): HL7 CDA from `CDA_SDTC.xsd` alone, MSBuild from `Microsoft.Build.xsd`
- Namespaces that import each other come out in one unit
- Generated units check ProRock's code level: a warning when regenerating brings something, an error when ProRock is too old
- `--full-type-names` (CLI) keeps the whole XML name in type names

#### Changed
- Units compile about 4 times faster (FHIR, Win64: 53 -> 11-15 s)
- Every optional object is created on first access: a UBL invoice read 73 -> 0.44 ms, 161,839 -> 148 objects
- A schema's naming styles are recognized: most `[TNaming]`, `[TName]` and `[TEnumCaption]` lines are gone
- Type names lose what all the types of one kind share: `CT_Font` -> `TFontCT`, `InvoiceLineType` -> `TInvoiceLineCT`
- Every name collision is resolved by one rule: a schema name meeting an inherited one takes `_`, two schema names a number.
  Before, one of them was dropped, and a name declared twice lost data. Renamed in the units shipped with ProRock: SpreadsheetML's
  attributes `TupleCache2`, `SecurityDescriptor2`, `Odxf2`, DrawingML's `Hue2`, `Sat2`, `Lum2`, XHTML's `Cite2`, `Abbr2`
- "cannot load" says why (the root element is not `xs:schema`, an empty file, not XML)

#### Deprecated
- Type names of units generated before 1.7: aliases until 2.0

#### Fixed
- An attribute group referring to another one lost its attributes: FHIR's XHTML elements get `id`, `class`, `style` and more
- Units that did not compile: XML Schema as a schema's default namespace, a member `GetStatus` next to `Status`, more than 27
  enumerations of one name
- A choice member whose field takes `_` stopped the program at start-up
- The UN/CEFACT code lists of CII failed with a duplicate unit name; they are units of their own now, like `ActionCodeD16A`
- A global element of an inline simple type gave an empty class

## [1.6.0] - 2026-11-02

OOXML and FHIR end to end: an Excel workbook read, edited and written back with everything Office put in it, and a FHIR R4
Bundle of 1,000 Patients read in a tenth of a second. Choice members are created on first access, content the schema does
not describe is kept, mixed content and element order round-trip, repeating simple elements are lists of values, and numbers
are written back exactly. Two new samples show it: an Excel workbook and FHIR resources. Regenerate your units to get it;
code that walks generated objects recursively or takes the address of a choice member needs a small change (see Changed).
Verified on Delphi 10.3 to 13, Win32 and Win64.

### Changed
- Choice members are created on first access, not with their parent. A property that is one alternative of an `xs:choice`
  is now read through a getter: touching it (`Entry.Resource.Patient.Name...`) creates it as before, untouched ones cost
  nothing. A FHIR Bundle of 1,000 Patients: read 11.9 s -> 0.10 s, write 6.7 s -> 0.08 s, free 10.0 s -> 0.05 s - every
  entry pre-created two containers of 146 resources each (18,109 objects) before. Regenerate your units to get it
- `FromXml` returns `False` for malformed content - a tag not closed, crossed tags, an undeclared prefix in kept content.
  It returned `True` before, with what was read up to the error. The object still holds that part
- Code that walks generated objects recursively and stops at `nil` must stop at empty objects instead (`HasContent`): a
  choice member's getter always returns an object, so a walk through a recursive type would not end
- `@Obj.Member` (`Present`, `SetPresent`, `Clear` by address) does not compile for choice members - a property with a
  getter has no address; use the name forms (`IsPresent('patient')`)
- The first access to a choice member creates it: reading one object from several threads at once is not safe for
  untouched choice members
- `FromXml` reads a copy of the text: the caller's string stays as it was. It read a string held only by the caller in
  place before, which changed that string (entities decoded, the rest padded with spaces); `FromXmlInPlace` does that now,
  on request. `CreateFromXml` reads a copy too (it wrote into a literal's constant memory)
- `XmlText` of a mixed element is its leading text node: whitespace before the first child is kept, and setting it replaces
  that text. Inside a mixed element the writer writes no indentation - it would become a part of the text

### Added
- Content the schema does not describe is kept: elements without a property are kept as their exact text (`XmlUnknown`) and
  written back where they were - after the same element, between the same list items - and the document's namespace
  declarations are written back, so prefixes named in values stay declared (`mc:Ignorable="x14ac"`). An Excel workbook read
  and written back keeps Office's extensions (`extLst`, `mc:AlternateContent`, `xr:revisionPtr`). The content of `xs:any`
  from a namespace without generated units is kept the same way
- `[TChoice('Group')]` marks the members of a choice; `Chosen('Group')` returns the present member's object,
  `ChosenProperty('Group')` its property, without creating any member. `Chosen` without a name - the class's only choice
- A typed shortcut per choice group named by its members' common prefix: `Obs.ValueChosen` for FHIR's `value[x]`
  (`valueQuantity`, `valueString`...) instead of `Obs.Chosen('Value')`
- Hand-written classes: an object property with a getter is not pre-created; its field (`f` + the property name) is
  used by the reader and writer, and `TBasite.Lazy` creates it in the getter
- Lists of plain values: a repeating element of a simple type (`<author>Ann</author><author>Bob</author>`) is a
  `TXmliteValueList<T>` - a `TList<T>` of strings, numbers, enumerations or booleans, each value read and written as a
  property of its type would be: `Authors.Author.Add('Ann')`. Such units did not compile before; the OOXML SpreadsheetML and
  DrawingML schemas now generate units that compile unchanged
- A reference to a global element of a simple type (`<xs:element ref="lpstr"/>`) is a value too - a property of its type,
  a value list when it repeats - instead of an element class without a place for its text
- The DocumentProperties sample shows the application's properties (`docProps/app.xml`): the application and the titles of
  the parts, grouped by heading - "Worksheets: Sales, Costs" - read as a value list of `vt:lpstr`
- `FromXmlInPlace(var aXml)`: reads without copying the text - for a large text read once; the read changes `aXml`
- Mixed content: text between child elements (`<p><b>status</b>: final</p>`, a FHIR narrative's XHTML) is kept with the
  children in document order in `XmlContent` and written back as it was. A mixed type gets `[TMixed]`; a repeating choice
  gets `[TOrdered]` - its members' order is kept too (an Excel `<font>`). The typed lists stay as they are; `XmlContent`
  refers to their objects. Reading: `InnerText`, a node's `IsText`, `IsElement<T>`, `ElementAs<T>`, `Name`; building:
  `Add<T>` (the list by the class, in order), `AddText`, `Remove`. `Ordered` and `Mixed` are settings of the class's
  metadata, changeable at run time. Regenerate your units to get it

- The spreadsheet sample: an Excel workbook read into units generated from the SpreadsheetML schemas - sheets, dates,
  formulas and tables shown, cells edited, the workbook written back with everything Excel put in it; Excel opens it and
  recalculates
- The FHIR sample: HL7® FHIR® R4 resources read into units generated from the standard's schemas (146 resource types,
  38,000 lines) - a Bundle listed with each Observation's value (`ValueChosen`), the narrative as text, written back as it
  was; a Bundle of 1,000 resources read and written in about a third of a second each
- Docs: an XML support page - what of XML and XML Schema works, in part, or not yet - Large documents (choices), and Design
  principles

### Removed
- `TXmliteTextElement` and `TXmliteTextNodeString`/`Integer`/`Int64`/`Cardinal`: an element of plain text as an object, never
  generated. Use a string property marked `[TXmliteElement]`, or a value list for a repeating one

### Fixed
- Floating-point values lost precision on write: a Double was written with 15 significant digits, which is not always
  the same number (`0.79998168889431442` in an Excel style came back as `0.799981688894314`), a Single with 7. They are
  written now as the shortest text that reads back the same value - `0.1` stays `0.1`
- The writer no longer declares the namespaces of value types (`xmlns:xs="http://www.w3.org/2001/XMLSchema"` for any
  string): they name nothing in the document
- CDATA sections were read as empty, and every element after one was lost: `<name><![CDATA[a<b]]></name>` reads `a<b` now
  (the text as it is, written back escaped)
- A processing instruction inside an element (`<?app data?>`) lost everything after it; it is skipped now, as comments are.
  Comments and processing instructions holding `<` or `>` no longer upset skipping an unknown element

## [1.5.1] - 2026-10-24

A fix for Delphi 10.3 - lists never freed their items - and faster object creation. Units generated with 1.5.0 work
unchanged, there is nothing to regenerate. Verified on Delphi 10.3 to 13, Win32 and Win64.

### Changed
- Faster object creation: the lists of an object are created without RTTI method calls - about 3x faster for an object
  with lists (create and free), on every Delphi version

### Fixed
- Delphi 10.3: lists did not own their items, so every list item - read from a document or added in code - was never freed.
  `TBasiteList<T>` called a plain `inherited`, which on 10.3 reached `TList<T>.Create` (10.3's `TObjectList<T>` has no
  parameterless constructor). Delphi 10.4 and later were not affected

## [1.5.0] - 2026-10-22

Exact round trips: a document read and written back keeps what its schema describes - values equal to their default, enumeration texts, type
names, the schema's element order - and you can tell an absent value from a default one (`Present`, `SetPresent`, `Clear`). FHIR R4 and the
OOXML SpreadsheetML/DrawingML schemas generate units that compile (OOXML except lists of plain values); unknown elements, such as Office's
own extensions, are still dropped. The units moved to `Source\` - the one setup change. Verified on Delphi 10.3 to 13, Win32 and Win64.
Development of this release was assisted by Claude Code (Anthropic).

### Added
- Presence - absent vs default. A value read from a document is written back also when it equals its default
  (`count="0"`, `<gender value="male"/>`, an Excel fill with only defaults), and you can tell an absent value from a
  default one: `Patient.Present[@Patient.Gender]`. `SetPresent(@Obj.X)` marks a value set in code as present
  (`Count := 0` alone stays "not set": assignments are not seen), `Clear(@Obj.X)` removes a value - its default and absent.
  A property is given by the address of its field-backed property, or by name (`SetPresent('count')`) for one with a
  getter; a wrong one is skipped (`False`), no exception. Every object keeps one 64-bit word of presence bits (more only
  for classes with more than 64 properties)

- Xmlite: `[TName('Account.Coverage')]` on a type or class: its exact XML name, for a name no naming style gives back
- Xmlite: `TXmlite.XmlPosition` - when an element was read, increasing in document order (0: not read)

### Fixed
- ProRocket Lite: type names with dots (XHTML `a.content`, FHIR `Account.Coverage`, hundreds in FHIR) gave Delphi names
  that do not compile (`Ta.contentCT`); a dot now separates words (`TAContentCT`) and the type gets `[TName]` with its
  XML name. Also every type whose name came back wrong from its Delphi name - OPC `CT_CoreProperties` was registered as
  `CTCoreProperties`, Dublin Core `ISO639-2` as `ISO6392`, FHIR `QuantityComparator-list` as `Quantity-Comparator-List`
  (`xsi:type` values and lookups by type name) - gets `[TName]`. Two XML names that give one Delphi name
  (`Account.Coverage` and `AccountCoverage`, or names differing in case only) no longer clash: the second one gets a number
- ProRocket Lite and Xmlite: enumeration values are written with their exact text. One-letter values came out in upper
  case (OOXML `t="s"` written `t="S"`, which Excel rejects), OPC `TargetMode="External"` as `external`; values with
  symbols gave items that do not compile (FHIR `<`, `>=`, `text/cql`), `true` next to `True` an identifier redeclared.
  Items now get a valid name (`cLessEqual`, `mtTextCql`, `tfbTrue2`, `tfbEmpty` for `""`) and `[TEnumCaption]` with the
  exact text where the name does not give it; reading takes the exact text first, then ignoring case
- ProRocket Lite: generated units that did not compile - a class declared before the class it derives from (FHIR:
  `Element`, used by most types); an enumeration longer than Delphi's line limit of 1023 characters (OOXML
  `ST_PresetColorVal`, now wrapped at the unit width); a field with the name of another member (`fScore` for `score` and
  the property `FScore` of `fScore`: now `fScore_`); a member named like one ProRock relies on (OOXML `assign`: now
  `Assign_`, its XML name kept; `Assign`, `Free`, `Create`, `Destroy`, `Clear`, `ToXml`, `FromXml`). FHIR R4 and the
  SpreadsheetML/DrawingML schemas generate units that compile (SpreadsheetML except its lists of simple values)
- ProRocket Lite: the members of a sequence are generated in the schema's order, so documents are written in it - a choice
  or a group reference between elements came after them (FHIR `deceasedBoolean` after `address`; DrawingML shape
  properties: the fill after the line), which validators and Office reject. The XSD classes in
  `ProRock.Xmlite.Schema.Base` follow their schema's order too
- Xmlite: an attribute value with entities (`title="A &amp; B"`) was read with trailing spaces (`'A & B    '`): a start
  tag is read twice and the value was decoded in place
- Xmlite: attribute values were written without escaping - a `<`, `&` or `"` in a value (FHIR `comparator="&lt;="`, a
  kept attribute read with entities) gave invalid XML

### Changed
- **The units moved to `Source\`** - the one setup change of this release: point the search path at `ProRock\Source`
  instead of `ProRock` (`ThirdParty\ProRock\Source;Generated`). No unit is renamed, no `uses` changes; without the new
  path Delphi reports the units as not found. The folder keeps the repository root for the docs, samples and licence files,
  and leaves room for optional pre-generated schemas later
- Xmlite: an optional object created with its parent but absent from the data is no longer written - its required
  attributes made it appear (`<drawing r:id=""/>`); one with only default values, read from the data, no longer vanishes;
  list items and the root are always written (`<fill/>`); a required object element (`[TRequired]`, now generated for
  object elements too) is written also when empty. A child element with a default value no longer makes its absent
  parent appear as an empty `<a></a>`
- Xmlite: a value read from a document stays present when code assigns its default: `Title.XmlValue := ''` writes an
  empty `<dc:title></dc:title>`, 1.4 removed the element. To remove a value, `Clear(@Properties.Title)` (the
  DocumentProperties sample does so for empty fields)
- Xmlite: `Clear` of an Xmlite object also clears its kept content (`XmlText`, `XmlAny`, unknown attributes) - a document
  read into a used object no longer keeps any of the previous one

## [1.4.1] - 2026-10-18

Fixes found by generating the OOXML schemas (SpreadsheetML, DrawingML) and FHIR R4: default values that made every `ToXml`
of a class fail, `xs:boolean` values `1` and `0`, unions that crashed ProRocket Lite or came out wrong, and a crash at
program start with XHTML and FHIR.

### Fixed
- Xmlite: a class with a default value on a type of another unit - in generated units every `xs:boolean`, `xs:int`,
  `xs:double` attribute or element with `default=` - raised `EVariantTypeCastError` on every `ToXml`, also of an untouched
  object: the default was given as text (`[TDefault('false')]`) and compared with the value. ProRock now converts such a
  default into the property's type once, independent of the locale, so units generated by earlier versions work without
  regenerating; ProRocket Lite writes it in its type (`[TDefault(False)]`)
- Xmlite: `xs:boolean` text `1` and `0` (valid XML Schema, written by Excel and in SOAP headers) was read as the default
  value; now `True` and `False` like `true` and `false`
- Xmlite: registering a type whose content holds elements derived from itself - XHTML, where a `span` holds a `span`,
  and with it every FHIR resource (its narrative is XHTML) - raised an access violation at program start
- Xmlite: an `xs:unsignedLong` default above `High(Int64)` lost its digits (`18446744073709551615` became
  `9223372036854775808`)
- ProRocket Lite: unions (`xs:union`) - a simple type holding a value of any of several types. Members named only in
  `memberTypes` crashed the generator (`EArgumentOutOfRangeException`, e.g. OOXML `shared-commonSimpleTypes.xsd`);
  `memberTypes` was read as one type name, so a member named like the union resolved to the union itself (`type
  TPercentageST = type TPercentageST`, an endless loop with a default value, e.g. DrawingML `ST_Percentage`); a union with
  only inline members was left out while properties used it; a local union lost its attribute. A union now always declares
  its type: its only named member's type, otherwise the value as written (`string`)

## [1.4.0] - 2026-10-16

Office documents and a Windows encoding fix: non-ASCII text written to a string on Windows - so every Soapite request
body - came out garbled; fixed. Dublin Core and the OOXML core properties generate clean (substitution group members take
their head's type, text-only mixed content is text, `xsi:type`), shown by a sample that edits the properties of any Office
file; the client certificate from memory; plain-words hints for every problem line in ProRocket Lite. Verified on Delphi
10.3 to 13, Win32 and Win64. Development of this release was assisted by Claude Code (Anthropic).

### Added
- Soapite / HTTP: the client certificate from memory - `THttpTransportNative.ClientCertificateData` (the bytes of a
  PFX/P12 or PEM file: from a database, a resource, a key vault), next to `ClientCertificate` (a file). Either one, not both
  (the call fails with `EInvalidOpException`). Delphi 12 or later, like the file; not on Android, where System.Net uses
  only certificates installed on the device (`ENotSupportedException`). On Linux System.Net hands curl a temporary copy.
  The sample `ProRock.Http.ClientCertificate` makes the call both ways. Requested in issue #1
- ProRocket Lite: a hint for every problem line - what it means and what to do, in plain words, with the full path of the
  file (hover a line); "Copy all", Ctrl+C / Ctrl+A in the messages panel
- ProRocket Lite: the Del key deletes the selected project file
- ProRocket Lite: Dublin Core and OOXML core properties (`docProps/core.xml`) generate clean. A substitution group member
  without a type of its own gets its head's type (`<xs:element name="title" substitutionGroup="dc:any"/>` ->
  `TTitleE = class(TAnyE)`, so `dcterms:created` is a `dc:date` is a `dc:any`); mixed content where no child element can
  occur is text (`XmlValue`, like simpleContent - Dublin Core's SimpleLiteral). Mixed content with child elements and
  elements standing in for their head (a property of the head's type holding any member) are not supported yet
- Sample `ProRock.Xmlite.DocumentProperties`: the core properties of an Office document (.docx, .xlsx, .pptx) opened,
  edited and saved - units generated from the official OPC schemas, the core properties found through the package
  relationships, every other part kept byte for byte; warns before breaking a digital signature
- Xmlite: `TXmlite.SetXsiType(aType)` - an element holds a value of a derived type (`xsi:type`), from a generated class:
  `props.Created.SetXsiType(TW3cdtfCT)` writes `<dcterms:created xsi:type="dcterms:W3CDTF">` (OPC requires it on
  `created` / `modified`). Refuses a class that is not a complex type derived from the element's type

### Changed
- ProRocket Lite / CLI: `duplicate-unit` names the clashing namespaces and files
  (`sources="<uri> <uri>" from="a.xsd b.xsd"`) - every problem line has a `from` now
- ProRocket Lite: the messages panel spans the window width under the preview; project files show their file name
  (`a-part.xsd - urn:a`), so files sharing a namespace can be told apart. Virtual-TreeView 8.5

### Fixed
- Xmlite / Soapite: on Windows, non-ASCII text written to a string came out garbled (`Ё` as `РЃ`) - `ToXml`,
  `TXmlite.ObjectToXml` and so **every Soapite request body**: the UTF-8 bytes were read back with the ANSI code page.
  Writing to a stream or a file was not affected, nor were other platforms. Also the text of generated units (ProRocket)
- Xmlite: the text of mixed content (`XmlText`, e.g. OOXML `cp:keywords`) was read but not written back
- Xmlite: an attribute kept from the document (not in the schema, e.g. `xsi:type`) was written back without its prefix
  declared - invalid XML after a read-modify-write. Its prefix (and an `xsi:type` value's) is declared now, as the
  document had it (`XmlAttributeNamespaces`)
- ProRocket Lite: `<xs:any maxOccurs="0"/>` marked a type as accepting any element, and a group (`xs:sequence`, `xs:choice`,
  a group reference) with `maxOccurs="0"` still brought its elements
- ProRocket Lite: adding or deleting a file dropped the `unresolved-ref` lines of the other files until the next Generate
- ProRocket Lite: with a `duplicate-unit` problem Generate wrote both units into one file (the last one won); it writes
  nothing now, like the CLI

## [1.3.0] - 2026-10-14

The command line and correct namespaces: ProRocket CLI for scripts, build steps and AI coding assistants, with problem
reporting in CLI and GUI; client certificates; the Xmlite writer puts every element and attribute in its namespace (found
with the OASIS WS-Security and ebMS 3.0 schemas, validated against them). Verified on Delphi 10.3 to 13, Win32 and Win64.
Development of this release was assisted by Claude Code (Anthropic).

### Added
- Soapite / HTTP: client certificates (mutual TLS) on `THttpTransportNative` - `ClientCertificate` (a PFX/P12 file; on
  Android the name or fingerprint of an installed certificate) and `ClientCertificatePassword`. A missing file or a wrong
  password fails the call (`sekNetwork` in Soapite) with the System.Net message, never with the password. Needs Delphi 12 or later
  (System.Net of 10.3 ignores the file, of 10.4 and 11 cannot open it): there a call with a certificate raises
  `ENotSupportedException` instead of going out without it. Sample `ProRock.Http.ClientCertificate` (the public test server
  client.badssl.com)
- Sample `ProRock.Soapite.WsSecurity`: a WS-Security UsernameToken with PasswordDigest, Nonce and Timestamp in the
  SOAP header (through `OnRequestHeader`), from units generated from the official OASIS schemas; offline by default
  (prints the request), `-live` against the public Calculator service
- Xmlite: `[TQualified]` - an attribute written with its namespace prefix also in an element of its own namespace (XSD:
  form="qualified", e.g. `wsu:Id` in `wsu:Timestamp`). For hand-written classes; in generated units a reference to a global
  attribute is qualified by its type (see Fixed)
- ProRocket Lite: known names for OASIS WS-Security 1.0 (`ProRock.Xmlite.Schema.WsSecurity`, `.WsSecurityUtility`,
  prefixes `wsse`, `wsu`) and ebMS 3.0, the AS4 message header (`ProRock.Xmlite.Schema.Ebms3`, prefix `eb`); a namespace ending in a file name gets a readable unit name
  (`.../oasis-200401-wss-wssecurity-secext-1.0.xsd` -> `Oasis200401WssWssecuritySecext10`)
- ProRocket CLI (`ProRocketCli.exe`, in the ProRocket Lite zip): the generator from the command line, for scripts, build
  steps and AI coding assistants, with `CLI.md`. Problems are reported instead of passing silently - missing imported
  schemas and includes, names that resolve to nothing, `xs:redefine` - as machine-readable lines (exit code 2), also in
  the GUI; `--strict` writes nothing when there are problems; `--no-timestamp` leaves out the `Generated (UTC)` line, so
  an unchanged schema gives a byte-identical unit; `--version`

### Fixed
- ProRocket Lite: two versioned namespaces of one vendor (`urn:acme:orders:2`, `urn:acme:common:2`) got the same unit name,
  and one unit overwrote the other; a version-only last segment now takes the segment before it (`Orders2`), and two units
  with one name are reported and nothing is written
- Xmlite writer: `xs:any` content of the parent's namespace was written with a prefix that was never declared, and the
  prefixes it used inside were not declared either (e.g. `<wsse:UsernameToken wsu:Id=...>` in `wsse:Security`) - not
  well-formed XML. Such content is now written unprefixed below an unprefixed parent, and every prefix it uses is declared;
  found with the OASIS WS-Security schemas, the result validates against them
- Xmlite writer: element namespaces follow the default namespace in scope - a child is prefixed exactly when its namespace is
  another one. Before, content of another namespace's type was written in the parent's one (`ord:Buyer` of type
  `cmn:PartyType` wrote `<Buyer><Name>` instead of `<Buyer><cmn:Name>`), and so was the content below a prefixed element.
  A property typed with a global declaration (an element class: `xs:element ref`, an attribute type: `xs:attribute ref`)
  now belongs to that declaration's namespace (`<b:BElem>`, was `<BElem>` in the parent's namespace); such attributes are
  qualified. Documents written by earlier versions still read (an element is matched by name when no namespace fits).
  Behavior change for hand-written classes: an element class used as the type of a member puts it in its own namespace.
  Generated units no longer carry `[TNamespace]`/`[TQualified]` on references (derived from the type); global attributes
  are registered before the classes of their namespace
- ProRocket Lite: two attribute references with the same name from different namespaces (ebMS `eb:Messaging`:
  `S11:mustUnderstand` and `S12:mustUnderstand`) became one property - the second replaced the first; now two
  (`MustUnderstandEnvelope`, `MustUnderstandEnvelope12`, both `[TName('mustUnderstand')]`)
- ProRocket CLI: a long problem line could be split by a `generated:` line when stdout and stderr were read together;
  every line is now written and flushed in one piece
- README: the XSD quick start did not compile - `FromXml`/`ToXml` need `ProRock.Xmlite` in `uses` (a class helper)
- README: the SOAP client unit is not the only unit for everything - transport settings need `ProRock.Http`, error kinds
  `ProRock.Soapite`; the default endpoint is the WSDL's `soap:address` (VIES still declares `http://`)

## [1.2.0] - 2026-10-12

Authentication, SOAP headers and solid foundations: HTTP auth and header blocks for Soapite, correct number sizes in Basite,
reading of self-nested data of any depth, no Windows-only code (compiles for Android). Verified on Delphi 10.3 to 13, Win32 and
Win64. Development of this release was assisted by Claude Code (Anthropic).

### Added

- **HTTP authentication** (`ProRock.Http`, for Soapite and future protocol layers)
  - default headers on the transport, sent with every request: `SetHeader` (API keys, ...), `SetBasicAuth` (RFC 7617, UTF-8),
    `SetBearerToken` (OAuth 2.0); a header the request already has wins
  - `THttpTransportNative.UserName`/`Password` answer a server's 401 challenge: Basic, Digest, NTLM, Negotiate
  - credentials never reach `OnRequest`/`OnResponse` or error texts (they only see the XML body)
- **SOAP headers** (`ProRock.Soapite`): `OnRequestHeader` adds header blocks to the request envelope (WS-Addressing,
  WS-Security tokens, ebMS, a service's own headers), `OnResponseHeader` reads the response's header, faults included
- **Non-Windows platforms**: ProRock no longer depends on `Winapi.Windows`. The class meta cache (a pointer in the class's
  VMT) uses `mprotect` on POSIX; where the OS refuses it, the meta is found through the registry instead (correct, slower).
  All ProRock units compile for Android 32/64-bit; running on a device is not verified yet
- `TBasite.AutoInitMaxDepth`: how often one type may occur on a path when nested objects are created with their parent; replaces
  the `cAutoInitMaxDepth` constant. One global value, set it once at startup; clamped to 1..5

### Changed

- **Breaking:** a custom `THttpTransport` overrides `Send` instead of `Execute` (`Execute` adds the default headers, then calls
  `Send`); the compiler reports the old override
- `AutoInitMaxDepth` defaults to 1 (was 2): a self-nested object (e.g. SOAP 1.2 `Subcode` inside `Subcode`) is no longer
  pre-created, it is `nil` until set or read. Set `TBasite.AutoInitMaxDepth := 2` for the old behavior
- **Breaking:** `xs:decimal`, `xs:float` and `xs:double` are generated as `Double` (was `Extended`, which is 10 bytes on Win32
  only): the same values on every platform. Regenerate your units; code relying on `Extended` precision on Win32 changes
- **Breaking:** `xs:unsignedLong` (and `unsignedInt`/`unsignedShort`/`unsignedByte`, derived from it) is generated as `UInt64`
  (was `Int64`): values above `High(Int64)` are read and written. Regenerate your units
- Number text that does not fit a property's type (e.g. `300` for a `Byte`) gives the default value, as invalid text did
- ProRocket Lite: the generated unit header names the version once (`Generated by ProRocket Lite for ProRock 1.2.0`) and
  both only when generator and runtime differ

### Fixed

- Reading self-nested data deeper than the pre-created objects failed (`FromXml` returned `False`), e.g. a SOAP 1.2 fault with
  `Subcode` nested 3 levels deep. The reader now creates the missing objects
- `Clear` raised an access violation on a self-nested object that was not pre-created
- Data properties of hand-written classes: `Byte`, `ShortInt`, `Word`, `SmallInt`, `Cardinal`, `Single`, `Double` (Win32),
  `Currency` and `Comp` values were read and written as `Integer`/`Extended`, giving wrong values and overwriting the
  neighbouring fields; getter/setter methods of these types were called with the wrong type. Each type now uses its own size
  (generated code was not affected: it uses `Int64` and `Extended` only). `Single` is written with its own digits (`0.1`),
  `Currency` without passing through a float
- ProRocket Lite: decimal default values were written into the generated unit in the locale's format (`1,5` on a German
  system, which does not compile)

## [1.1.0] - 2026-10-08

The SOAP release: WSDL in, a typed client out, verified against live services. Development of this release was assisted by
Claude Code (Anthropic).

### Added

- **Soapite** - SOAP client runtime (`ProRock.Soapite`)
  - SOAP 1.1 and SOAP 1.2, with automatic fallback to 1.1 when a service does not declare 1.2
  - `TryCall` never raises for service or network failures: `False` and the reason in a `TSoapiteError` record (no exceptions
    needed); `Call` raises `ESoapiteFault` / `ESoapiteTransport` on top of it
  - SOAP Faults of both versions mapped to `TSoapiteError` (code, 1.2 subcode, reason, actor/node, detail), also when a service
    answers a fault with HTTP 200
  - `OnRequest` / `OnResponse` events with the raw XML for logging and debugging
- **Http** - protocol-agnostic HTTP transport (`ProRock.Http`), System.Net based, replaceable (e.g. a fake transport for tests)
- **Xmlite**
  - XSD simpleContent (text and attributes, no child elements): the `[TXmliteText]` property holds the typed element text,
    whitespace is preserved, text and attributes are written in one line
  - `[TRequired]` attribute: required values are written even when equal to the default (`<intA>0</intA>`)
  - the reserved `xml:` prefix (`xml:lang`, `xml:space`) is bound by definition and never declared
  - members follow the namespace naming; property-level `[TNaming]` and `[TName]`
  - `xs:any` content: registered elements of other namespaces are parsed and written with their own namespace
  - unqualified local elements are matched in their parent's namespace
- **Metamodels**: WSDL 1.1, SOAP 1.1 / 1.2 bindings, SOAP 1.1 / 1.2 envelopes (`ProRock.Xmlite.Schema.*`)
- **Samples**
  - `ProRock.Soapite.Calculator` - a generated client calling a public calculator service (`-soap12`, `-xml` switches)
  - `ProRock.Soapite.CheckVatService` - EU VIES VAT number validation through the generated `TCheckVatService`

### ProRocket Lite 1.1.0 (generator)

- WSDL support: a client unit per `wsdl:service` with `Method` (raises) and `TryMethod` (no exceptions) per operation; the client
  unit re-exports the types its calls need, so it is the only unit to use
- XSD simpleContent generated as an `XmlValue` property (also through extension chains)
- inline (anonymous) complex types with plain sequence / choice / all content are generated; as in XSD, they are not registered
  as namespace components
- `[TRequired]` generated for required attributes and effectively required elements
- referenced attributes of other namespaces (`xml:lang`, `wsdl:required`) get `[TNamespace]`
- enumerations of QNames stay QNames (their prefixes are document-dependent)
- deterministic output: sorted `uses`, stable layout - regenerating an unchanged schema gives an unchanged unit

### Changed

- **ProRocket Lite is free** for any use, including commercial (closed source, its own license; previously a sponsor reward). It is
  distributed with every ProRock release as `ProRocket-Lite.zip`; the generated code belongs to the user
- compatibility verified for this release: tests, samples and every unit built and run on Delphi 10.3, 10.4, 11, 12 and 13.1,
  Win64 and Win32; the Soapite samples now target Win64 as well
- documentation: new README (quick starts for SOAP and XSD), `CONTRIBUTING.md`, issue templates, `SECURITY.md` with private
  vulnerability reporting, `NOTICE` and `THIRD-PARTY-NOTICES.md` (notices of the W3C, IBM and Microsoft schemas behind the
  generated metamodels)
- ProRocket Lite: URN namespaces give their last segment as the unit name (`urn:demo:order` → `ProRock.Xmlite.Schema.Order`,
  previously `...Schema.urndemoorder`). Regenerating such a schema renames the unit
- ProRocket Lite: reserved words in unit names are escaped (`ProRock.Xmlite.Schema.&Inline`)
- generated metamodels regenerated (required members, namespace naming, foreign attribute namespaces)

### Fixed

- Xmlite: an empty-string text node no longer causes an access violation
- Xmlite: `FromXml` on a string literal or a shared string parses a copy (no writes into constant memory)
- Xmlite: a tag's own `xmlns` declaration applies to the tag's name

### Known limitations

- mixed content (text interleaved with child elements) is kept only partially (`XmlText`)
- absent and default values are not distinguished yet (an absent optional enum reads as its first value)
- with `elementFormDefault="unqualified"`, local elements are written in the parent's default namespace
- SOAP rpc/encoded operations are skipped by the generator (listed in the generated unit header)

## [1.0.3] - 2026-01-27

- Xmlite: correct XML name restoration on namespace registration with custom component naming
- Xmlite.Schema: regenerated base XML Schema metamodels - inline complexType classes are no longer registered as namespace
  components; no orphan local types for prohibited attributes; more readable `RegisterNamespace` calls
- Basite: `TUtility.NameWithoutPrefix`; handier `TDictObjectList<K, V>`; `NameAndPrefix` fixed for an empty prefix
- Xmlite: suffix naming (`E`, `CT`, `ST`, ...) instead of postfix; safer namespace registry

## [1.0.2] - 2026-01-10

- Xmlite: `xs:any` elements; single-quoted attribute values; element metadata lookup fix in namespace resolution
- Xmlite.Schema: XML Schema Instance (`xsi`) metamodel; overridden attribute restrictions in complexContent generated correctly

## [1.0.1] - 2026-01-07

- Delphi 10.3+ compatibility
- Xmlite.Schema: xs:simpleType generated as class-local types
- Xmlite: comments inside elements skipped correctly; XML header handling in `ToXml`; empty-URI fallback for element and
  attribute lookup
- Samples: basic Xmlite parsing and serialization demos, namespaces demo (schema, enums, round trip)

## [1.0.0] - 2026-01-02

- First public release: Basite (metadata-driven object model core) and Xmlite (XML parsing and serialization to and from PODOs)

[Unreleased]: https://github.com/VitalyPopov/ProRock/compare/1.7.0...HEAD
[1.7.0]: https://github.com/VitalyPopov/ProRock/compare/1.6.0...1.7.0
[1.6.0]: https://github.com/VitalyPopov/ProRock/compare/1.5.1...1.6.0
[1.5.1]: https://github.com/VitalyPopov/ProRock/compare/1.5.0...1.5.1
[1.5.0]: https://github.com/VitalyPopov/ProRock/compare/1.4.1...1.5.0
[1.4.1]: https://github.com/VitalyPopov/ProRock/compare/1.4.0...1.4.1
[1.4.0]: https://github.com/VitalyPopov/ProRock/compare/1.3.0...1.4.0
[1.3.0]: https://github.com/VitalyPopov/ProRock/compare/1.2.0...1.3.0
[1.2.0]: https://github.com/VitalyPopov/ProRock/compare/1.1.0...1.2.0
[1.1.0]: https://github.com/VitalyPopov/ProRock/compare/1.0.3...1.1.0
[1.0.3]: https://github.com/VitalyPopov/ProRock/compare/1.0.2...1.0.3
[1.0.2]: https://github.com/VitalyPopov/ProRock/compare/1.0.1...1.0.2
[1.0.1]: https://github.com/VitalyPopov/ProRock/compare/1.0.0...1.0.1
[1.0.0]: https://github.com/VitalyPopov/ProRock/releases/tag/1.0.0
