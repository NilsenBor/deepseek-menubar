import Foundation

/// Local balance history: `~/Library/Application Support/DeepSeekBalance/history.json`.
/// Used only for spend estimation; no keys are stored here.
@MainActor
final class BalanceHistory {
    private(set) var points: [BalancePoint] = []

    private let fileURL: URL
    private let maxAge: TimeInterval = 90 * 24 * 60 * 60
    private let maxPoints = 20_000

    init() {
        fileURL = Self.defaultURL()
        load()
    }

    private static func defaultURL() -> URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Library/Application Support")

        return base
            .appendingPathComponent("DeepSeekBalance", isDirectory: true)
            .appendingPathComponent("history.json")
    }

    func load() {
        guard let data = try? Data(contentsOf: fileURL) else {
            points = []
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        points = (try? decoder.decode([BalancePoint].self, from: data)) ?? []
    }

    func append(_ point: BalancePoint) {
        if let last = points.last,
           last.currency == point.currency,
           abs(last.date.timeIntervalSince(point.date)) < 60,
           last.total == point.total,
           last.toppedUp == point.toppedUp,
           last.granted == point.granted {
            return
        }
        points.append(point)
    }

    func trim(now: Date = .now) {
        let cutoff = now.addingTimeInterval(-maxAge)
        points.removeAll { $0.date < cutoff }
        if points.count > maxPoints {
            points.removeFirst(points.count - maxPoints)
        }
    }

    /// Clears the history so spend from different keys/accounts is not mixed.
    func clear() {
        points = []
        try? FileManager.default.removeItem(at: fileURL)
    }

    func save() {
        let directory = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]

        guard let data = try? encoder.encode(points) else { return }
        try? data.write(to: fileURL, options: [.atomic])
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: fileURL.path
        )
    }
}
