// Core Foundation's run loop observers on wasm, which has no Core Foundation (decision 0021).
// Apps watch the main run loop to tell when the main thread is busy: Dime's stall detector adds
// an observer for `.beforeWaiting` and `.afterWaiting` to `CFRunLoopGetMain()` in the common
// modes. The browser's event loop is the only loop here, so `CFRunLoopGetMain()` and
// `CFRunLoopGetCurrent()` are one loop, every mode is that loop, and its turns are the main
// actor's: an added observer hears `.entry` once, then on each turn `.beforeTimers`,
// `.beforeSources` and `.beforeWaiting` once the work queued on the main actor has run, and
// `.afterWaiting` when the loop wakes for its next frame. Observers of one activity hear it
// lowest order first.
#if os(WASI)

/// The stages of a run loop's turn that an observer can hear.
public struct CFRunLoopActivity: OptionSet, Hashable, Sendable {
    public let rawValue: CFOptionFlags
    public init(rawValue: CFOptionFlags) { self.rawValue = rawValue }

    public static let entry = CFRunLoopActivity(rawValue: 1 << 0)
    public static let beforeTimers = CFRunLoopActivity(rawValue: 1 << 1)
    public static let beforeSources = CFRunLoopActivity(rawValue: 1 << 2)
    public static let beforeWaiting = CFRunLoopActivity(rawValue: 1 << 5)
    public static let afterWaiting = CFRunLoopActivity(rawValue: 1 << 6)
    public static let exit = CFRunLoopActivity(rawValue: 1 << 7)
    public static let allActivities = CFRunLoopActivity(rawValue: 0x0FFF_FFFF)
}

/// A run loop mode's name. Every mode is the browser's loop.
public struct CFRunLoopMode: Hashable, Sendable, RawRepresentable {
    public let rawValue: CFString
    public init(rawValue: CFString) { self.rawValue = rawValue }
    public init(_ rawValue: CFString) { self.rawValue = rawValue }

    public static let defaultMode = CFRunLoopMode(rawValue: "kCFRunLoopDefaultMode")
    public static let commonModes = CFRunLoopMode(rawValue: "kCFRunLoopCommonModes")
}

public let kCFRunLoopDefaultMode: CFRunLoopMode! = .defaultMode
public let kCFRunLoopCommonModes: CFRunLoopMode! = .commonModes

/// The main run loop: the browser's event loop. One driver runs its turns on the main actor
/// and tells each activity to the observers that asked for it, lowest order first; observers
/// with the same order hear it in the order they were added.
public final class CFRunLoop: @unchecked Sendable {
    static let main = CFRunLoop()
    private let lock = NSLock()
    private var observers: [ObjectIdentifier: CFRunLoopObserver] = [:]
    private var addedAt: [ObjectIdentifier: UInt64] = [:]
    private var entered: Set<ObjectIdentifier> = []
    private var nextAdd: UInt64 = 0
    private var driving = false

    private init() {}

    func add(_ observer: CFRunLoopObserver) {
        let key = ObjectIdentifier(observer)
        lock.lock()
        guard observers[key] == nil else { lock.unlock(); return }
        observers[key] = observer
        addedAt[key] = nextAdd
        nextAdd += 1
        let start = !driving
        driving = true
        lock.unlock()
        observer._added(to: self)
        if start { Task { @MainActor [self] in await self.drive() } }
    }

    func remove(_ observer: CFRunLoopObserver) {
        let key = ObjectIdentifier(observer)
        lock.lock()
        observers[key] = nil
        addedAt[key] = nil
        entered.remove(key)
        lock.unlock()
    }

    func contains(_ observer: CFRunLoopObserver) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return observers[ObjectIdentifier(observer)] != nil
    }

    /// The observers in calling order, and whether each is hearing the loop for the first time.
    private func turnOrder() -> [(observer: CFRunLoopObserver, entering: Bool)] {
        lock.lock()
        defer { lock.unlock() }
        let sorted = observers.values.sorted { first, second in
            if first.order != second.order { return first.order < second.order }
            return (addedAt[ObjectIdentifier(first)] ?? 0) < (addedAt[ObjectIdentifier(second)] ?? 0)
        }
        return sorted.map { observer in
            let key = ObjectIdentifier(observer)
            return (observer, entered.insert(key).inserted)
        }
    }

    /// Tells `activity` to every observer, after `.entry` to those that haven't heard the loop yet.
    @MainActor private func tell(_ activity: CFRunLoopActivity) {
        let listeners = turnOrder()
        for listener in listeners where listener.entering && contains(listener.observer) {
            listener.observer.hear(.entry)
        }
        for listener in listeners where contains(listener.observer) {
            listener.observer.hear(activity)
        }
    }

    /// Stops driving once no observer is left; an observer added later starts it again.
    private func idle() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if observers.isEmpty { driving = false }
        return !driving
    }

    @MainActor private func drive() async {
        while !idle() {
            // The work already queued on the main actor runs first: the loop is about to sleep.
            await Task.yield()
            tell(.beforeTimers)
            tell(.beforeSources)
            tell(.beforeWaiting)
            if idle() { return }
            try? await Task.sleep(nanoseconds: 16_666_667)
            tell(.afterWaiting)
        }
    }
}

