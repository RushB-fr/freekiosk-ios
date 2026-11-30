import SwiftUI

/// URL Rotation and URL Planner cards of the General tab (Android `GeneralTab`, `ScheduleEventList`,
/// `RecurringEventEditor`, `OneTimeEventEditor`).
struct RotationSection: View {
    @Binding var draft: SettingsDraft

    var body: some View {
        SettingsSection(title: "URL Rotation", icon: "arrow.triangle.2.circlepath") {
            if draft.dashboardMode {
                SettingsInfoBox(kind: .info, text: "URL Rotation is disabled in Dashboard mode.")
            } else {
                SettingsSwitch(label: "Enable Rotation", hint: "Automatically cycle through multiple URLs",
                               isOn: $draft.rotationEnabled)
            }
            if draft.rotationEnabled && !draft.dashboardMode {
                UrlListEditor(items: $draft.rotationList, emptyHint: "Add URLs below to start rotation",
                              validate: { KioskSettings.normalizedURL($0)?.absoluteString })
                if draft.rotationList.count < 2 {
                    SettingsInfoBox(kind: .warning, text: "Add at least 2 URLs to enable rotation")
                }
                SettingsSlider(label: "Rotation Interval (seconds)",
                               hint: "Time between each URL change (minimum 5 seconds)",
                               range: 5...600, step: 5, presets: [10, 30, 60, 120],
                               format: { "\(Int($0)) s" },
                               value: Binding(get: { Double(draft.rotationInterval) }, set: { draft.rotationInterval = Int($0) }))
                SettingsSwitch(label: "Pause while someone uses the page",
                               hint: "Hold the rotation while the page is being touched or typed into",
                               isOn: $draft.rotationPauseOnTouch)
                if draft.rotationPauseOnTouch {
                    SettingsSlider(label: "Resume after (seconds)",
                                   hint: "Seconds without a touch before the rotation goes on (minimum 5)",
                                   range: 5...600, step: 5, format: { "\(Int($0)) s" },
                                   value: Binding(get: { Double(draft.rotationResumeDelay) },
                                                  set: { draft.rotationResumeDelay = Int($0) }))
                }
            }
        }
    }
}

struct PlannerSection: View {
    @Binding var draft: SettingsDraft
    @State private var editing: ScheduledEvent?

    var body: some View {
        SettingsSection(title: "URL Planner", icon: "calendar.badge.clock") {
            SettingsSwitch(label: "Enable Scheduled URLs", hint: "Display specific URLs at scheduled times",
                           isOn: $draft.plannerEnabled)
            if draft.plannerEnabled {
                SettingsInfoBox(kind: .info, text: "Scheduled events take priority over URL Rotation.\nOne-time events take priority over recurring events.")
                if draft.plannerEvents.isEmpty {
                    Text("No Scheduled Events").textStyle(Typography.label).padding(.top, Spacing.md)
                    Text("Add recurring or one-time events to display\ndifferent URLs at specific times.")
                        .textStyle(Typography.hint)
                }
                ForEach($draft.plannerEvents) { $event in
                    EventRow(event: $event, active: Planner.isActive(event, at: Date())) { editing = event }
                }
                HStack(spacing: Spacing.sm) {
                    Button { editing = Self.newEvent(.recurring) } label: {
                        Label("Add Recurring Event", systemImage: "repeat").frame(maxWidth: .infinity)
                    }
                    Button { editing = Self.newEvent(.oneTime) } label: {
                        Label("Add One-Time Event", systemImage: "calendar").frame(maxWidth: .infinity)
                    }
                }
                .font(Typography.labelSmall.font)
                .foregroundStyle(Colors.primary)
                .padding(.top, Spacing.md)
            }
        }
        .sheet(item: $editing) { event in
            EventEditor(event: event, isNew: !draft.plannerEvents.contains { $0.id == event.id },
                        save: { saved in
                            if let index = draft.plannerEvents.firstIndex(where: { $0.id == saved.id }) {
                                draft.plannerEvents[index] = saved
                            } else {
                                draft.plannerEvents.append(saved)
                            }
                            editing = nil
                        },
                        delete: { draft.plannerEvents.removeAll { $0.id == event.id }; editing = nil },
                        cancel: { editing = nil })
        }
    }

    static func newEvent(_ type: ScheduledEvent.Kind) -> ScheduledEvent {
        let today = Planner.localDate(Date())
        return ScheduledEvent(id: ScheduledEvent.newID(), type: type, url: "", name: "", enabled: true, priority: 3,
                              days: type == .recurring ? [1, 2, 3, 4, 5] : nil,
                              startTime: "09:00", endTime: "17:00",
                              startDate: type == .oneTime ? today : nil, endDate: type == .oneTime ? today : nil,
                              allDay: type == .oneTime ? true : nil)
    }
}

