import Foundation

/// Time-window deduplicator used by continuous barcode scanning to suppress rapid duplicate emissions.
public struct ScanDeduplicator: Sendable {
    public let interval: TimeInterval
    private var lastSeen: [String: Date] = [:]

    public init(interval: TimeInterval = 1.5) {
        self.interval = max(0, interval)
    }

    /// Returns `true` if `key` has not been emitted within `interval` before `timestamp`, updating its timestamp.
    public mutating func shouldEmit(key: String, at timestamp: Date = Date()) -> Bool {
        if let previous = lastSeen[key], timestamp.timeIntervalSince(previous) < interval {
            return false
        }
        lastSeen[key] = timestamp
        return true
    }

    /// Clears all tracked scan timestamps.
    public mutating func reset() {
        lastSeen.removeAll()
    }
}

/// Deterministic minimum-interval gate for throttling live video frame analysis (such as `LiveTextView`).
public struct FrameThrottle: Sendable {
    public let interval: TimeInterval
    private var lastProcessed: Date = .distantPast

    public init(interval: TimeInterval = 0.45) {
        self.interval = max(0, interval)
    }

    /// Returns `true` when enough time has elapsed since the previous accepted frame, advancing the gate.
    public mutating func shouldProcess(at timestamp: Date = Date()) -> Bool {
        guard timestamp.timeIntervalSince(lastProcessed) >= interval else {
            return false
        }
        lastProcessed = timestamp
        return true
    }

    /// Resets the throttle so the next frame is accepted immediately.
    public mutating func reset() {
        lastProcessed = .distantPast
    }
}