/// An observer of a run loop's turns: its block runs on the main actor for each activity it
/// asked for, until it is invalidated or removed; one that doesn't repeat runs once.
public final class CFRunLoopObserver: @unchecked Sendable {
    let activities: CFRunLoopActivity
    let repeats: Bool
    let order: CFIndex
    private var block: ((CFRunLoopObserver?, CFRunLoopActivity) -> Void)?
    private var valid = true
    private weak var loop: CFRunLoop?
    private let lock = NSLock()

    init(activities: CFOptionFlags, repeats: Bool, order: CFIndex,
         block: ((CFRunLoopObserver?, CFRunLoopActivity) -> Void)?) {
        self.activities = CFRunLoopActivity(rawValue: activities)
        self.repeats = repeats
        self.order = order
        self.block = block
    }

    var isValid: Bool {
        lock.lock()
        defer { lock.unlock() }
        return valid
    }

    /// Lets go of the block and stops hearing the loop.
    func invalidate() {
        lock.lock()
        valid = false
        block = nil
        let owner = loop
        loop = nil
        lock.unlock()
        owner?.remove(self)
    }

    func _added(to runLoop: CFRunLoop) {
        lock.lock()
        loop = runLoop
        lock.unlock()
    }

    /// Runs the block for `activity` if the observer asked for it.
    @MainActor func hear(_ activity: CFRunLoopActivity) {
        guard activities.contains(activity) else { return }
        lock.lock()
        let running = valid ? block : nil
        lock.unlock()
        guard let running else { return }
        running(self, activity)
        if !repeats { invalidate() }
    }
}

public func CFRunLoopGetMain() -> CFRunLoop! { CFRunLoop.main }
public func CFRunLoopGetCurrent() -> CFRunLoop! { CFRunLoop.main }

/// An observer whose block hears `activities` (a `CFRunLoopActivity`'s raw value) once it is
/// added to a run loop.
public func CFRunLoopObserverCreateWithHandler(
    _ allocator: CFAllocator!, _ activities: CFOptionFlags, _ repeats: Bool, _ order: CFIndex,
    _ block: ((CFRunLoopObserver?, CFRunLoopActivity) -> Void)!
) -> CFRunLoopObserver! {
    CFRunLoopObserver(activities: activities, repeats: repeats, order: order, block: block)
}

/// Adds `observer` to the loop; every mode is the browser's loop, and an observer added twice
/// hears each activity once.
public func CFRunLoopAddObserver(_ rl: CFRunLoop!, _ observer: CFRunLoopObserver!, _ mode: CFRunLoopMode!) {
    guard let rl, let observer, observer.isValid else { return }
    rl.add(observer)
}

public func CFRunLoopRemoveObserver(_ rl: CFRunLoop!, _ observer: CFRunLoopObserver!, _ mode: CFRunLoopMode!) {
    guard let rl, let observer else { return }
    rl.remove(observer)
}

public func CFRunLoopContainsObserver(_ rl: CFRunLoop!, _ observer: CFRunLoopObserver!, _ mode: CFRunLoopMode!) -> Bool {
    guard let rl, let observer else { return false }
    return rl.contains(observer)
}

public func CFRunLoopObserverInvalidate(_ observer: CFRunLoopObserver!) { observer?.invalidate() }
public func CFRunLoopObserverIsValid(_ observer: CFRunLoopObserver!) -> Bool { observer?.isValid ?? false }
public func CFRunLoopObserverDoesRepeat(_ observer: CFRunLoopObserver!) -> Bool { observer?.repeats ?? false }
public func CFRunLoopObserverGetActivities(_ observer: CFRunLoopObserver!) -> CFOptionFlags { observer?.activities.rawValue ?? 0 }
public func CFRunLoopObserverGetOrder(_ observer: CFRunLoopObserver!) -> CFIndex { observer?.order ?? 0 }

/// The mode the loop is running in: the browser's loop is always in the default mode.
public func CFRunLoopCopyCurrentMode(_ rl: CFRunLoop!) -> CFRunLoopMode! {
    guard rl != nil else { return nil }
    return .defaultMode
}

/// Asks the loop to wake: the browser's loop runs the main actor's queued work on its own.
public func CFRunLoopWakeUp(_ rl: CFRunLoop!) {}

extension RunLoop {
    /// The run loop as Core Foundation names it.
    public func getCFRunLoop() -> CFRunLoop { CFRunLoop.main }
}

#endif
