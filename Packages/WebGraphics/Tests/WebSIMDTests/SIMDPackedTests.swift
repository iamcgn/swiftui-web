// simd's packed vector types (simd/packed.h): the same SIMD types as the aligned ones, as Swift
// imports Apple's, so a packed vector passes where an aligned one is taken. On macOS the names
// are held to Apple's.
import Testing
import WebSIMD
#if canImport(simd)
import simd
#endif

@Suite struct SIMDPackedTests {
    @Test func packedVectorsAreTheSIMDTypes() {
        let packed: WebSIMD.simd_packed_float4 = SIMD4<Float>(1, 2, 3, 4)
        let aligned: WebSIMD.simd_float4 = packed
        #expect(aligned == SIMD4<Float>(1, 2, 3, 4))
        #expect(MemoryLayout<WebSIMD.simd_packed_double2>.size == 16)
        #expect(WebSIMD.simd_packed_uchar64.scalarCount == 64)
        #expect(WebSIMD.simd_packed_long8.scalarCount == 8)
    }

    #if canImport(simd)
    @Test func theNamesAreApples() {
        let ours: [String] = [
            String(describing: WebSIMD.simd_packed_char16.self), String(describing: WebSIMD.simd_packed_short8.self),
            String(describing: WebSIMD.simd_packed_int4.self), String(describing: WebSIMD.simd_packed_float4.self),
            String(describing: WebSIMD.simd_packed_long2.self), String(describing: WebSIMD.simd_packed_double2.self),
        ]
        let apples: [String] = [
            String(describing: simd.simd_packed_char16.self), String(describing: simd.simd_packed_short8.self),
            String(describing: simd.simd_packed_int4.self), String(describing: simd.simd_packed_float4.self),
            String(describing: simd.simd_packed_long2.self), String(describing: simd.simd_packed_double2.self),
        ]
        print("SIMDPACKED ours \(ours) Apple's \(apples)")
        #expect(ours == apples)
    }
    #endif
}
