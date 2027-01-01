import Foundation

public struct Acceleration: Sendable {
    public var x, y, z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    var magnitude: Double { (x * x + y * y + z * z).squareRoot() }

    func distance(to other: Acceleration) -> Double {
        Acceleration(x: x - other.x, y: y - other.y, z: z - other.z).magnitude
    }

    func moved(toward target: Acceleration, by fraction: Double) -> Acceleration {
        Acceleration(
            x: x + (target.x - x) * fraction,
            y: y + (target.y - y) * fraction,
            z: z + (target.z - z) * fraction
        )
    }

    func degrees(to other: Acceleration) -> Double {
        let dot = x * other.x + y * other.y + z * other.z
        let cosine = dot / max(magnitude * other.magnitude, .leastNormalMagnitude)
        return acos(min(max(cosine, -1), 1)) * 180 / .pi
    }
}

/// Separates the steady pull of gravity from the shaking on top of it.
public struct GravityFilter: Sendable {
    private static let smoothing = 0.5

    private(set) var gravity: Acceleration?
    private var lastTime = 0.0

    public init() {}

    /// Returns how far the sample is from gravity, in g.
    public mutating func shaking(in sample: Acceleration, at time: Double) -> Double {
        let previous = gravity ?? sample
        let current = previous.moved(toward: sample, by: 1 - exp(-(time - lastTime) / Self.smoothing))
        gravity = current
        lastTime = time
        return sample.distance(to: current)
    }
}

/// Detects a lift by a lasting change in the direction of gravity, and carrying by sustained shaking.
/// Neither reacts to a single bump of the desk.
struct MotionDetector: Sendable {
    private static let shakingShareThatCounts = 0.5

    private let tiltDegrees: Double
    private let shakeThreshold: Double
    private let shakeSmoothing: Double
    private let settledAt: Double

    private var filter = GravityFilter()
    private var restingGravity: Acceleration?
    private var shakingShare = 0.0
    private var lastTime: Double

    init(preferences: Preferences, startedAt: Double) {
        tiltDegrees = preferences.tiltDegrees
        shakeThreshold = preferences.shakeThreshold
        // Uninterrupted shaking then reaches the 50% share after exactly `shakeSeconds`.
        shakeSmoothing = preferences.shakeSeconds / log(2)
        settledAt = startedAt + preferences.settleSeconds
        lastTime = startedAt
    }

    mutating func detectsMovement(_ sample: Acceleration, at time: Double) -> Bool {
        let elapsed = time - lastTime
        lastTime = time
        let shaking = filter.shaking(in: sample, at: time)
        guard let current = filter.gravity else { return false }

        guard time >= settledAt else { return false }
        guard let resting = restingGravity else {
            restingGravity = current
            return false
        }

        shakingShare += ((shaking > shakeThreshold ? 1 : 0) - shakingShare) * (1 - exp(-elapsed / shakeSmoothing))
        return shakingShare > Self.shakingShareThatCounts || current.degrees(to: resting) > tiltDegrees
    }
}
