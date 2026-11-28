import Foundation

/// Greeting copied from local sunrise, solar noon, and sunset.
/// Times are computed on-device with a NOAA-style solar model.
/// Default coordinates are Hong Kong; the app does not request location for this.
enum DaylightGreeting {
    static let hongKongLatitude = 22.3193
    static let hongKongLongitude = 114.1694

    /// "Good morning", "Good afternoon", or "Good evening".
    /// Morning runs from sunrise until solar noon, afternoon until sunset, evening until the next sunrise.
    static func phrase(
        at date: Date,
        timeZone: TimeZone,
        latitude: Double = hongKongLatitude,
        longitude: Double = hongKongLongitude
    ) -> String {
        let events = SolarEvents.calculate(on: date, timeZone: timeZone, latitude: latitude, longitude: longitude)
        if date >= events.sunrise && date < events.solarNoon {
            return "Good morning"
        }
        if date >= events.solarNoon && date < events.sunset {
            return "Good afternoon"
        }
        return "Good evening"
    }

    /// The day-part phrase, with ", {name}" when a name is set.
    static func text(
        at date: Date,
        timeZone: TimeZone,
        name: String,
        latitude: Double = hongKongLatitude,
        longitude: Double = hongKongLongitude
    ) -> String {
        let part = phrase(at: date, timeZone: timeZone, latitude: latitude, longitude: longitude)
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? part : "\(part), \(trimmed)"
    }
}

/// Sunrise, solar noon, and sunset for a civil day in the given time zone.
struct SolarEvents: Equatable, Sendable {
    var sunrise: Date
    var solarNoon: Date
    var sunset: Date

    /// Official geometric zenith for sunrise and sunset, including refraction.
    private static let zenithRadians = 90.833 * Double.pi / 180

    static func calculate(
        on date: Date,
        timeZone: TimeZone,
        latitude: Double = DaylightGreeting.hongKongLatitude,
        longitude: Double = DaylightGreeting.hongKongLongitude
    ) -> SolarEvents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let startOfDay = calendar.startOfDay(for: date)
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        let offsetMinutes = Double(timeZone.secondsFromGMT(for: date)) / 60

        // Fractional year at local noon, as in NOAA "General Solar Position Calculations".
        let gamma = 2 * Double.pi / 365 * Double(dayOfYear - 1)

        let eqTime = 229.18 * (
            0.000075
            + 0.001868 * cos(gamma)
            - 0.032077 * sin(gamma)
            - 0.014615 * cos(2 * gamma)
            - 0.040849 * sin(2 * gamma)
        )

        // Solar declination in radians.
        let declination = (
            0.006918
            - 0.399912 * cos(gamma)
            + 0.070257 * sin(gamma)
            - 0.006758 * cos(2 * gamma)
            + 0.000907 * sin(2 * gamma)
            - 0.002697 * cos(3 * gamma)
            + 0.00148 * sin(3 * gamma)
        )

        // Minutes from local midnight.
        let noonMinutes = 720 - 4 * longitude - eqTime + offsetMinutes

        let latitudeRadians = latitude * Double.pi / 180
        let cosHourAngle = (
            cos(Self.zenithRadians) - sin(latitudeRadians) * sin(declination)
        ) / (cos(latitudeRadians) * cos(declination))

        let hourAngleDegrees: Double
        if cosHourAngle >= 1 {
            hourAngleDegrees = 0
        } else if cosHourAngle <= -1 {
            hourAngleDegrees = 180
        } else {
            hourAngleDegrees = acos(min(1, max(-1, cosHourAngle))) * 180 / Double.pi
        }

        func time(minutes: Double) -> Date {
            startOfDay.addingTimeInterval(minutes * 60)
        }

        return SolarEvents(
            sunrise: time(minutes: noonMinutes - hourAngleDegrees * 4),
            solarNoon: time(minutes: noonMinutes),
            sunset: time(minutes: noonMinutes + hourAngleDegrees * 4)
        )
    }
}
