// `@NSManaged` accessors (Sources/WebCoreData/ManagedAccessors.swift): which property a selector
// names and which signature a property's type encoding gives its accessor. The accessors
// themselves are added through the Objective-C runtime for WebAssembly, which these test runs
// do not have.
import Testing
@testable import WebCoreData

@Suite struct ManagedAccessorTests {
    @Test func selectorsNameTheirProperty() {
        let declared: Set<String> = ["name", "isDone", "URL", "count"]
        let has = { (name: String) in declared.contains(name) }
        #expect(_cdAccessorTarget(selector: "name", hasProperty: has)! == ("name", false))
        #expect(_cdAccessorTarget(selector: "setName:", hasProperty: has)! == ("name", true))
        #expect(_cdAccessorTarget(selector: "isDone", hasProperty: has)! == ("isDone", false))
        #expect(_cdAccessorTarget(selector: "setIsDone:", hasProperty: has)! == ("isDone", true))
        // A property whose name starts with a capital keeps it.
        #expect(_cdAccessorTarget(selector: "setURL:", hasProperty: has)! == ("URL", true))
        // Not a declared property, or not an accessor's shape.
        #expect(_cdAccessorTarget(selector: "title", hasProperty: has) == nil)
        #expect(_cdAccessorTarget(selector: "setTitle:", hasProperty: has) == nil)
        #expect(_cdAccessorTarget(selector: "set:", hasProperty: has) == nil)
        #expect(_cdAccessorTarget(selector: "setName:forKey:", hasProperty: has) == nil)
        #expect(_cdAccessorTarget(selector: "count:", hasProperty: has) == nil)
    }

    @Test func typeEncodingsGiveTheAccessorsSignature() {
        #expect(_CDAccessorKind(attributes: #"T@"NSString",&,N,D"#) == .object)
        #expect(_CDAccessorKind(attributes: "Tq,N,D") == .integer64(unsigned: false))
        #expect(_CDAccessorKind(attributes: "TQ,N,D") == .integer64(unsigned: true))
        #expect(_CDAccessorKind(attributes: "Ts,N,D") == .integer32(unsigned: false))   // Int16
        #expect(_CDAccessorKind(attributes: "Tl,N,D") == .integer32(unsigned: false))   // Int on wasm32
        #expect(_CDAccessorKind(attributes: "TI,N,D") == .integer32(unsigned: true))
        #expect(_CDAccessorKind(attributes: "TB,N,D") == .boolean)
        #expect(_CDAccessorKind(attributes: "Td,N,D") == .double)
        #expect(_CDAccessorKind(attributes: "Tf,N,D") == .float)
        #expect(_CDAccessorKind(attributes: "T{CGPoint=dd},N") == nil)
        #expect(_CDAccessorKind(attributes: "") == nil)

        #expect(_CDAccessorKind.object.methodTypes(setter: false) == "@@:")
        #expect(_CDAccessorKind.object.methodTypes(setter: true) == "v@:@")
        #expect(_CDAccessorKind.integer64(unsigned: false).methodTypes(setter: false) == "q@:")
        #expect(_CDAccessorKind.integer32(unsigned: true).methodTypes(setter: true) == "v@:I")
        #expect(_CDAccessorKind.boolean.methodTypes(setter: true) == "v@:B")
        #expect(_CDAccessorKind.double.methodTypes(setter: false) == "d@:")
    }
}
