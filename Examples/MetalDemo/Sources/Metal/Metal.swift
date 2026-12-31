// Apple's `Metal` for this app: the types and the page's GPU. Shadows' module would read the same.
#if os(WASI)
@_exported import WebGPUMetal

/// The page's GPU, or nil in a browser without WebGPU (`_metalUnavailableReason` says why). This
/// module's own hides WebMetal's, which is nil.
public func MTLCreateSystemDefaultDevice() -> (any MTLDevice)? { _WebGPUDevice.shared }
public func MTLCopyAllDevices() -> [any MTLDevice] { _WebGPUDevice.shared.map { [$0] } ?? [] }
#endif
