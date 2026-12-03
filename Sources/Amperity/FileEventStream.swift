import Foundation
import AmperityCore

package final class FileEventStream: EventStream, @unchecked Sendable {
    private let file: URL
    private let lock = NSLock()

    public init(file: URL) {
        self.file = file
    }

    public func append(_ record: String) {
        guard !record.contains("\n"), !record.contains("\r") else { return }
        lock.lock(); defer { lock.unlock() }
        let line = Data((record + "\n").utf8)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: file, options: .atomic)
        }
    }

    public func readAll() -> [String] {
        lock.lock(); defer { lock.unlock() }
        return read()
    }

    public func removeFirst(_ count: Int) {
        guard count > 0 else { return }
        lock.lock(); defer { lock.unlock() }
        replace(with: Array(read().dropFirst(count)))
    }

    public func remove(_ records: Set<String>) {
        guard !records.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        let all = read()
        let remaining = all.filter { !records.contains($0) }
        guard remaining.count != all.count else { return }
        replace(with: remaining)
    }

    public func clear() {
        lock.lock(); defer { lock.unlock() }
        try? FileManager.default.removeItem(at: file)
    }

    public var size: Int {
        lock.lock(); defer { lock.unlock() }
        return read().count
    }

    private func read() -> [String] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        return text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
    }

    private func replace(with remaining: [String]) {
        if remaining.isEmpty {
            try? FileManager.default.removeItem(at: file)
            return
        }
        let text = remaining.joined(separator: "\n") + "\n"
        try? text.write(to: file, atomically: true, encoding: .utf8)
    }
}
