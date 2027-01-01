import LidlessCore
import SwiftUI

struct PanelView: View {
    @Bindable var controller: LidController
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismiss) private var dismiss
    @State private var power = SystemState.power
    @State private var isOnline: Bool?

    private var preferences: Preferences { controller.preferences }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            VStack(spacing: 0) {
                ConditionRow(icon: "hand.raised", title: "Movement", condition: movement)
                Divider().padding(.leading, 38)
                ConditionRow(icon: "wifi", title: "Internet", condition: internet)
                Divider().padding(.leading, 38)
                ConditionRow(icon: power.isOnAdapter ? "powerplug" : "battery.75percent", title: "Power", condition: battery)
            }
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
            .opacity(preferences.isEnabled ? 1 : 0.45)

            if let event = controller.lastEvent {
                Label(event, systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            footer
        }
        .padding(14)
        .frame(width: 300)
        .task { await refreshPower() }
        .task(id: preferences.connectivityURL) {
            isOnline = await SystemState.isOnline(checking: preferences.connectivityURL)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(controller.phase.title).font(.headline)
                Text(controller.phase.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("Stay awake with lid closed", isOn: $controller.preferences.isEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }

    private var footer: some View {
        HStack {
            Button("Settings…") {
                dismiss()
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            }
            .keyboardShortcut(",")
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .buttonStyle(.borderless)
    }

    private var movement: Condition {
        preferences.sleepsOnMovement ? Condition("Sleeps if moved", .met) : Condition("Ignored", .ignored)
    }

    private var internet: Condition {
        guard preferences.requiresInternet else { return Condition("Ignored", .ignored) }
        return switch isOnline {
        case true?: Condition("Online", .met)
        case false?: Condition("Offline", .unmet)
        case nil: Condition("Checking", .ignored)
        }
    }

    private var battery: Condition {
        let level = "\(Int(power.batteryPercent))%"
        if power.isOnAdapter { return Condition("Plugged in, \(level)", .met) }
        let isAllowed = !preferences.requiresAdapter && power.batteryPercent >= preferences.minimumBatteryPercent
        return Condition("On battery, \(level)", isAllowed ? .met : .unmet)
    }

    private func refreshPower() async {
        while !Task.isCancelled {
            power = SystemState.power
            try? await Task.sleep(for: .seconds(2))
        }
    }
}

private struct Condition {
    enum Status { case met, unmet, ignored }

    let text: String
    let status: Status

    init(_ text: String, _ status: Status) {
        self.text = text
        self.status = status
    }
}

private struct ConditionRow: View {
    let icon: String
    let title: String
    let condition: Condition

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .frame(width: 18)
                .foregroundStyle(.secondary)
            Text(title)
            Spacer()
            Text(condition.text).foregroundStyle(.secondary)
            statusIcon
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var statusIcon: some View {
        switch condition.status {
        case .met: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .unmet: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
        case .ignored: Image(systemName: "minus.circle").foregroundStyle(.tertiary)
        }
    }
}

private extension LidController.Phase {
    var title: String {
        switch self {
        case .off: "Off"
        case .ready: "Ready"
        case .awake: "Staying awake"
        case .yielded: "Normal sleep"
        }
    }

    var detail: String {
        switch self {
        case .off: "Closing the lid sleeps as usual."
        case .ready: "Close the lid and your Mac keeps running."
        case .awake: "The lid is closed and your Mac is running."
        case .yielded: "Open the lid to start again."
        }
    }
}
