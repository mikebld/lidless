public struct Preferences: Codable, Equatable, Sendable {
    public var isEnabled = true
    public var turnsDisplayOff = true

    public var sleepsOnMovement = true
    public var settleSeconds = 5.0
    public var tiltDegrees = 5.0
    public var shakeThreshold = 0.04
    public var shakeSeconds = 1.5

    public var requiresInternet = true
    public var connectivityURL = "https://captive.apple.com/hotspot-detect.html"
    public var connectivityInterval = 10.0
    public var offlineGraceSeconds = 30.0

    public var requiresAdapter = false
    public var minimumBatteryPercent = 10.0

    public init() {}
}
