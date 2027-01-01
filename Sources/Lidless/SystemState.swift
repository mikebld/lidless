import CoreGraphics
import Foundation
import IOKit
import IOKit.ps
import LidlessCore

enum SystemState {
    static var isLidClosed: Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        defer { IOObjectRelease(root) }
        let state = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)
        return state?.takeRetainedValue() as? Bool ?? false
    }

    static var power: PowerStatus {
        let snapshot = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let source = IOPSGetProvidingPowerSourceType(snapshot).takeUnretainedValue() as String
        return PowerStatus(
            isOnAdapter: source == kIOPSACPowerValue,
            batteryPercent: batteryPercent(in: snapshot) ?? 0
        )
    }

    static func turnDisplayOffUnlessExternal() {
        guard !hasExternalDisplay else { return }
        _ = try? Process.run(URL(fileURLWithPath: "/usr/bin/pmset"), arguments: ["displaysleepnow"])
    }

    static func isOnline(checking address: String) async -> Bool {
        guard let url = URL(string: address) else { return false }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 200
    }

    private static func batteryPercent(in snapshot: CFTypeRef) -> Double? {
        let sources = IOPSCopyPowerSourcesList(snapshot).takeRetainedValue() as [CFTypeRef]
        return sources.lazy.compactMap { source in
            let info = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any]
            guard info?[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { return nil }
            return info?[kIOPSCurrentCapacityKey] as? Double
        }.first
    }

    private static var hasExternalDisplay: Bool {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count)
        return displays.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }
}
