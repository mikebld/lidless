import AppKit
import IOKit.pwr_mgt
import LidlessCore
import Observation
import os

@MainActor
@Observable
final class LidController {
    enum Phase {
        case off, ready, awake, yielded
    }

    private static let preferencesKey = "preferences"

    var preferences: Preferences {
        didSet { preferencesChanged(from: oldValue) }
    }
    private(set) var lastEvent: String?
    private(set) var phase = Phase.ready

    @ObservationIgnored private let log = Logger(subsystem: "com.mihaibold.lidless", category: "lid")
    @ObservationIgnored private var session: ClosedLidSession?
    /// Set when control went back to macOS. Stays set until the lid opens.
    @ObservationIgnored private var hasYielded = false
    @ObservationIgnored private var accelerometer: Accelerometer?
    @ObservationIgnored private var connectivityTask: Task<Void, Never>?
    @ObservationIgnored private var idleSleepAssertion = IOPMAssertionID(kIOPMNullAssertionID)
    @ObservationIgnored private var watchdogLifeline: Pipe?

    init() {
        let stored = UserDefaults.standard.data(forKey: Self.preferencesKey)
        preferences = stored.flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
    }

    func start() {
        do {
            watchdogLifeline = try SleepOverrideWatchdog.start()
        } catch {
            lastEvent = "Could not start: \(error.localizedDescription)"
            log.error("Watchdog failed to start: \(error)")
            return
        }
        accelerometer = Accelerometer { [weak self] in self?.received($0) }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.systemWillSleep() }
        }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        tick()
    }

    func stop() {
        endSession()
        LidSleepOverride.set(false)
    }

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private func tick() {
        defer { updatePhase() }
        guard preferences.isEnabled else { return }
        if SystemState.isLidClosed {
            lidIsClosed()
        } else {
            lidIsOpen()
        }
        // powerd rewrites the same kernel flag after wake and on display changes, so keep asserting it.
        if !hasYielded, !LidSleepOverride.set(true) {
            log.error("The kernel rejected the lid sleep override")
        }
    }

    private func updatePhase() {
        let current: Phase = if !preferences.isEnabled { .off }
            else if session != nil { .awake }
            else if hasYielded { .yielded }
            else { .ready }
        if phase != current { phase = current }
    }

    private func lidIsOpen() {
        if session != nil {
            report("Stayed awake until the lid opened")
            endSession()
        }
        hasYielded = false
    }

    private func lidIsClosed() {
        guard !hasYielded else { return }
        if session == nil { beginSession() }
        session?.evaluate(power: SystemState.power, at: now)
        yieldIfReleased()
    }

    private func beginSession() {
        session = ClosedLidSession(preferences: preferences, closedAt: now)
        IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Lidless: lid closed, staying awake" as CFString,
            &idleSleepAssertion
        )
        if preferences.sleepsOnMovement { accelerometer?.start() }
        if preferences.requiresInternet { startConnectivityChecks() }
        if preferences.turnsDisplayOff { SystemState.turnDisplayOffUnlessExternal() }
        log.notice("Lid closed, staying awake")
    }

    private func endSession() {
        session = nil
        accelerometer?.stop()
        connectivityTask?.cancel()
        IOPMAssertionRelease(idleSleepAssertion)
        idleSleepAssertion = IOPMAssertionID(kIOPMNullAssertionID)
    }

    private func startConnectivityChecks() {
        let address = preferences.connectivityURL
        let interval = preferences.connectivityInterval
        connectivityTask = Task { [weak self] in
            while !Task.isCancelled {
                let isOnline = await SystemState.isOnline(checking: address)
                guard !Task.isCancelled, let self else { return }
                session?.recordConnectivity(isOnline: isOnline, at: now)
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    private func received(_ sample: Acceleration) {
        session?.record(sample, at: now)
        yieldIfReleased()
    }

    private func yieldIfReleased() {
        guard let reason = session?.releaseReason else { return }
        report(reason.summary)
        yieldToSystem()
    }

    private func systemWillSleep() {
        if session != nil { report("macOS went to sleep on its own") }
        yieldToSystem()
    }

    private func yieldToSystem() {
        hasYielded = true
        endSession()
        LidSleepOverride.set(false)
    }

    private func preferencesChanged(from old: Preferences) {
        guard preferences != old else { return }
        if let data = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(data, forKey: Self.preferencesKey)
        }
        // A session holds the rules it began with, so restart it under the new ones.
        endSession()
        if !preferences.isEnabled {
            LidSleepOverride.set(false)
        }
        updatePhase()
    }

    private func report(_ event: String) {
        log.notice("\(event, privacy: .public)")
        lastEvent = "\(Date.now.formatted(date: .omitted, time: .shortened)): \(event)"
    }
}

private extension ReleaseReason {
    var summary: String {
        switch self {
        case .moved: "Moved, normal sleep restored"
        case .sensorUnavailable: "No motion sensor data, normal sleep restored"
        case .offline: "Offline, normal sleep restored"
        case .onBattery: "On battery, normal sleep restored"
        case .lowBattery: "Battery low, normal sleep restored"
        }
    }
}
