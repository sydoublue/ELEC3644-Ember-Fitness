import XCTest
@testable import Ember

final class DaylightGreetingTests: XCTestCase {
    private let hongKong = TimeZone(identifier: "Asia/Hong_Kong")!

    func testLateNightInHongKongIsEvening() {
        let date = self.date(year: 2026, month: 11, day: 29, hour: 1, minute: 0)
        XCTAssertEqual(DaylightGreeting.phrase(at: date, timeZone: hongKong), "Good evening")
    }

    func testMidMorningIsMorning() {
        let date = self.date(year: 2026, month: 11, day: 29, hour: 9, minute: 0)
        XCTAssertEqual(DaylightGreeting.phrase(at: date, timeZone: hongKong), "Good morning")
    }

    func testMidAfternoonIsAfternoon() {
        let date = self.date(year: 2026, month: 11, day: 29, hour: 15, minute: 0)
        XCTAssertEqual(DaylightGreeting.phrase(at: date, timeZone: hongKong), "Good afternoon")
    }

    func testAfterSunsetIsEvening() {
        let date = self.date(year: 2026, month: 11, day: 29, hour: 19, minute: 0)
        XCTAssertEqual(DaylightGreeting.phrase(at: date, timeZone: hongKong), "Good evening")
    }

    func testBeforeSunriseIsEvening() {
        let date = self.date(year: 2026, month: 11, day: 29, hour: 5, minute: 30)
        XCTAssertEqual(DaylightGreeting.phrase(at: date, timeZone: hongKong), "Good evening")
    }

    func testBoundariesFollowSunriseNoonAndSunset() {
        let sample = date(year: 2026, month: 11, day: 29, hour: 12, minute: 0)
        let events = SolarEvents.calculate(on: sample, timeZone: hongKong)
        XCTAssertEqual(DaylightGreeting.phrase(at: events.sunrise, timeZone: hongKong), "Good morning")
        XCTAssertEqual(DaylightGreeting.phrase(at: events.solarNoon, timeZone: hongKong), "Good afternoon")
        XCTAssertEqual(DaylightGreeting.phrase(at: events.sunset, timeZone: hongKong), "Good evening")

        let justBeforeSunrise = events.sunrise.addingTimeInterval(-1)
        XCTAssertEqual(DaylightGreeting.phrase(at: justBeforeSunrise, timeZone: hongKong), "Good evening")
        let justBeforeNoon = events.solarNoon.addingTimeInterval(-1)
        XCTAssertEqual(DaylightGreeting.phrase(at: justBeforeNoon, timeZone: hongKong), "Good morning")
        let justBeforeSunset = events.sunset.addingTimeInterval(-1)
        XCTAssertEqual(DaylightGreeting.phrase(at: justBeforeSunset, timeZone: hongKong), "Good afternoon")
    }

    func testHongKongNovemberSunriseIsBeforeNineAndSunsetBeforeSeven() {
        let sample = date(year: 2026, month: 11, day: 29, hour: 12, minute: 0)
        let events = SolarEvents.calculate(on: sample, timeZone: hongKong)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = hongKong
        let sunriseHour = calendar.component(.hour, from: events.sunrise)
        let sunriseMinute = calendar.component(.minute, from: events.sunrise)
        let noonHour = calendar.component(.hour, from: events.solarNoon)
        let sunsetHour = calendar.component(.hour, from: events.sunset)
        XCTAssertEqual(sunriseHour, 6)
        XCTAssertTrue((35...55).contains(sunriseMinute), "expected HK sunrise around 6:40, got 6:\(sunriseMinute)")
        XCTAssertEqual(noonHour, 12)
        XCTAssertEqual(sunsetHour, 17)
    }

    func testNameSuffixIsAppendedOnlyWhenSet() {
        let date = self.date(year: 2026, month: 11, day: 29, hour: 1, minute: 0)
        XCTAssertEqual(DaylightGreeting.text(at: date, timeZone: hongKong, name: ""), "Good evening")
        XCTAssertEqual(DaylightGreeting.text(at: date, timeZone: hongKong, name: "  Wilson  "), "Good evening, Wilson")
        let morning = self.date(year: 2026, month: 11, day: 29, hour: 9, minute: 0)
        XCTAssertEqual(DaylightGreeting.text(at: morning, timeZone: hongKong, name: "Wilson"), "Good morning, Wilson")
    }

    private func date(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = hongKong
        let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        guard let date = calendar.date(from: parts) else {
            XCTFail("could not build date")
            return Date(timeIntervalSince1970: 0)
        }
        return date
    }
}
