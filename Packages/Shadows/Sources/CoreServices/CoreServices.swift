// Apple's `CoreServices` module for wasm: the umbrella that holds Launch Services' type functions
// (`UTTypeCreatePreferredIdentifierForTag`, `UTTypeCopyPreferredTagWithClass` and the tag classes)
// and the `kUTType` names, which iOS's `MobileCoreServices` re-exports. Code that builds for macOS,
// or that imports the umbrella on iOS, imports this one: Alamofire 5's multipart uploads import
// `MobileCoreServices` on iOS and `CoreServices` elsewhere to name a part's MIME type (OldOS). It
// is `MobileCoreServices` here, re-exported whole.
#if os(WASI)
@_exported import MobileCoreServices
#endif
