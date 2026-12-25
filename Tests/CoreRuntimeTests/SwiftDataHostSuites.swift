// The SwiftData suites that swap the global host storage (`_ModelStore.Host.store`) are nested
// here, so `.serialized` runs them one at a time: two of them in parallel would each save
// through the other's host (a refused save that saves, a store that loads someone else's rows).
import Testing

#if !os(WASI)
@Suite(.serialized) struct SwiftDataHostSuites {}
#endif
