import XCTest
@testable import FreeKiosk

/// The Android `isEventActive` / `getActiveEvent` rules.
final class PlannerTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        return c
    }()

    /// 2026-11-25 is a Wednesday (weekday 3).
    private func at(_ text: String) -> Date {
        let f = DateFormatter()
        f.calendar = calendar; f.timeZone = calendar.timeZone; f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: text)!
    }

    private func recurring(_ days: [Int], _ start: String, _ end: String, priority: Int = 3, id: String = "r") -> ScheduledEvent {
        ScheduledEvent(id: id, type: .recurring, url: "https://r.example/\(id)", name: id, enabled: true,
                       priority: priority, days: days, startTime: start, endTime: end)
    }

    func testRecurringSameDay() {
        let lunch = recurring([3], "12:00", "14:00")
        XCTAssertTrue(Planner.isActive(lunch, at: at("2026-11-25 12:00"), calendar: calendar))
        XCTAssertTrue(Planner.isActive(lunch, at: at("2026-11-25 13:59"), calendar: calendar))
        XCTAssertFalse(Planner.isActive(lunch, at: at("2026-11-25 14:00"), calendar: calendar), "end excluded")
        XCTAssertFalse(Planner.isActive(lunch, at: at("2026-11-26 12:30"), calendar: calendar), "Thursday")
    }

    func testRecurringOvernight() {
        let night = recurring([3], "22:00", "06:00")
        XCTAssertTrue(Planner.isActive(night, at: at("2026-11-25 23:00"), calendar: calendar), "Wednesday evening")
        XCTAssertTrue(Planner.isActive(night, at: at("2026-11-26 05:59"), calendar: calendar), "Thursday morning after")
        XCTAssertFalse(Planner.isActive(night, at: at("2026-11-25 05:00"), calendar: calendar), "Tuesday was not scheduled")
    }

    func testSingleDigitHoursCompareAsTimes() {
        let morning = recurring([3], "9:00", "10:30")
        XCTAssertTrue(Planner.isActive(morning, at: at("2026-11-25 09:30"), calendar: calendar))
    }

    func testOneTimeEvents() {
        var sale = ScheduledEvent(id: "o", type: .oneTime, url: "https://o.example", name: "Sale", enabled: true,
                                  priority: 3, startDate: "2026-11-24", endDate: "2026-11-26", allDay: true)
        XCTAssertTrue(Planner.isActive(sale, at: at("2026-11-25 03:00"), calendar: calendar))
        XCTAssertFalse(Planner.isActive(sale, at: at("2026-11-27 00:00"), calendar: calendar))
        sale.allDay = false; sale.startTime = "09:00"; sale.endTime = "18:00"
        XCTAssertTrue(Planner.isActive(sale, at: at("2026-11-25 10:00"), calendar: calendar))
        XCTAssertFalse(Planner.isActive(sale, at: at("2026-11-25 19:00"), calendar: calendar), "daily window")
        sale.enabled = false
        XCTAssertFalse(Planner.isActive(sale, at: at("2026-11-25 10:00"), calendar: calendar))
    }

    func testPriorityAndOneTimeWinsTies() {
        let now = at("2026-11-25 12:30")
        let low = recurring([3], "12:00", "14:00", priority: 4, id: "low")
        let high = recurring([3], "12:00", "14:00", priority: 2, id: "high")
        XCTAssertEqual(Planner.activeEvent([low, high], at: now, calendar: calendar)?.id, "high")

        let oneTime = ScheduledEvent(id: "once", type: .oneTime, url: "https://o.example", name: "o", enabled: true,
                                     priority: 2, startDate: "2026-11-25", endDate: "2026-11-25", allDay: true)
        XCTAssertEqual(Planner.activeEvent([high, oneTime], at: now, calendar: calendar)?.id, "once")
        XCTAssertNil(Planner.activeEvent([], at: now, calendar: calendar))
    }

    func testDecodesTheAndroidJSON() throws {
        let json = #"[{"id":"evt_1","type":"recurring","url":"https://menu.example","name":"Lunch Menu","enabled":true,"priority":3,"days":[1,2,3,4,5],"startTime":"11:30","endTime":"14:00"}]"#
        let events = try JSONDecoder().decode([ScheduledEvent].self, from: Data(json.utf8))
        XCTAssertEqual(events.first?.days, [1, 2, 3, 4, 5])
        XCTAssertTrue(Planner.isActive(events[0], at: at("2026-11-25 12:00"), calendar: calendar))
    }

    func testRotationPauseOnTouch() {
        let urls = [URL(string: "https://a.example")!, URL(string: "https://b.example")!]
        var rotation = UrlRotation(enabled: true, list: urls, interval: 30, pauseOnTouch: false, resumeDelay: 60)
        XCTAssertTrue(rotation.isActive)
        XCTAssertNil(rotation.wait(sinceTouch: 1), "no pause: change now")
        rotation.pauseOnTouch = true
        XCTAssertEqual(rotation.wait(sinceTouch: 20), 70, "resume delay left (40) + a full interval (30)")
        XCTAssertNil(rotation.wait(sinceTouch: 61))
        rotation.list = [urls[0]]
        XCTAssertFalse(rotation.isActive, "needs 2 URLs")
    }
}
