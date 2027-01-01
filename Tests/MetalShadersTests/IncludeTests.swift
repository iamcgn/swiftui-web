// A Metal file's own headers are read in where its `#include "…"` stands, once per library, so a
// struct a header declares reaches every function that uses it (decision 0031).
import Testing
import MetalShaderTranslator

@Suite struct IncludeTests {
    let headers = [
        "Common.h": "#pragma once\nstruct Paint { float4 colour; };\n#include \"Inner.h\"",
        "Inner.h": "struct Spot { float2 centre; };",
        "shaders/Local.h": "struct Local { float x; };",
    ]

    @Test func aQuotedIncludeIsReadInOncePerLibrary() {
        var included = Set<String>()
        let first = MetalShaderTranslator.inlineIncludes("#include <metal_stdlib>\n#include \"Common.h\"\nfloat a;", headers: headers, included: &included)
        #expect(first.contains("#include <metal_stdlib>"))
        #expect(first.contains("struct Paint") && first.contains("struct Spot"))
        #expect(!first.contains("#include \"Common.h\"") && !first.contains("#include \"Inner.h\""))
        let second = MetalShaderTranslator.inlineIncludes("  #  include \"Common.h\"\nfloat b;", headers: headers, included: &included)
        #expect(!second.contains("struct Paint") && second.contains("float b;"))
        #expect(included == ["Common.h", "Inner.h"])
    }

    @Test func aHeaderIsFoundBesideItsFileThenByName() {
        var included = Set<String>()
        let beside = MetalShaderTranslator.inlineIncludes("#include \"Local.h\"", directory: "shaders", headers: headers, included: &included)
        #expect(beside.contains("struct Local"))
        let byName = MetalShaderTranslator.inlineIncludes("#include \"../include/Inner.h\"", headers: headers, included: &included)
        #expect(byName.contains("struct Spot"))
        let missing = MetalShaderTranslator.inlineIncludes("#include \"Missing.h\"", headers: headers, included: &included)
        #expect(missing == "#include \"Missing.h\"")
    }

    @Test func aStructFromAHeaderTranslates() {
        var included = Set<String>()
        let source = MetalShaderTranslator.inlineIncludes("""
        #include "Common.h"
        struct Out { float4 position [[position]]; };
        vertex Out v(uint vid [[vertex_id]]) { Out o; o.position = float4(0, 0, 0, 1); return o; }
        fragment half4 f(Out in [[stage_in]], constant Paint& paint [[buffer(0)]]) { return half4(paint.colour); }
        """, headers: headers, included: &included)
        let translated = MetalShaderTranslator.translateRender(source)
        #expect(translated.functions.map(\.name).sorted() == ["f", "v"], "\(translated.skipped)")
    }
}
