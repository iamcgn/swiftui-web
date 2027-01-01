// Code 128 lives in WebBarcodes, which has no dependencies, so Core Image's barcode generator
// (linked through UIKit into every app) draws it without the rest of this module; it is
// re-exported here for code that reached it through WebFoundationFormats.
@_exported import WebBarcodes
