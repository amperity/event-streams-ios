import Foundation
import AmperityCore

package final class FileStorageScope: StorageScope, @unchecked Sendable {
    private let file: URL
    private var cache: [String: String]?

    public init(file: URL) {
        self.file = file
    }

    public func getString(_ key: String) -> String? {
        load()[key]
    }

    public func putString(_ key: String, value: String) {
        var values = load()
        values[key] = value
        persist(values)
    }

    public func remove(_ key: String) {
        var values = load()
        guard values.removeValue(forKey: key) != nil else { return }
        persist(values)
    }

    private func load() -> [String: String] {
        if let cache { return cache }
        var values: [String: String] = [:]
        if let text = try? String(contentsOf: file, encoding: .utf8) {
            for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
                if let (key, value) = splitEscaped(String(line)) { values[key] = value }
            }
        }
        cache = values
        return values
    }

    private func persist(_ values: [String: String]) {
        let text = values.keys.sorted()
            .map { "\(escape($0))=\(escape(values[$0]!))" }
            .joined(separator: "\n") + "\n"

        let directory = file.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        do {
            try text.write(to: file, atomically: true, encoding: .utf8)
            cache = values
        } catch {
            cache = nil
        }
    }

    private func escape(_ s: String) -> String {
        var out = ""
        for ch in s {
            switch ch {
            case "\\": out += "\\\\"
            case "=": out += "\\e"
            case "\n": out += "\\n"
            default: out.append(ch)
            }
        }
        return out
    }

    private func unescape(_ ch: Character) -> Character {
        switch ch {
        case "e": return "="
        case "n": return "\n"
        default: return ch
        }
    }

    private func splitEscaped(_ line: String) -> (String, String)? {
        var key = ""
        var index = line.startIndex
        while index < line.endIndex {
            let ch = line[index]
            if ch == "\\", line.index(after: index) < line.endIndex {
                key.append(unescape(line[line.index(after: index)]))
                index = line.index(index, offsetBy: 2)
            } else if ch == "=" {
                let rest = String(line[line.index(after: index)...])
                return (key, unescapeAll(rest))
            } else {
                key.append(ch)
                index = line.index(after: index)
            }
        }
        return nil
    }

    private func unescapeAll(_ s: String) -> String {
        var out = ""
        var index = s.startIndex
        while index < s.endIndex {
            let ch = s[index]
            if ch == "\\", s.index(after: index) < s.endIndex {
                out.append(unescape(s[s.index(after: index)]))
                index = s.index(index, offsetBy: 2)
            } else {
                out.append(ch)
                index = s.index(after: index)
            }
        }
        return out
    }
}
