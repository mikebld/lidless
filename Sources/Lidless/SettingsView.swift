import LidlessCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var controller: LidController
    @State private var startsAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemError: String?

    var body: some View {
        TabView {
            page { general }.tabItem { Label("General", systemImage: "gearshape") }
            page { movement }.tabItem { Label("Movement", systemImage: "hand.raised") }
            page { internet }.tabItem { Label("Internet", systemImage: "wifi") }
            page { power }.tabItem { Label("Power", systemImage: "battery.75percent") }
        }
        .frame(width: 520)
    }

    private func page(@ViewBuilder content: () -> some View) -> some View {
        Form(content: content)
            .formStyle(.grouped)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var general: some View {
        Section {
            Toggle("Stay awake with lid closed", isOn: $controller.preferences.isEnabled)
            Toggle("Start at login", isOn: $startsAtLogin)
                .onChange(of: startsAtLogin) { _, isOn in setLoginItem(isOn) }
            if let loginItemError {
                Text(loginItemError).foregroundStyle(.red)
            }
            Toggle("Turn display off when the lid closes", isOn: $controller.preferences.turnsDisplayOff)
            Button("Restore Defaults") { controller.preferences = Preferences() }
        }
    }

    private var movement: some View {
        Section {
            Toggle("Allow sleep when moved", isOn: $controller.preferences.sleepsOnMovement)
            Group {
                SettingSlider("Ignore movement after closing", value: $controller.preferences.settleSeconds, in: 1...30, step: 1, unit: "s")
                SettingSlider("Tilt that counts as movement", value: $controller.preferences.tiltDegrees, in: 1...45, step: 1, unit: "°")
                SettingSlider("Shaking that counts as movement", value: $controller.preferences.shakeThreshold, in: 0.01...0.3, step: 0.01, unit: " g", decimals: 2)
                SettingSlider("Shaking must last", value: $controller.preferences.shakeSeconds, in: 0.5...10, step: 0.5, unit: "s", decimals: 1)
                ShakeMeter(threshold: controller.preferences.shakeThreshold)
            }
            .disabled(!controller.preferences.sleepsOnMovement)
        }
    }

    private var internet: some View {
        Section {
            Toggle("Allow sleep when offline", isOn: $controller.preferences.requiresInternet)
            Group {
                SettingSlider("Offline for", value: $controller.preferences.offlineGraceSeconds, in: 0...600, step: 10, unit: "s")
                SettingSlider("Check every", value: $controller.preferences.connectivityInterval, in: 5...120, step: 5, unit: "s")
                TextField("Address to check", text: $controller.preferences.connectivityURL)
            }
            .disabled(!controller.preferences.requiresInternet)
        }
    }

    private var power: some View {
        Section {
            Toggle("Stay awake only on power adapter", isOn: $controller.preferences.requiresAdapter)
            SettingSlider("Allow sleep below battery level", value: $controller.preferences.minimumBatteryPercent, in: 0...100, step: 5, unit: "%")
                .disabled(controller.preferences.requiresAdapter)
        }
    }

    private func setLoginItem(_ isOn: Bool) {
        guard isOn != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            try isOn ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            loginItemError = nil
        } catch {
            loginItemError = error.localizedDescription
            startsAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

private struct SettingSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let unit: String
    let decimals: Int

    init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double, unit: String, decimals: Int = 0) {
        self.title = title
        _value = value
        self.range = range
        self.step = step
        self.unit = unit
        self.decimals = decimals
    }

    var body: some View {
        LabeledContent(title) {
            HStack {
                // Rounding here instead of passing `step` avoids a tick mark for every step.
                Slider(value: Binding(get: { value }, set: { value = ($0 / step).rounded() * step }), in: range)
                Text("\(value, specifier: "%.\(decimals)f")\(unit)")
                    .monospacedDigit()
                    .frame(width: 56, alignment: .trailing)
            }
        }
    }
}
