import Foundation
import Testing
@testable import LidlessCore

private let flat = Acceleration(x: 0, y: 0, z: -1)
private let plugged = PowerStatus(isOnAdapter: true, batteryPercent: 80)

/// Feeds 50 Hz samples and one tick per second, as the app does.
private struct Simulation {
    var session: ClosedLidSession
    var now = 0.0

    init(_ preferences: Preferences = Preferences()) {
        session = ClosedLidSession(preferences: preferences, closedAt: 0)
    }

    mutating func run(
        seconds: Double,
        power: PowerStatus = plugged,
        sample: (Double) -> Acceleration? = { _ in flat }
    ) {
        for step in 1...Int(seconds * 50) {
            now += 0.02
            if let value = sample(now) { session.record(value, at: now) }
            if step % 50 == 0 { session.evaluate(power: power, at: now) }
        }
    }
}

private func tilted(_ degrees: Double) -> Acceleration {
    let radians = degrees * .pi / 180
    return Acceleration(x: sin(radians), y: 0, z: -cos(radians))
}

@Suite struct ClosedLidSessionTests {
    @Test func staysAwakeWhileStill() {
        var simulation = Simulation()
        simulation.run(seconds: 600)
        #expect(simulation.session.releaseReason == nil)
    }

    @Test func carryingReleases() {
        var simulation = Simulation()
        simulation.run(seconds: 10)
        simulation.run(seconds: 5) { Acceleration(x: 0, y: 0, z: -1 + 0.2 * sin($0 * 2 * .pi * 2)) }
        #expect(simulation.session.releaseReason == .moved)
    }

    @Test func tiltingReleases() {
        var simulation = Simulation()
        simulation.run(seconds: 10)
        simulation.run(seconds: 4) { _ in tilted(20) }
        #expect(simulation.session.releaseReason == .moved)
    }

    @Test func singleDeskBumpIsIgnored() {
        var simulation = Simulation()
        simulation.run(seconds: 10)
        simulation.run(seconds: 0.1) { _ in Acceleration(x: 0.3, y: 0, z: -1.3) }
        simulation.run(seconds: 10)
        #expect(simulation.session.releaseReason == nil)
    }

    @Test func closingTheLidItselfIsIgnored() {
        var simulation = Simulation()
        simulation.run(seconds: 3) { Acceleration(x: 0.3 * sin($0 * 20), y: 0, z: -1) }
        simulation.run(seconds: 30)
        #expect(simulation.session.releaseReason == nil)
    }

    @Test func movementStillGoingAfterSettlingReleases() {
        var simulation = Simulation()
        simulation.run(seconds: 10) { Acceleration(x: 0.3 * sin($0 * 20), y: 0, z: -1) }
        #expect(simulation.session.releaseReason == .moved)
    }

    @Test(arguments: [(5.0, ReleaseReason?.some(.moved)), (30.0, nil)])
    func tiltThresholdIsCustomisable(tiltDegrees: Double, expected: ReleaseReason?) {
        var preferences = Preferences()
        preferences.tiltDegrees = tiltDegrees
        var simulation = Simulation(preferences)
        simulation.run(seconds: 10)
        simulation.run(seconds: 30) { tilted(min($0 - 10, 20)) }
        #expect(simulation.session.releaseReason == expected)
    }

    @Test func missingSensorReleases() {
        var simulation = Simulation()
        simulation.run(seconds: 10) { _ in nil }
        #expect(simulation.session.releaseReason == .sensorUnavailable)
    }

    @Test func motionRuleCanBeDisabled() {
        var preferences = Preferences()
        preferences.sleepsOnMovement = false
        var simulation = Simulation(preferences)
        simulation.run(seconds: 20) { _ in nil }
        #expect(simulation.session.releaseReason == nil)
    }

    @Test func offlineReleasesOnlyAfterGracePeriod() {
        var simulation = Simulation()
        simulation.run(seconds: 10)
        simulation.session.recordConnectivity(isOnline: false, at: simulation.now)
        simulation.run(seconds: 20)
        #expect(simulation.session.releaseReason == nil)
        simulation.run(seconds: 11)
        #expect(simulation.session.releaseReason == .offline)
    }

    @Test func reconnectingResetsGracePeriod() {
        var simulation = Simulation()
        simulation.session.recordConnectivity(isOnline: false, at: 0)
        simulation.run(seconds: 20)
        simulation.session.recordConnectivity(isOnline: true, at: simulation.now)
        simulation.run(seconds: 60)
        #expect(simulation.session.releaseReason == nil)
    }

    @Test func internetRuleCanBeDisabled() {
        var preferences = Preferences()
        preferences.requiresInternet = false
        var simulation = Simulation(preferences)
        simulation.session.recordConnectivity(isOnline: false, at: 0)
        simulation.run(seconds: 120)
        #expect(simulation.session.releaseReason == nil)
    }

    @Test func lowBatteryReleasesOnlyOffAdapter() {
        var simulation = Simulation()
        simulation.run(seconds: 5, power: PowerStatus(isOnAdapter: true, batteryPercent: 5))
        #expect(simulation.session.releaseReason == nil)
        simulation.run(seconds: 2, power: PowerStatus(isOnAdapter: false, batteryPercent: 5))
        #expect(simulation.session.releaseReason == .lowBattery)
    }

    @Test func adapterOnlyReleasesOnBattery() {
        var preferences = Preferences()
        preferences.requiresAdapter = true
        var simulation = Simulation(preferences)
        simulation.run(seconds: 2, power: PowerStatus(isOnAdapter: false, batteryPercent: 90))
        #expect(simulation.session.releaseReason == .onBattery)
    }

    @Test func firstReleaseReasonSticks() {
        var simulation = Simulation()
        simulation.run(seconds: 10)
        simulation.run(seconds: 4) { _ in tilted(20) }
        simulation.run(seconds: 5, power: PowerStatus(isOnAdapter: false, batteryPercent: 1))
        #expect(simulation.session.releaseReason == .moved)
    }
}
