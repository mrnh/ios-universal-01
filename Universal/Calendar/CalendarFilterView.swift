import SwiftUI

/// A sheet listing the user's calendars by account, with a checkmark for each one the week shows.
struct CalendarFilterView: View {
    @Bindable var model: WeekModel
    @Environment(\.dismiss) private var dismiss

    private var accounts: [(name: String, calendars: [CalendarInfo])] {
        var order: [String] = []
        var groups: [String: [CalendarInfo]] = [:]
        for calendarInfo in model.calendars {
            if groups[calendarInfo.account] == nil { order.append(calendarInfo.account) }
            groups[calendarInfo.account, default: []].append(calendarInfo)
        }
        return order.map { ($0, groups[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(accounts, id: \.name) { account in
                    Section(account.name.isEmpty ? String(localized: "Other") : account.name) {
                        ForEach(account.calendars) { calendarInfo in
                            row(for: calendarInfo)
                        }
                    }
                }
            }
            .overlay {
                if model.calendars.isEmpty {
                    ContentUnavailableView("No Calendars", systemImage: "calendar")
                }
            }
            .navigationTitle("Calendars")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if model.isFiltering {
                        Button("Show All") { model.showAllCalendars() }
                            .accessibilityIdentifier("calendars.showAll")
                    } else {
                        Button("Hide All") { model.hideAllCalendars() }
                            .accessibilityIdentifier("calendars.hideAll")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("calendars.done")
                }
            }
        }
    }

    private func row(for calendarInfo: CalendarInfo) -> some View {
        let visible = model.isVisible(calendarInfo)
        return Button {
            model.setVisible(!visible, for: calendarInfo)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: visible ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(calendarInfo.color)
                Text(calendarInfo.title)
                    .foregroundStyle(.primary)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(calendarInfo.title)
        .accessibilityValue(visible ? String(localized: "Shown") : String(localized: "Hidden"))
        .accessibilityAddTraits(visible ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("calendars.row.\(calendarInfo.id)")
    }
}

#Preview {
    CalendarFilterView(model: {
        let model = WeekModel(provider: SampleCalendarProvider(), defaults: UserDefaults(suiteName: "preview")!)
        model.refresh()
        return model
    }())
}
