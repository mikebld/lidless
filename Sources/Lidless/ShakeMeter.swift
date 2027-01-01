import LidlessCore
import SwiftUI

/// Shows live shaking against the chosen threshold, so the threshold can be tuned by nudging the desk.
struct ShakeMeter: View {
    let threshold: Double

    private static let fullScale = 0.3
    private static let peakDecayPerSample = 0.97

    @State private var peak = 0.0
    @State private var filter = GravityFilter()
    @State private var accelerometer: Accelerometer?

    var body: some View {
        LabeledContent("Shaking right now") {
            HStack {
                GeometryReader { geometry in
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(peak > threshold ? Color.orange : .green)
                        .frame(width: position(of: peak, in: geometry))
                    Rectangle()
                        .fill(.primary)
                        .frame(width: 2)
                        .offset(x: position(of: threshold, in: geometry))
                }
                .frame(height: 8)
                Text("\(peak, specifier: "%.2f") g")
                    .monospacedDigit()
                    .frame(width: 56, alignment: .trailing)
            }
        }
        .onAppear(perform: start)
        .onDisappear { accelerometer?.stop() }
    }

    private func position(of value: Double, in geometry: GeometryProxy) -> Double {
        min(value / Self.fullScale, 1) * geometry.size.width
    }

    private func start() {
        let sensor = accelerometer ?? Accelerometer { sample in
            let shaking = filter.shaking(in: sample, at: ProcessInfo.processInfo.systemUptime)
            peak = max(shaking, peak * Self.peakDecayPerSample)
        }
        sensor.start()
        accelerometer = sensor
    }
}
