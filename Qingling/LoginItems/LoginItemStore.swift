import AppKit
import Darwin
import Foundation
import Observation
import ServiceManagement

struct LoginEntry: Identifiable, Sendable, Equatable {
    var id: String
    var name: String
    var location: String
    var kind: Kind
    var enabled: Bool
    var toggleable: Bool
    var path: String
    var label: String

    enum Kind: String, Sendable {
        case app
        case agent
        case system
    }
}

private struct SavedLogin: Codable, Sendable {
    var name: String
    var path: String
}

@MainActor
@Observable
final class LoginItemModel {
    var entries: [LoginEntry] = []
    var query = ""
    var scanning = false
    var loaded = false
    var message = ""
    private var gate: ScanGate?

    var apps: [LoginEntry] { filtered(.app) }
    var agents: [LoginEntry] { filtered(.agent) }
    var system: [LoginEntry] { filtered(.system) }

    func scanIfNeeded() {
        guard !loaded else { return }
        scan()
    }

    func scan() {
        gate?.cancel()
        let gate = ScanGate()
        self.gate = gate
        scanning = true
        Task {
            let saved = Self.loadSaved()
            let found = await Task.detached(priority: .utility) {
                LoginProbe.collect(saved: saved, stopped: { gate.isCancelled })
            }.value
            guard !gate.isCancelled else { return }
            entries = found
            scanning = false
            loaded = true
        }
    }

    func toggle(_ id: String) {
        guard let entry = entries.first(where: { $0.id == id }), entry.toggleable else { return }
        switch entry.kind {
        case .agent:
            let uid = getuid()
            let verb = entry.enabled ? "disable" : "enable"
            let code = Shell.status("/bin/launchctl", [verb, "gui/\(uid)/\(entry.label)"])
            if code == 0 {
                flip(id)
                message = ""
            } else {
                message = "没能改这个后台服务，它可能由系统管理"
            }
        case .app:
            if entry.enabled {
                if disableApp(entry) {
                    flip(id)
                    remember(entry, disabled: true)
                    message = ""
                } else {
                    message = "这项由系统管理。可以在「系统设置 › 通用 › 登录项」里关闭"
                    SMAppService.openSystemSettingsLoginItems()
                }
            } else if enableApp(entry) {
                flip(id)
                remember(entry, disabled: false)
                message = ""
            } else {
                message = "没能重新加入登录项。可以在系统设置里打开"
                SMAppService.openSystemSettingsLoginItems()
            }
        case .system:
            break
        }
    }

    private func filtered(_ kind: LoginEntry.Kind) -> [LoginEntry] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entries.filter { entry in
            guard entry.kind == kind else { return false }
            guard !text.isEmpty else { return true }
            return entry.name.lowercased().contains(text)
                || entry.location.lowercased().contains(text)
                || entry.label.lowercased().contains(text)
        }
    }

    private func flip(_ id: String) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].enabled.toggle()
    }

    private func disableApp(_ entry: LoginEntry) -> Bool {
        let name = Shell.escape(entry.name)
        let script = """
        tell application "System Events"
            if exists login item "\(name)" then
                delete login item "\(name)"
                return "ok"
            end if
        end tell
        """
        return Shell.appleScript(script) == "ok"
    }

    private func enableApp(_ entry: LoginEntry) -> Bool {
        guard !entry.path.isEmpty else { return false }
        let path = Shell.escape(entry.path)
        let script = """
        tell application "System Events"
            make login item at end with properties {path:"\(path)", hidden:false}
            return "ok"
        end tell
        """
        return Shell.appleScript(script) == "ok"
    }

    private func remember(_ entry: LoginEntry, disabled: Bool) {
        var saved = Self.loadSaved()
        saved.removeAll { $0.path == entry.path && $0.name == entry.name }
        if disabled, !entry.path.isEmpty {
            saved.append(SavedLogin(name: entry.name, path: entry.path))
        }
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: PrefKey.savedLogins)
        }
    }

    private static func loadSaved() -> [SavedLogin] {
        guard let data = UserDefaults.standard.data(forKey: PrefKey.savedLogins) else { return [] }
        return (try? JSONDecoder().decode([SavedLogin].self, from: data)) ?? []
    }
}

