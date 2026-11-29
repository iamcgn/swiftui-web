// `import Dispatch` on wasm (decision 0021): the wasm SDK has no Dispatch module, and packages
// apps pin import it by name (TelemetryDeck, Alamofire, Apollo). WebFoundation's stand-in
// (`DispatchQueue`, groups, semaphores, timer sources, `DispatchData`) is what it means here.
// Apple's Dispatch also declares the queue's Combine scheduler (`DispatchQueue.SchedulerTimeType`
// and `SchedulerOptions` are Dispatch's), so a module that imports Dispatch publicly can use that
// conformance in its public API (swift-dependencies' `mainQueue`). The conformance is WebCombine's
// here; importing its protocol through this module makes WebCombine a public import too.
#if os(WASI)
@_exported import WebFoundation
@_exported import protocol WebCombine.Scheduler
#endif
