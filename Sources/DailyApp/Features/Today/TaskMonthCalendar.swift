import SwiftUI

struct TaskMonthCalendar: View {
    @Binding var selection: Date
    let minimumDate: Date

    @State private var month: Date
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale

    init(selection: Binding<Date>, minimumDate: Date) {
        _selection = selection
        self.minimumDate = minimumDate
        _month = State(initialValue: selection.wrappedValue)
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                monthButton(-1, symbol: "chevron.left", label: "上个月")
                    .disabled(calendar.isDate(month, equalTo: minimumDate, toGranularity: .month))
                Spacer()
                Text(month.formatted(.dateTime.year().month(.wide).locale(locale)))
                    .font(.headline)
                Spacer()
                monthButton(1, symbol: "chevron.right", label: "下个月")
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
                ForEach(0..<7) { index in
                    Text(calendar.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + index) % 7])
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(height: 22)
                        .accessibilityHidden(true)
                }

                ForEach(days, id: \.self) { day in
                    if calendar.isDate(day, equalTo: month, toGranularity: .month) {
                        dayButton(day)
                    } else {
                        Color.clear.frame(height: 30).accessibilityHidden(true)
                    }
                }
            }
        }
    }

    private var days: [Date] {
        guard let startOfMonth = calendar.dateInterval(of: .month, for: month)?.start,
              let startOfWeek = calendar.dateInterval(of: .weekOfMonth, for: startOfMonth)?.start
        else { return [] }

        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: startOfWeek) }
    }

    private func monthButton(_ step: Int, symbol: String, label: String) -> some View {
        Button {
            if let start = calendar.dateInterval(of: .month, for: month)?.start,
               let next = calendar.date(byAdding: .month, value: step, to: start) {
                month = next
            }
        } label: {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .frame(width: 30, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }

    private func dayButton(_ day: Date) -> some View {
        let selected = calendar.isDate(day, inSameDayAs: selection)
        let today = calendar.isDate(day, inSameDayAs: minimumDate)
        let disabled = day < calendar.startOfDay(for: minimumDate)

        return Button {
            selection = day
        } label: {
            Text(day.formatted(.dateTime.day().locale(locale)))
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(selected ? Color(nsColor: .windowBackgroundColor) : disabled ? .secondary : .primary)
                .frame(width: 30, height: 30)
                .background(selected ? ColorTokens.accent : .clear, in: Circle())
                .overlay {
                    if today && !selected {
                        Circle().strokeBorder(ColorTokens.accent)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(TaskCalendarDayButtonStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1)
        .accessibilityLabel(day.formatted(.dateTime.year().month().day().weekday().locale(locale)))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(today ? "今天" : "")
    }
}

private struct TaskCalendarDayButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? ColorTokens.accentSoft : .clear, in: Circle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.91 : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(
                reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }
}
