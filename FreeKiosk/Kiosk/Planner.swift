import Foundation

/// URL planner event, same JSON shape as the Android `ScheduledEvent` (`freekiosk/src/types/planner.ts`),
/// so `general.urlPlanner.events` and backups move between both apps.
struct ScheduledEvent: Codable, Equatable, Identifiable {
    enum Kind: String, Codable {
        case recurring
        case oneTime
    }

    var id: String
    var type: Kind
    var url: String
    var name: String
    var enabled: Bool
    /// 1 = highest, 5 = lowest.
    var priority: Int
    /// Recurring: 0 = Sunday ... 6 = Saturday.
    var days: [Int]?
    /// "HH:MM".
    var startTime: String?
    var endTime: String?
    /// One-time: "YYYY-MM-DD".
    var startDate: String?
    var endDate: String?
    var allDay: Bool?

    static func newID() -> String {
        "evt_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(9).lowercased())"
    }
}

/// Which page the kiosk shows, with the Android precedence: an active planner event, then the URL
/// rotation, then the main URL.
enum Planner {
    /// Android `isEventActive`. Times are compared as zero-padded "HH:MM" (Android accepts "9:00" as
    /// input and compares strings; padding keeps "9:00" before "10:00").
    static func isActive(_ event: ScheduledEvent, at now: Date, calendar: Calendar = .current) -> Bool {
        guard event.enabled else { return false }
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: now)
        let day = (parts.weekday ?? 1) - 1 // Calendar: 1 = Sunday
        let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        let date = Self.localDate(now, calendar: calendar)

        switch event.type {
        case .recurring:
            guard let start = event.startTime.map(pad), let end = event.endTime.map(pad) else { return false }
            let days = event.days ?? []
            if start > end {
                if days.contains(day) && time >= start { return true }
                let yesterday = (day + 6) % 7
                return days.contains(yesterday) && time < end
            }
            return days.contains(day) && time >= start && time < end

        case .oneTime:
            guard let startDate = event.startDate, let endDate = event.endDate else { return false }
            func inRange(_ d: String) -> Bool { d >= startDate && d <= endDate }
            guard event.allDay != true, let start = event.startTime.map(pad), let end = event.endTime.map(pad) else {
                return inRange(date)
            }
            if start > end {
                if inRange(date) && time >= start { return true }
                let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
                return inRange(Self.localDate(yesterday, calendar: calendar)) && time < end
            }
            return inRange(date) && time >= start && time < end
        }
    }

    /// Android `getActiveEvent`: the active event with the best priority; one-time events win ties.
    static func activeEvent(_ events: [ScheduledEvent], at now: Date, calendar: Calendar = .current) -> ScheduledEvent? {
        events.filter { isActive($0, at: now, calendar: calendar) }
            .min { rank($0) < rank($1) }
    }

    private static func rank(_ event: ScheduledEvent) -> Double {
        Double(event.priority) - (event.type == .oneTime ? 0.5 : 0)
    }

    /// "9:5" or "9:05" → "09:05".
    static func pad(_ time: String) -> String {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return time }
        return String(format: "%02d:%02d", h, m)
    }

    static func localDate(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// URL rotation (`general.urlRotation`), Android rules: at least 2 URLs and 5 s; with "pause while
/// someone uses the page", a change that falls during use waits for the resume delay, then a full
/// interval.
struct UrlRotation {
    var enabled: Bool
    var list: [URL]
    var interval: TimeInterval
    var pauseOnTouch: Bool
    var resumeDelay: TimeInterval

    var isActive: Bool { enabled && list.count >= 2 && interval >= 5 }

    /// Seconds until the next change, given the time since the last touch. Nil when it is due now.
    func wait(sinceTouch: TimeInterval) -> TimeInterval? {
        guard pauseOnTouch, sinceTouch < resumeDelay else { return nil }
        return resumeDelay - sinceTouch + interval
    }
}

/// Chooses the page the kiosk shows, checked every second by the kiosk screen.
@MainActor
final class KioskContent: ObservableObject {
    /// The page to show now.
    @Published private(set) var url: URL
    /// The active planner event, if any: its change remounts the web view, as on Android.
    @Published private(set) var plannerEvent: ScheduledEvent?
    private var lastPlannerCheck: Date?
    private var rotationIndex = 0
    private var nextRotation: Date?
    private var rotationWasActive = false

    init(start: URL) {
        url = start
    }

    /// True while the planner or the rotation drives the page (inactivity return then waits).
    var isScheduled: Bool { plannerEvent != nil || rotationWasActive }

    func update(now: Date, start: URL, rotation: UrlRotation, plannerEnabled: Bool, events: [ScheduledEvent],
                lastTouch: Date, force: Bool = false) {
        // Planner, every 60 s (immediately when forced, e.g. settings changed).
        if force || lastPlannerCheck.map({ now.timeIntervalSince($0) >= 60 }) ?? true {
            lastPlannerCheck = now
            let active = plannerEnabled ? Planner.activeEvent(events, at: now) : nil
            if active?.id != plannerEvent?.id || active?.url != plannerEvent?.url {
                plannerEvent = active
                rotationWasActive = false // the rotation restarts from its first page after an event
            }
        }
        if let event = plannerEvent, let eventURL = KioskSettings.normalizedURL(event.url) {
            set(eventURL)
            return
        }

        guard rotation.isActive else {
            rotationWasActive = false
            set(start)
            return
        }
        if !rotationWasActive || force {
            rotationWasActive = true
            rotationIndex = 0
            nextRotation = now.addingTimeInterval(rotation.interval)
            set(rotation.list[0])
            return
        }
        guard let next = nextRotation, now >= next else { return }
        if let wait = rotation.wait(sinceTouch: now.timeIntervalSince(lastTouch)) {
            nextRotation = now.addingTimeInterval(wait)
            return
        }
        rotationIndex = (rotationIndex + 1) % rotation.list.count
        nextRotation = now.addingTimeInterval(rotation.interval)
        set(rotation.list[rotationIndex])
    }

    private func set(_ newURL: URL) {
        if url != newURL { url = newURL }
    }
}