private enum LoginProbe {
    static func collect(saved: [SavedLogin], stopped: () -> Bool) -> [LoginEntry] {
        if stopped() { return [] }
        var entries = agents()
        entries.append(contentsOf: apps(saved: saved))
        entries.append(LoginEntry(
            id: "system-services",
            name: "系统级服务（/Library/LaunchDaemons 等）",
            location: "需要管理员权限，只读显示",
            kind: .system,
            enabled: false,
            toggleable: false,
            path: "",
            label: ""
        ))
        return entries
    }

    private static func agents() -> [LoginEntry] {
        let dir = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/LaunchAgents")
        guard let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return []
        }
        let disabled = disabledLabels()
        var entries: [LoginEntry] = []
        for url in items where url.pathExtension == "plist" {
            guard let data = try? Data(contentsOf: url),
                  let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
            else { continue }
            let label = (plist["Label"] as? String) ?? url.deletingPathExtension().lastPathComponent
            if label.lowercased().contains("qingling") { continue }
            entries.append(LoginEntry(
                id: "agent-" + label,
                name: label,
                location: "~/Library/LaunchAgents",
                kind: .agent,
                enabled: !disabled.contains(label),
                toggleable: true,
                path: url.path,
                label: label
            ))
        }
        return entries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func disabledLabels() -> Set<String> {
        let text = Shell.output("/bin/launchctl", ["print-disabled", "gui/\(getuid())"]) ?? ""
        var labels = Set<String>()
        for line in text.split(separator: "\n") {
            let raw = String(line)
            guard raw.contains("disabled") else { continue }
            let parts = raw.split(separator: "\"")
            if parts.count >= 2 {
                labels.insert(String(parts[1]))
            }
        }
        return labels
    }

    private static func apps(saved: [SavedLogin]) -> [LoginEntry] {
        var entries: [LoginEntry] = []
        var seen = Set<String>()
        if let text = Shell.output("/usr/bin/sfltool", ["dumpbtm"]) {
            for record in parse(text) {
                let type = (record["Type"] ?? "").lowercased()
                if type.contains("daemon") || type.contains("agent") { continue }
                let name = record["Name"] ?? record["Identifier"] ?? ""
                if name.isEmpty { continue }
                let urlText = record["URL"] ?? ""
                let path = urlPath(urlText)
                if path.contains("LaunchAgents") || path.contains("LaunchDaemons") { continue }
                let disposition = (record["Disposition"] ?? "").lowercased()
                let enabled = disposition.contains("enabled")
                let id = "app-" + (record["Identifier"] ?? name)
                if !seen.insert(id).inserted { continue }
                entries.append(LoginEntry(
                    id: id,
                    name: name,
                    location: "登录项",
                    kind: .app,
                    enabled: enabled,
                    toggleable: true,
                    path: path,
                    label: record["Identifier"] ?? ""
                ))
            }
        }
        for item in saved where !entries.contains(where: { $0.path == item.path && $0.name == item.name }) {
            entries.append(LoginEntry(
                id: "saved-" + item.path,
                name: item.name,
                location: "登录项",
                kind: .app,
                enabled: false,
                toggleable: !item.path.isEmpty,
                path: item.path,
                label: ""
            ))
        }
        return entries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func parse(_ text: String) -> [[String: String]] {
        var records: [[String: String]] = []
        var current: [String: String] = [:]
        func flush() {
            if current["Name"] != nil || current["Identifier"] != nil {
                records.append(current)
            }
            current = [:]
        }
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let raw = String(line)
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#") {
                flush()
                continue
            }
            guard let colon = trimmed.firstIndex(of: ":") else { continue }
            let key = trimmed[..<colon].trimmingCharacters(in: .whitespaces)
            let value = trimmed[trimmed.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if !key.isEmpty, !value.isEmpty, !key.contains(" ") || key == "Developer Name" || key == "Executable Path" || key == "Team Identifier" || key == "Parent Identifier" {
                if key != "Developer Name" && key != "Executable Path" && key != "Team Identifier" && key != "Parent Identifier" {
                    current[String(key)] = String(value)
                }
            }
        }
        flush()
        return records
    }

    private static func urlPath(_ text: String) -> String {
        guard text.hasPrefix("file:") else { return text }
        return URL(string: text)?.path ?? text.replacingOccurrences(of: "file://", with: "")
    }
}

private enum Shell {
    static func output(_ launch: String, _ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launch)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard process.terminationStatus == 0 || !data.isEmpty else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func status(_ launch: String, _ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launch)
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus
        } catch {
            return 1
        }
    }

    @MainActor
    static func appleScript(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let result = script.executeAndReturnError(&error)
        if error != nil { return nil }
        return result.stringValue
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}
