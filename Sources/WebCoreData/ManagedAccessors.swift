// `@NSManaged` properties (Docs/elements/CoreData.md): an app's own entity class, written for
// Xcode's Manual/None codegen, declares its properties `@NSManaged`, which leaves their accessors
// to the Objective-C runtime. Core Data adds them when one is first called; here, with the
// Objective-C runtime for WebAssembly (decision 0023), NSManagedObject answers
// `+resolveInstanceMethod:` the same way: for a selector that names one of the class's declared
// properties (`name`, `setName:`) it adds a getter or setter over `value(forKey:)` and
// `setValue(_:forKey:)`. The accessor's signature comes from the property's type encoding, as a
// call with the wrong one traps on wasm: an object (a string, date, number, set or managed
// object, bridged as the compiler bridges an `@objc` property), a 64-bit or 32-bit-or-smaller
// integer, a Boolean, a Float or a Double. Without the runtime `@NSManaged` does not compile,
// and the CoreDataModel plugin's generated accessors stand in for it.
//
// The selector and type parsing below is plain Swift, so it is tested on every platform.

/// The kind of value an `@NSManaged` accessor takes or returns, from the property's type
/// encoding: what decides the accessor's signature.
enum _CDAccessorKind: Equatable {
    /// An object (`@`): strings, dates, numbers, collections and managed objects.
    case object
    /// A 64-bit integer (`q`, `Q`).
    case integer64(unsigned: Bool)
    /// An integer passed as 32 bits (`i`, `l`, `s`, `c` and their unsigned forms; `Int` on wasm32).
    case integer32(unsigned: Bool)
    /// A Boolean (`B`).
    case boolean
    /// A Double (`d`).
    case double
    /// A Float (`f`).
    case float

    /// The kind a property's attributes string (`T@"NSString",&,N,D`, `Tq,N,D`) gives, or nil
    /// for a type no accessor is made for (a structure, a pointer).
    init?(attributes: String) {
        guard attributes.hasPrefix("T"), let code = attributes.dropFirst().first else { return nil }
        switch code {
        case "@": self = .object
        case "q": self = .integer64(unsigned: false)
        case "Q": self = .integer64(unsigned: true)
        case "i", "l", "s", "c": self = .integer32(unsigned: false)
        case "I", "L", "S", "C": self = .integer32(unsigned: true)
        case "B": self = .boolean
        case "d": self = .double
        case "f": self = .float
        default: return nil
        }
    }

    /// The Objective-C type encoding of a getter (`setter` false) or setter of this kind.
    func methodTypes(setter: Bool) -> String {
        let value: String
        switch self {
        case .object: value = "@"
        case .integer64(let unsigned): value = unsigned ? "Q" : "q"
        case .integer32(let unsigned): value = unsigned ? "I" : "i"
        case .boolean: value = "B"
        case .double: value = "d"
        case .float: value = "f"
        }
        return setter ? "v@:" + value : value + "@:"
    }
}

/// What a selector asks of a property: the property's name and whether it sets it. `name`
/// reads `name`; `setName:` sets `name` (or `Name`, when the class declares that and not `name`).
/// `hasProperty` says whether the class declares a property of a name.
func _cdAccessorTarget(selector: String, hasProperty: (String) -> Bool) -> (property: String, setter: Bool)? {
    if selector.hasPrefix("set"), selector.hasSuffix(":"), selector.count > 4,
       !selector.dropLast().contains(":") {
        let capitalized = String(selector.dropFirst(3).dropLast())
        let lowered = capitalized.prefix(1).lowercased() + capitalized.dropFirst()
        if hasProperty(lowered) { return (lowered, true) }
        if hasProperty(capitalized) { return (capitalized, true) }
        return nil
    }
    guard !selector.contains(":"), hasProperty(selector) else { return nil }
    return (selector, false)
}

#if os(WASI) && canImport(ObjectiveC)
import ObjectiveC

extension NSManagedObject {
    /// Adds the accessor of an `@NSManaged` property the first time it is called (or asked
    /// about): a getter or setter over the object's key-value coding, typed by the property.
    @objc open override class func resolveInstanceMethod(_ sel: Selector) -> Bool {
        let selector = String(cString: sel_getName(sel))
        guard let target = _cdAccessorTarget(selector: selector, hasProperty: { class_getProperty(self, $0) != nil }),
              let property = class_getProperty(self, target.property),
              let attributes = property_getAttributes(property),
              let kind = _CDAccessorKind(attributes: String(cString: attributes)) else {
            return super.resolveInstanceMethod(sel)
        }
        let imp = target.setter ? _cdSetter(kind) : _cdGetter(kind)
        return kind.methodTypes(setter: target.setter).withCString { class_addMethod(self, sel, imp, $0) }
    }
}

/// The property a call of an accessor reads or sets, from its selector.
private func _cdKey(_ object: NSManagedObject, _ sel: Selector) -> String {
    let selector = String(cString: sel_getName(sel))
    return _cdAccessorTarget(selector: selector, hasProperty: { class_getProperty(type(of: object), $0) != nil })?.property ?? selector
}

