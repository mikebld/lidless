import Foundation
import IOKit
import IOKit.hid
import LidlessCore

/// The built-in motion sensor of Apple silicon MacBooks. Apple does not document this interface.
@MainActor
final class Accelerometer {
    private static let reportInterval = 20_000
    private nonisolated static let axesOffset = 6
    private nonisolated static let unitsPerG = 65_536.0
    private static let reportCapacity = 256

    private var device: IOHIDDevice?
    private let report = UnsafeMutablePointer<UInt8>.allocate(capacity: reportCapacity)
    private let onSample: (Acceleration) -> Void

    init(onSample: @escaping (Acceleration) -> Void) {
        self.onSample = onSample
    }

    func start() {
        guard device == nil, let service = Self.service(ofClass: "AppleSPUHIDDevice") else { return }
        defer { IOObjectRelease(service) }
        Self.enableReporting()

        guard let device = IOHIDDeviceCreate(kCFAllocatorDefault, service),
              IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess
        else { return }
        self.device = device

        IOHIDDeviceRegisterInputReportCallback(device, report, Self.reportCapacity, { context, _, _, _, _, bytes, length in
            guard let context, let sample = Accelerometer.parse(bytes, length: length) else { return }
            let sensor = Unmanaged<Accelerometer>.fromOpaque(context).takeUnretainedValue()
            // Closing the device inside its own callback crashes IOKit, and onSample may call stop().
            DispatchQueue.main.async { sensor.deliver(sample) }
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    func stop() {
        guard let device else { return }
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        self.device = nil
    }

    private func deliver(_ sample: Acceleration) {
        guard device != nil else { return }
        onSample(sample)
    }

    private static func enableReporting() {
        guard let driver = service(ofClass: "AppleSPUHIDDriver") else { return }
        defer { IOObjectRelease(driver) }
        let settings = ["SensorPropertyReportingState": 1, "SensorPropertyPowerState": 1, "ReportInterval": reportInterval]
        for (key, value) in settings {
            IORegistryEntrySetCFProperty(driver, key as CFString, value as CFNumber)
        }
    }

    private static func service(ofClass name: String) -> io_service_t? {
        guard let matching = IOServiceMatching(name) as NSMutableDictionary? else { return nil }
        matching[kIOPropertyMatchKey] = ["Product": "accel"]
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        return service == IO_OBJECT_NULL ? nil : service
    }

    private nonisolated static func parse(_ bytes: UnsafeMutablePointer<UInt8>, length: CFIndex) -> Acceleration? {
        guard length >= axesOffset + 12 else { return nil }
        let raw = UnsafeRawPointer(bytes)
        func axis(_ index: Int) -> Double {
            Double(raw.loadUnaligned(fromByteOffset: axesOffset + index * 4, as: Int32.self)) / unitsPerG
        }
        return Acceleration(x: axis(0), y: axis(1), z: axis(2))
    }
}
