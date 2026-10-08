import Foundation

/// Snapshot of the startup volume's capacity.
public struct DiskStatus: Equatable, Sendable {
    public let total: Int64
    /// Space available for "important" usage — what Finder reports, purgeable space included.
    public let available: Int64

    public init(total: Int64, available: Int64) {
        self.total = total
        self.available = available
    }

    public var used: Int64 { max(total - available, 0) }
    public var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    public static func current(volume: URL = URL(fileURLWithPath: "/")) -> DiskStatus? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? volume.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let available = values.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return DiskStatus(total: Int64(total), available: available)
    }
}

public enum DiskHealth: Sendable {
    case healthy, low, critical

    /// `threshold` is the free-space floor the user configured. Critical is half of it.
    public init(available: Int64, threshold: Int64) {
        if available < threshold / 2 { self = .critical }
        else if available < threshold { self = .low }
        else { self = .healthy }
    }
}

public extension Int64 {
    static func gigabytes(_ n: Int) -> Int64 { Int64(n) * 1_000_000_000 }
    static func megabytes(_ n: Int) -> Int64 { Int64(n) * 1_000_000 }

    var formattedBytes: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}

/// A free-space reading, kept so Dustpan can tell how fast the disk is filling up.
public struct DiskSample: Codable, Equatable, Sendable {
    public let date: Date
    public let available: Int64

    public init(date: Date, available: Int64) {
        self.date = date
        self.available = available
    }
}

/// How fast space is being eaten. A threshold alert fires once it's already too late;
/// the rate says "you lost 74 GB in 13 days" while there's still room to act.
public struct DiskTrend: Sendable {
    public let samples: [DiskSample]

    public init(samples: [DiskSample]) {
        self.samples = samples.sorted { $0.date < $1.date }
    }

    /// Bytes consumed per day over `window`. Only drops count, so a cleanup in the middle
    /// doesn't hide what keeps growing. Nil until there's at least a day of data.
    public func dailyConsumption(window: TimeInterval = 7 * 86_400, now: Date = .now) -> Int64? {
        let recent = samples.filter { $0.date >= now.addingTimeInterval(-window) && $0.date <= now }
        guard let first = recent.first, let last = recent.last else { return nil }
        let days = last.date.timeIntervalSince(first.date) / 86_400
        guard days >= 1 else { return nil }
        let consumed = zip(recent, recent.dropFirst()).reduce(Int64(0)) { $0 + max($1.0.available - $1.1.available, 0) }
        return Int64(Double(consumed) / days)
    }

    /// Days until free space drops to `floor` at the current rate. Nil if nothing's being consumed.
    public func daysUntil(_ floor: Int64, available: Int64, now: Date = .now) -> Double? {
        guard let rate = dailyConsumption(now: now), rate > 0 else { return nil }
        return max(Double(available - floor), 0) / Double(rate)
    }

    /// Adds a reading at most once per `minGap`, dropping anything older than `keep`.
    public static func record(_ sample: DiskSample, into samples: [DiskSample],
                              minGap: TimeInterval = 3600, keep: TimeInterval = 14 * 86_400) -> [DiskSample] {
        var result = samples.filter { sample.date.timeIntervalSince($0.date) <= keep }
        if let last = result.last, sample.date.timeIntervalSince(last.date) < minGap { return result }
        result.append(sample)
        return result
    }
}
