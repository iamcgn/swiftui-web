// The Mach task queries apps read their memory with (Dime's Sentry setup, memory gauges), which
// Apple's Foundation brings in from Darwin: `task_info` for `TASK_VM_INFO` and
// `MACH_TASK_BASIC_INFO`. A page has one task, itself; its resident size and footprint are the
// memory the program has taken (the heap's end on wasm, the resident pages on Linux).
#if !canImport(Darwin)
#if os(WASI)
import WASILibc
#elseif canImport(Glibc)
import Foundation
import Glibc
#elseif canImport(Musl)
import Foundation
import Musl
#endif

public typealias natural_t = UInt32
public typealias integer_t = Int32
public typealias kern_return_t = Int32
public typealias mach_port_t = natural_t
public typealias task_t = mach_port_t
public typealias task_name_t = mach_port_t
public typealias task_flavor_t = natural_t
public typealias mach_msg_type_number_t = natural_t
public typealias task_info_t = UnsafeMutablePointer<integer_t>
public typealias mach_vm_size_t = UInt64
public typealias mach_vm_address_t = UInt64
public typealias policy_t = Int32

public let KERN_SUCCESS: kern_return_t = 0
public let KERN_INVALID_ARGUMENT: kern_return_t = 4
public let KERN_FAILURE: kern_return_t = 5
public let MACH_TASK_BASIC_INFO: Int32 = 20
public let TASK_VM_INFO: Int32 = 22

/// The task the program runs as.
public let mach_task_self_: mach_port_t = 1
public func mach_task_self() -> mach_port_t { mach_task_self_ }

@frozen public struct time_value_t {
    public var seconds: integer_t
    public var microseconds: integer_t
    public init() { seconds = 0; microseconds = 0 }
    public init(seconds: integer_t, microseconds: integer_t) { self.seconds = seconds; self.microseconds = microseconds }
}

/// `task_vm_info`'s fields in Darwin's order, up to the address range.
@frozen public struct task_vm_info_data_t {
    public var virtual_size: mach_vm_size_t = 0
    public var region_count: integer_t = 0
    public var page_size: integer_t = 0
    public var resident_size: mach_vm_size_t = 0
    public var resident_size_peak: mach_vm_size_t = 0
    public var device: mach_vm_size_t = 0
    public var device_peak: mach_vm_size_t = 0
    public var `internal`: mach_vm_size_t = 0
    public var internal_peak: mach_vm_size_t = 0
    public var external: mach_vm_size_t = 0
    public var external_peak: mach_vm_size_t = 0
    public var reusable: mach_vm_size_t = 0
    public var reusable_peak: mach_vm_size_t = 0
    public var purgeable_volatile_pmap: mach_vm_size_t = 0
    public var purgeable_volatile_resident: mach_vm_size_t = 0
    public var purgeable_volatile_virtual: mach_vm_size_t = 0
    public var compressed: mach_vm_size_t = 0
    public var compressed_peak: mach_vm_size_t = 0
    public var compressed_lifetime: mach_vm_size_t = 0
    public var phys_footprint: mach_vm_size_t = 0
    public var min_address: mach_vm_address_t = 0
    public var max_address: mach_vm_address_t = 0
    public init() {}
}
public typealias task_vm_info = task_vm_info_data_t

@frozen public struct mach_task_basic_info_data_t {
    public var virtual_size: mach_vm_size_t = 0
    public var resident_size: mach_vm_size_t = 0
    public var resident_size_max: mach_vm_size_t = 0
    public var user_time = time_value_t()
    public var system_time = time_value_t()
    public var policy: policy_t = 0
    public var suspend_count: integer_t = 0
    public init() {}
}
public typealias mach_task_basic_info = mach_task_basic_info_data_t

/// Fills `task_info_out` with the asked-for record of the program's task, as Darwin does.
public func task_info(_ target_task: task_name_t, _ flavor: task_flavor_t, _ task_info_out: task_info_t!,
                      _ task_info_outCnt: UnsafeMutablePointer<mach_msg_type_number_t>!) -> kern_return_t {
    guard target_task == mach_task_self_, let out = task_info_out, let count = task_info_outCnt else { return KERN_INVALID_ARGUMENT }
    let resident = mach_vm_size_t(_residentBytes())
    func store<T>(_ value: T) -> kern_return_t {
        let needed = mach_msg_type_number_t(MemoryLayout<T>.size / MemoryLayout<natural_t>.size)
        guard count.pointee >= needed else { return KERN_INVALID_ARGUMENT }
        UnsafeMutableRawPointer(out).storeBytes(of: value, as: T.self)
        count.pointee = needed
        return KERN_SUCCESS
    }
    switch Int32(bitPattern: flavor) {
    case TASK_VM_INFO:
        var info = task_vm_info_data_t()
        info.virtual_size = resident
        info.page_size = integer_t(_pageSize)
        info.resident_size = resident
        info.resident_size_peak = resident
        info.internal = resident
        info.phys_footprint = resident
        info.max_address = resident
        return store(info)
    case MACH_TASK_BASIC_INFO:
        var info = mach_task_basic_info_data_t()
        info.virtual_size = resident
        info.resident_size = resident
        info.resident_size_max = resident
        return store(info)
    default:
        return KERN_FAILURE
    }
}

#if os(WASI)
private let _pageSize = 65_536
/// The heap's end: what the program has grown its linear memory to.
private func _residentBytes() -> Int { Int(bitPattern: sbrk(0)) }
#else
private let _pageSize = Int(sysconf(Int32(_SC_PAGESIZE)))
/// Resident pages, from `/proc/self/statm`'s second field.
private func _residentBytes() -> Int {
    guard let text = try? String(contentsOfFile: "/proc/self/statm", encoding: .utf8),
          let pages = text.split(separator: " ").dropFirst().first.flatMap({ Int($0) }) else { return 0 }
    return pages * _pageSize
}
#endif
#endif
