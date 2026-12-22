#if canImport(SwiftUI)
import Charts
import SwiftUI

public struct ChartPoint: Identifiable, Equatable, Sendable {
    public let date: Date
    public let value: Double

    public var id: Date { date }

    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }
}

/// A value over time. Drag (or hover on the Mac) to read a single point.
/// VoiceOver users get the chart's audio graph from Swift Charts.
public struct PerformanceChart: View {
    private let points: [ChartPoint]
    private let format: (Double) -> String
    @State private var selectedDate: Date?
    @Environment(\.hidesAmounts) private var hidesAmounts

    /// - Parameter format: Turns a value into text with its unit.
    public init(points: [ChartPoint], format: @escaping (Double) -> String) {
        self.points = points
        self.format = format
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(verbatim: caption)
                .font(.nexusCaption.monospacedDigit())
                .foregroundStyle(Color.nexusTextSecondary)
                .accessibilityHidden(true)
            Chart {
                ForEach(points) { point in
                    AreaMark(
                        x: .value("Date", point.date),
                        yStart: .value("Lowest", domain.lowerBound),
                        yEnd: .value("Value", point.value)
                    )
                    .foregroundStyle(LinearGradient(
                        colors: [.nexusAccent.opacity(0.28), .nexusAccent.opacity(0)],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .accessibilityHidden(true)
                    LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                        .foregroundStyle(Color.nexusAccent)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                if let selected {
                    RuleMark(x: .value("Date", selected.date))
                        .foregroundStyle(Color.nexusTextSecondary.opacity(0.5))
                    PointMark(x: .value("Date", selected.date), y: .value("Value", selected.value))
                        .foregroundStyle(Color.nexusTextPrimary)
                }
            }
            .chartYScale(domain: domain)
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel().foregroundStyle(Color.nexusTextSecondary)
                }
            }
            .chartXSelection(value: $selectedDate)
            .frame(height: 180)
        }
        // Even the shape of the line says something about the balance.
        .blur(radius: hidesAmounts ? 14 : 0)
        .accessibilityHidden(hidesAmounts)
        .allowsHitTesting(!hidesAmounts)
    }

    private var selected: ChartPoint? {
        guard let selectedDate else { return nil }
        return points.min {
            abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate))
        }
    }

    private var caption: String {
        guard !hidesAmounts else { return "Hidden" }
        guard let selected else {
            let values = points.map(\.value)
            return "Low \(format(values.min() ?? 0)) · High \(format(values.max() ?? 0))"
        }
        return "\(selected.date.formatted(date: .abbreviated, time: .shortened)) · \(format(selected.value))"
    }

    /// The visible range, with room around the line. A flat line sits in the middle.
    private var domain: ClosedRange<Double> {
        let values = points.map(\.value)
        let low = values.min() ?? 0
        let high = values.max() ?? 0
        let margin = high > low ? (high - low) * 0.12 : max(abs(high) * 0.1, 0.000_000_01)
        return (low - margin)...(high + margin)
    }
}
#endif