/// A value set through an accessor as the Swift value key-value coding stores: a bridged
/// string, number or boxed value back to itself (a managed object stays an object).
private func _cdUnbridged(_ object: AnyObject?) -> Any? {
    guard let object else { return nil }
    if object is NSManagedObject { return object }
    guard let bridged = object as? NSObject else { return object }
    return AnyHashable._unconditionallyBridgeFromObjectiveC(bridged).base
}

private typealias _CDObjectGetter = @convention(c) (NSManagedObject, Selector) -> Unmanaged<AnyObject>?
private typealias _CDObjectSetter = @convention(c) (NSManagedObject, Selector, AnyObject?) -> Void
private typealias _CDInt64Getter = @convention(c) (NSManagedObject, Selector) -> Int64
private typealias _CDInt64Setter = @convention(c) (NSManagedObject, Selector, Int64) -> Void
private typealias _CDInt32Getter = @convention(c) (NSManagedObject, Selector) -> Int32
private typealias _CDInt32Setter = @convention(c) (NSManagedObject, Selector, Int32) -> Void
private typealias _CDBoolGetter = @convention(c) (NSManagedObject, Selector) -> Bool
private typealias _CDBoolSetter = @convention(c) (NSManagedObject, Selector, Bool) -> Void
private typealias _CDDoubleGetter = @convention(c) (NSManagedObject, Selector) -> Double
private typealias _CDDoubleSetter = @convention(c) (NSManagedObject, Selector, Double) -> Void
private typealias _CDFloatGetter = @convention(c) (NSManagedObject, Selector) -> Float
private typealias _CDFloatSetter = @convention(c) (NSManagedObject, Selector, Float) -> Void

/// The getter for a kind: it reads the property's value and returns it as the kind's type (an
/// object autoreleased, as a compiled `@objc` getter returns one; a missing number as 0).
private func _cdGetter(_ kind: _CDAccessorKind) -> IMP {
    switch kind {
    case .object:
        let getter: _CDObjectGetter = { object, sel in
            guard let value = object.value(forKey: _cdKey(object, sel)) else { return nil }
            return Unmanaged<AnyObject>.passRetained(_webObject(value)).autorelease()
        }
        return unsafeBitCast(getter, to: IMP.self)
    case .integer64(let unsigned):
        let getter: _CDInt64Getter = unsigned
            ? { object, sel in Int64(bitPattern: UInt64(truncatingIfNeeded: _cdInt64(object.value(forKey: _cdKey(object, sel))) ?? 0)) }
            : { object, sel in _cdInt64(object.value(forKey: _cdKey(object, sel))) ?? 0 }
        return unsafeBitCast(getter, to: IMP.self)
    case .integer32:
        let getter: _CDInt32Getter = { object, sel in
            Int32(truncatingIfNeeded: _cdInt64(object.value(forKey: _cdKey(object, sel))) ?? 0)
        }
        return unsafeBitCast(getter, to: IMP.self)
    case .boolean:
        let getter: _CDBoolGetter = { object, sel in (_cdInt64(object.value(forKey: _cdKey(object, sel))) ?? 0) != 0 }
        return unsafeBitCast(getter, to: IMP.self)
    case .double:
        let getter: _CDDoubleGetter = { object, sel in _cdDouble(object.value(forKey: _cdKey(object, sel))) ?? 0 }
        return unsafeBitCast(getter, to: IMP.self)
    case .float:
        let getter: _CDFloatGetter = { object, sel in Float(_cdDouble(object.value(forKey: _cdKey(object, sel))) ?? 0) }
        return unsafeBitCast(getter, to: IMP.self)
    }
}

/// The setter for a kind: it sets the property to the value it is given (an object unbridged;
/// an unsigned 32-bit integer read as unsigned), through key-value coding, so a relationship's
/// inverse follows and the change is tracked.
private func _cdSetter(_ kind: _CDAccessorKind) -> IMP {
    switch kind {
    case .object:
        let setter: _CDObjectSetter = { object, sel, value in object.setValue(_cdUnbridged(value), forKey: _cdKey(object, sel)) }
        return unsafeBitCast(setter, to: IMP.self)
    case .integer64(let unsigned):
        let setter: _CDInt64Setter = unsigned
            ? { object, sel, value in object.setValue(UInt64(bitPattern: value), forKey: _cdKey(object, sel)) }
            : { object, sel, value in object.setValue(value, forKey: _cdKey(object, sel)) }
        return unsafeBitCast(setter, to: IMP.self)
    case .integer32(let unsigned):
        let setter: _CDInt32Setter = unsigned
            ? { object, sel, value in object.setValue(Int64(UInt32(bitPattern: value)), forKey: _cdKey(object, sel)) }
            : { object, sel, value in object.setValue(Int64(value), forKey: _cdKey(object, sel)) }
        return unsafeBitCast(setter, to: IMP.self)
    case .boolean:
        let setter: _CDBoolSetter = { object, sel, value in object.setValue(value, forKey: _cdKey(object, sel)) }
        return unsafeBitCast(setter, to: IMP.self)
    case .double:
        let setter: _CDDoubleSetter = { object, sel, value in object.setValue(value, forKey: _cdKey(object, sel)) }
        return unsafeBitCast(setter, to: IMP.self)
    case .float:
        let setter: _CDFloatSetter = { object, sel, value in object.setValue(Double(value), forKey: _cdKey(object, sel)) }
        return unsafeBitCast(setter, to: IMP.self)
    }
}
#endif
