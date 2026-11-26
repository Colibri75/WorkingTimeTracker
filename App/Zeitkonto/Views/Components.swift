import SwiftUI
import ZeitkontoCore

// MARK: - Karte

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }
}

// MARK: - Saldo

extension Double {
    /// Farbe für einen Saldo in Minuten.
    var saldoColor: Color {
        let value = Int(self.rounded())
        if value > 0 { return .green }
        if value < 0 { return .red }
        return .secondary
    }
}

struct SaldoPill: View {
    let minutes: Double

    var body: some View {
        Text(Format.saldo(minutes))
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(minutes.saldoColor)
            .background(minutes.saldoColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Zeitscheibe

/// Kreis über 12 Stunden: Arbeit, Teil-Abwesenheit und Pause als Abschnitte, Soll als Strich.
struct DayDial: View {
    let workMinutes: Double
    let partialMinutes: Double
    let pauseMinutes: Double
    let targetMinutes: Double
    let label: String
    let value: String
    let caption: String

    private let scale = 720.0
    private let lineWidth = 16.0

    var body: some View {
        ZStack {
            Circle().stroke(Color(.systemGray5), lineWidth: lineWidth)
            arc(from: 0, length: workMinutes, color: .accentColor)
            arc(from: workMinutes, length: partialMinutes, color: .accentColor.opacity(0.4))
            arc(from: workMinutes + partialMinutes, length: pauseMinutes, color: .orange)
            if targetMinutes > 0 {
                Capsule()
                    .fill(Color.primary)
                    .frame(width: 3, height: 28)
                    .offset(y: -96)
                    .rotationEffect(.degrees(min(targetMinutes, scale) / scale * 360))
            }
            VStack(spacing: 0) {
                Text(label).font(.footnote).foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(caption).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .padding(lineWidth / 2)
        .frame(width: 208, height: 208)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(value) Stunden, \(caption)")
    }

    private func arc(from start: Double, length: Double, color: Color) -> some View {
        let from = min(max(start, 0), scale) / scale
        let to = min(max(start + length, 0), scale) / scale
        return Circle()
            .trim(from: from, to: max(from, to))
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
            .rotationEffect(.degrees(-90))
    }
}

// MARK: - Regler-Karte

struct SliderCard: View {
    let title: String
    let valueText: String
    let tint: Color
    @Binding var value: Int
    let range: ClosedRange<Int>
    let scaleLabels: [String]
    /// Wird aufgerufen, wenn der Finger den Regler loslässt.
    let onCommit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Text(valueText)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(tint)
            }
            Slider(
                value: Binding(get: { Double(value) }, set: { value = Int($0) }),
                in: Double(range.lowerBound)...Double(range.upperBound),
                step: 5,
                onEditingChanged: { editing in if !editing { onCommit() } }
            )
            .tint(tint)
            .accessibilityLabel(title)
            .accessibilityValue(valueText)
            HStack {
                ForEach(Array(scaleLabels.enumerated()), id: \.offset) { index, label in
                    Text(label)
                    if index < scaleLabels.count - 1 { Spacer() }
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
        .card()
    }
}

// MARK: - Bindings

extension Binding where Value == Int {
    /// Minuten seit Mitternacht als Uhrzeit für einen DatePicker.
    func asTimeOfDay() -> Binding<Date> {
        Binding<Date>(
            get: {
                Calendar.current.date(bySettingHour: wrappedValue / 60, minute: wrappedValue % 60,
                                      second: 0, of: .now) ?? .now
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }
}

extension Binding where Value == LocalDate {
    func asDate() -> Binding<Date> {
        Binding<Date>(get: { wrappedValue.date() }, set: { wrappedValue = LocalDate($0) })
    }
}
