import Foundation
import IOKit
import IOKit.pwr_mgt

enum LidSleepOverride {
    // kPMSetClamshellSleepState in IOPMLibDefs.h, which the IOKit Swift module does not export.
    private static let setClamshellSleepState: UInt32 = 12

    private static let connection = IOPMFindPowerManagement(mach_port_t(MACH_PORT_NULL))

    @discardableResult
    static func set(_ preventsLidSleep: Bool) -> Bool {
        var input: UInt64 = preventsLidSleep ? 1 : 0
        var outputCount: UInt32 = 0
        return IOConnectCallScalarMethod(
            connection, setClamshellSleepState, &input, 1, nil, &outputCount
        ) == kIOReturnSuccess
    }
}

/// The kernel keeps the override after the process that set it dies, so a crash would leave the Mac
/// unable to sleep inside a bag. This child process notices the app's exit and clears it.
enum SleepOverrideWatchdog {
    static let argument = "--watchdog"

    static func start() throws -> Pipe {
        let lifeline = Pipe()
        let process = Process()
        process.executableURL = Bundle.main.executableURL
        process.arguments = [argument]
        process.standardInput = lifeline
        try process.run()
        return lifeline
    }

    static func runUntilParentExits() {
        for signalNumber in [SIGINT, SIGTERM, SIGHUP] { signal(signalNumber, SIG_IGN) }
        _ = FileHandle.standardInput.readDataToEndOfFile()
        LidSleepOverride.set(false)
    }
}
