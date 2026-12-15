import AppKit
import Darwin

/// One-shot memory release. `purge` drops the file cache and needs an
/// administrator password; it is not installed as a login item or helper.
enum MemoryRelease {
    @discardableResult
    static func purge() -> Bool {
        _ = malloc_zone_pressure_relief(nil, 0)
        let source = "do shell script \"/usr/sbin/purge\" with administrator privileges"
        guard let script = NSAppleScript(source: source) else { return false }
        var error: NSDictionary?
        script.executeAndReturnError(&error)
        return error == nil
    }
}
