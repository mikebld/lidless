public struct PowerStatus: Sendable {
    public let isOnAdapter: Bool
    public let batteryPercent: Double

    public init(isOnAdapter: Bool, batteryPercent: Double) {
        self.isOnAdapter = isOnAdapter
        self.batteryPercent = batteryPercent
    }
}

public enum ReleaseReason: Sendable {
    case moved, sensorUnavailable, offline, onBattery, lowBattery
}

/// Decides, from lid close until lid open, when to hand control back to the normal macOS sleep behaviour.
/// The first reason sticks: once released, the Mac is not kept awake again until the lid opens.
public struct ClosedLidSession: Sendable {
    private static let sensorTimeout = 3.0

    public private(set) var releaseReason: ReleaseReason?

    private let preferences: Preferences
    private var motion: MotionDetector
    private var lastSampleAt: Double
    private var offlineSince: Double?

    public init(preferences: Preferences, closedAt: Double) {
        self.preferences = preferences
        motion = MotionDetector(preferences: preferences, startedAt: closedAt)
        lastSampleAt = closedAt
    }

    public mutating func record(_ acceleration: Acceleration, at time: Double) {
        lastSampleAt = time
        if motion.detectsMovement(acceleration, at: time), preferences.sleepsOnMovement {
            release(.moved)
        }
    }

    public mutating func recordConnectivity(isOnline: Bool, at time: Double) {
        offlineSince = isOnline ? nil : offlineSince ?? time
    }

    public mutating func evaluate(power: PowerStatus, at time: Double) {
        if preferences.sleepsOnMovement, time - lastSampleAt > Self.sensorTimeout {
            release(.sensorUnavailable)
        }
        if preferences.requiresInternet, let offlineSince,
           time - offlineSince >= preferences.offlineGraceSeconds {
            release(.offline)
        }
        guard !power.isOnAdapter else { return }
        if preferences.requiresAdapter { release(.onBattery) }
        if power.batteryPercent < preferences.minimumBatteryPercent { release(.lowBattery) }
    }

    private mutating func release(_ reason: ReleaseReason) {
        releaseReason = releaseReason ?? reason
    }
}
