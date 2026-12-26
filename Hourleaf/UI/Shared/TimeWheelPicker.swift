import SwiftUI

struct TimeWheelPicker: View {
    @Binding var hours: Int
    @Binding var minutes: Int
    var maximumHours = 99
    var usesDirectHourEntry = false
    var maximumDirectHours = 24 * 366
    var wheelHeight: CGFloat = 150
    var selectionFeedbackEnabled = false

    @State private var selectionFeedback = SelectionHapticFeedback()

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            timeColumn(title: String(localized: "time.hours")) {
                if usesDirectHourEntry {
                    directHourInput
                } else {
                    wheel(
                        title: String(localized: "time.hours"),
                        selection: $hours,
                        values: Array(0...maximumHours)
                    )
                }
            }
            timeColumn(title: String(localized: "time.minutes")) {
                wheel(
                    title: String(localized: "time.minutes"),
                    selection: $minutes,
                    values: Array(0...59)
                )
            }
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .onAppear {
            selectionFeedback.prepare()
        }
    }

    private func timeColumn<Content: View>(
        title: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .accessibilityHidden(true)
            content()
                .frame(height: wheelHeight)
        }
        .frame(maxWidth: .infinity)
    }

    private var directHourInput: some View {
        TextField(String(localized: "time.hours"), value: $hours, format: .number)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .font(.title2.monospacedDigit())
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: 120)
            .accessibilityLabel(String(localized: "time.hours"))
            .accessibilityIdentifier("baselineHoursField")
            .onChange(of: hours) { _, value in
                hours = min(max(0, value), maximumDirectHours)
            }
    }

    private func wheel(title: String, selection: Binding<Int>, values: [Int]) -> some View {
        Picker(title, selection: feedbackSelection(selection)) {
            ForEach(values, id: \.self) { value in
                Text("\(value)").monospacedDigit().tag(value)
            }
        }
        .pickerStyle(.wheel)
        .dynamicTypeSize(.xSmall ... .xxxLarge)
        .accessibilityLabel(title)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .contentShape(Rectangle())
    }

    /// SwiftUI commits the wheel binding after the native wheel settles on the
    /// physical device. Parent-driven resets bypass this binding and stay quiet.
    private func feedbackSelection(_ selection: Binding<Int>) -> Binding<Int> {
        Binding(
            get: { selection.wrappedValue },
            set: { selectedValue in
                let previousValue = selection.wrappedValue
                selection.wrappedValue = selectedValue
                if TimeSelectionFeedbackPreference.shouldRequestFeedback(
                    for: .userInteraction,
                    isEnabled: selectionFeedbackEnabled,
                    previousValue: previousValue,
                    selectedValue: selectedValue
                ) {
                    selectionFeedback.play()
                }
            }
        )
    }
}
