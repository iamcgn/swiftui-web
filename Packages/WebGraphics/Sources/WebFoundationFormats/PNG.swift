// The PNG reader, DEFLATE and the zlib containers live in WebPNG, which has no dependencies, so a context drawing a
// PNG into caller memory (UIKitWebCore) links them without the rest of this module; they are
// re-exported here for the coders and formats that use them.
@_exported import WebPNG