private struct EventRow: View {
    @Binding var event: ScheduledEvent
    let active: Bool
    let edit: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            Button(action: edit) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    HStack(spacing: Spacing.sm) {
                        Image(systemName: event.type == .recurring ? "repeat" : "calendar")
                            .foregroundStyle(Colors.primary)
                        Text(verbatim: event.name.isEmpty ? String(localized: "Unnamed Event") : event.name)
                            .textStyle(Typography.label)
                        if active {
                            Text("Active")
                                .font(.system(size: FontSizes.xs, weight: .bold))
                                .foregroundStyle(Colors.successDark)
                                .padding(.horizontal, Spacing.sm).padding(.vertical, 2)
                                .background(Capsule().fill(Colors.successLight))
                        }
                    }
                    Text(verbatim: summary).textStyle(Typography.hint)
                    Text(verbatim: event.url).textStyle(Typography.hint).lineLimit(1).truncationMode(.middle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Toggle("", isOn: $event.enabled).labelsHidden().tint(Colors.primary)
        }
        .padding(.vertical, Spacing.sm)
    }

    private var summary: String {
        let time = event.type == .oneTime && event.allDay == true
            ? String(localized: "All day")
            : "\(event.startTime ?? "") – \(event.endTime ?? "")"
        if event.type == .recurring {
            let symbols = Calendar.current.shortWeekdaySymbols
            let days = (event.days ?? []).sorted().map { symbols[$0] }.joined(separator: ", ")
            return "\(days) · \(time)"
        }
        let dates = event.startDate == event.endDate ? (event.startDate ?? "") : "\(event.startDate ?? "") → \(event.endDate ?? "")"
        return "\(dates) · \(time)"
    }
}

/// Recurring and one-time event editor, with the Android validation rules.
private struct EventEditor: View {
    @State var event: ScheduledEvent
    let isNew: Bool
    let save: (ScheduledEvent) -> Void
    let delete: () -> Void
    let cancel: () -> Void
    @State private var error: LocalizedStringKey?

    var body: some View {
        NavigationStack {
            Form {
                Section("Event Details") {
                    TextField("Event Name", text: $event.name)
                    TextField("URL to Display", text: $event.url)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                if event.type == .recurring {
                    Section("Schedule") {
                        DaySelector(days: Binding(get: { event.days ?? [] }, set: { event.days = $0 }))
                        timePicker("Start Time", \.startTime)
                        timePicker("End Time", \.endTime)
                    }
                } else {
                    Section("Date Range") {
                        datePicker("Start Date", \.startDate)
                        datePicker("End Date", \.endDate)
                        Toggle("All Day", isOn: Binding(get: { event.allDay ?? false }, set: { event.allDay = $0 }))
                        if event.allDay != true {
                            timePicker("Start Time", \.startTime)
                            timePicker("End Time", \.endTime)
                        }
                    }
                }
                Section {
                    Picker("Priority (for overlapping events)", selection: $event.priority) {
                        ForEach(1...5, id: \.self) { Text(verbatim: "\($0)").tag($0) }
                    }
                    Toggle("Event Enabled", isOn: $event.enabled)
                } header: {
                    Text("Options")
                } footer: {
                    Text("1 = Highest priority, 5 = Lowest • One-time events take priority over recurring")
                }
                if let error {
                    Section { Text(error).foregroundStyle(Colors.error) }
                }
                if !isNew {
                    Section { Button("Delete Event", role: .destructive, action: delete) }
                }
            }
            .navigationTitle(isNew
                ? (event.type == .recurring ? "New Recurring Event" : "New One-Time Event")
                : (event.type == .recurring ? "Edit Recurring Event" : "Edit One-Time Event"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: validateAndSave) }
            }
        }
    }

    private func validateAndSave() {
        event.name = event.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !event.name.isEmpty else { error = "Please enter an event name"; return }
        guard let url = KioskSettings.normalizedURL(event.url) else { error = "Please enter a URL"; return }
        event.url = url.absoluteString
        if event.type == .recurring {
            guard !(event.days ?? []).isEmpty else { error = "Please select at least one day"; return }
            guard event.startTime != event.endTime else { error = "Start time and end time cannot be the same"; return }
        } else {
            guard let start = event.startDate, let end = event.endDate, end >= start else {
                error = "End date cannot be before start date"; return
            }
            if event.allDay != true, start == end, let s = event.startTime, let e = event.endTime, e <= s {
                error = "End time must be after start time for single-day events"; return
            }
        }
        save(event)
    }

    private func timePicker(_ label: LocalizedStringKey, _ path: WritableKeyPath<ScheduledEvent, String?>) -> some View {
        DatePicker(label, selection: Binding(
            get: { Self.date(fromTime: event[keyPath: path] ?? "09:00") },
            set: { event[keyPath: path] = Self.time(from: $0) }
        ), displayedComponents: .hourAndMinute)
    }

    private func datePicker(_ label: LocalizedStringKey, _ path: WritableKeyPath<ScheduledEvent, String?>) -> some View {
        DatePicker(label, selection: Binding(
            get: { Self.date(fromDay: event[keyPath: path]) },
            set: { event[keyPath: path] = Planner.localDate($0) }
        ), displayedComponents: .date)
    }

    static func date(fromTime time: String) -> Date {
        let parts = Planner.pad(time).split(separator: ":").compactMap { Int($0) }
        return Calendar.current.date(bySettingHour: parts.first ?? 9, minute: parts.last ?? 0, second: 0, of: Date()) ?? Date()
    }

    static func time(from date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    static func date(fromDay day: String?) -> Date {
        guard let day else { return Date() }
        let f = DateFormatter()
        f.calendar = Calendar.current; f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.date(from: day) ?? Date()
    }
}

/// Seven day toggles, Sunday = 0 as in the Android events.
private struct DaySelector: View {
    @Binding var days: [Int]

    var body: some View {
        let symbols = Calendar.current.veryShortWeekdaySymbols
        HStack {
            ForEach(0..<7, id: \.self) { day in
                let on = days.contains(day)
                Button {
                    if on { days.removeAll { $0 == day } } else { days.append(day); days.sort() }
                } label: {
                    Text(verbatim: symbols[day])
                        .font(.system(size: FontSizes.md, weight: .semibold))
                        .foregroundStyle(on ? Colors.textOnPrimary : Colors.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(on ? Colors.primary : Colors.surfaceVariant))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
    }
}
