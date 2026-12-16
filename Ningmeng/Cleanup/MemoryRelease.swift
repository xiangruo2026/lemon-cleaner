import Darwin
import Foundation

/// One-shot memory release that stays in user space.
/// `/usr/sbin/purge` needs root, and asking for administrator privileges
/// prompts for the password on every click. This follows Lemon's local
/// method: touch a large anonymous mapping so the kernel reclaims cache,
/// then give the pages back. No password and no privileged helper.
enum MemoryRelease {
    @discardableResult
    static func purge() -> Bool {
        _ = malloc_zone_pressure_relief(nil, 0)
        return reclaimByPressure()
    }

    private static func reclaimByPressure() -> Bool {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size
        )
        let kr = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return false }

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let page = UInt64(pageSize == 0 ? 16384 : pageSize)

        let free = UInt64(stats.free_count)
        let inactive = UInt64(stats.inactive_count)
        let purgeable = UInt64(stats.purgeable_count)
        var pages = free + inactive + purgeable
        guard pages > 0 else { return true }

        let physical = ProcessInfo.processInfo.physicalMemory
        let capPages = (physical * 3 / 4) / page
        if capPages > 0, pages > capPages {
            pages = capPages
        }

        let allocSize = pages * page
        guard allocSize > 0, allocSize <= UInt64(Int.max) else { return false }
        let size = Int(allocSize)

        guard let mapped = mmap(nil, size, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0),
              mapped != MAP_FAILED else {
            return false
        }

        let bytes = mapped.assumingMemoryBound(to: UInt8.self)
        var offset = 0
        let step = max(Int(page), 1)
        while offset < size {
            bytes[offset] = 0xAA
            offset += step
        }
        munmap(mapped, size)
        _ = malloc_zone_pressure_relief(malloc_default_zone(), 0)
        return true
    }
}
