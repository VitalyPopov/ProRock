---
icon: lucide/badge-check
hide:
  - toc
---

# Tested schemas

The real schemas ProRock is tested on. Before each release, every schema's units are generated, compared with the expected
result and compiled, and the documents are read and written back.

!!! tip "Your schema is not in the list?"
    Coverage grows through real schemas. Try it: if something does not work, please
    [open an issue](https://github.com/VitalyPopov/ProRock/issues/new/choose).

<!-- table: tests/SchemaTable.py -->

| Schema | Field | Where to see it | Generated lines | Compiles in | Real documents read and written back |
|---|---|---|---:|---:|---:|
| HL7 FHIR R4, all 146 resource types + XHTML for the narratives | healthcare | [sample](samples.md#fhir-resources) | 49,063 | 12 s | 19 |
| HL7 CDA R2 with the SDTC extensions, from `CDA_SDTC.xsd` alone | healthcare | tested only | 9,619 | 2 s | 3 |
| UBL 2.4 (Peppol, XRechnung) | e-invoicing | [sample](samples.md#electronic-invoices) | 42,618 | 15 s | 614 |
| UN/CEFACT CII D16B (ZUGFeRD, Factur-X, XRechnung) | e-invoicing | [sample](samples.md#electronic-invoices) | 9,082 | 2 s | 405 |
| ISO 20022 pain.001.001.09, camt.053.001.08 | banking | tested only | 7,149 | 2 s | 4 |
| BMEcat 2005.2 | product catalogs | tested only | 6,709 | 4 s |  |
| GAEB DA XML 3.3, bill of quantities (X83) | construction | tested only | 4,406 | 2 s |  |
| GPX 1.1 | GPS tracks | tested only | 511 | 1 s |  |
| ECMA-376 SpreadsheetML and DrawingML | Office | built into ProRock, [sample](samples.md#excel-workbook) | 29,463 | 5 s | 32 parts |
| Microsoft's Excel extensions ([MS-XLSX]), all 46 schemas, with the ECMA-376 ones | Office | tested only | 8,642 | 6 s | 77 extension blocks |
| OPC core and extended properties, Dublin Core | Office | built into ProRock, [sample](samples.md#office-document-properties) | 1,718 | 1 s | 12 parts |
| EU VIES VAT service (WSDL) | SOAP | [sample](https://github.com/VitalyPopov/ProRock/tree/main/Samples/ProRock.Soapite.CheckVatService) | 277 | 1 s |  |
| WS-Security 1.0 | SOAP headers | [sample](https://github.com/VitalyPopov/ProRock/tree/main/Samples/ProRock.Soapite.WsSecurity) | 312 | 1 s |  |
| ebMS 3.0 / AS4 headers | SOAP headers | tested only | 467 | 1 s |  |
| SAML 2.0 assertions, protocol, metadata + XML Encryption, XML Signature | single sign-on | tested only | 3,187 | 2 s |  |
| MSBuild project files (`.dproj`), from `Microsoft.Build.xsd` alone | build tools | tested only | 5,131 | 1 s | 5 |
| XML Schema, WSDL 1.1, SOAP 1.1 and 1.2 | the standards | built into ProRock | 4,330 |  |  |

<!-- table end -->

"Compiles in": all the generated units of the schema with the library, Delphi 13, Win64, on one particular machine. Yours will differ,
the order of magnitude will not. Read and write times: [Large documents](large-documents.md).

Besides these, a set of small test schemas holds the corner cases: choices, mixed content, name collisions, type names, missing
files. What of XML and XML Schema is covered construct by construct: [XML support](xml-support.md).
