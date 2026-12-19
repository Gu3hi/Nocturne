import Foundation

struct WakePlan: Codable, Equatable {
    var enabled = true
    var hour = 7
    var minute = 30
    var rise = 15
    var night = 0.30
    var morning = 0.82

    var label: String { String(format: "%02d:%02d", hour, minute) }

    func next(after now: Date, calendar: Calendar = .current) -> Date? {
        guard enabled else { return nil }
        return calendar.nextDate(after: now, matching: DateComponents(hour: hour, minute: minute, second: 0),
                                 matchingPolicy: .nextTime, repeatedTimePolicy: .first)
    }

    func progress(at now: Date, target: Date, start: Date) -> Double {
        let duration = max(0.001, min(Double(rise * 60), target.timeIntervalSince(start)))
        let x = min(1, max(0, 1 - target.timeIntervalSince(now) / duration))
        return x*x*(3-2*x)
    }
}

struct Mix: Codable {
    var sea, rain, wind, pad: Double
    static let scenes = [
        Mix(sea: 0.85, rain: 0, wind: 0.14, pad: 0.60),
        Mix(sea: 0, rain: 0.80, wind: 0.13, pad: 0.42),
        Mix(sea: 0.08, rain: 0.06, wind: 0.93, pad: 0.33),
        Mix(sea: 0, rain: 0, wind: 0.22, pad: 0.96)
    ]
    static let names = ["月下潮汐", "窗边夜雨", "山间松风", "星河漫游"]
    var silent: Bool { sea + rain + wind + pad == 0 }
}

struct Preferences: Codable {
    var scene = 0
    var mixes = Mix.scenes
    var plan = WakePlan()
    var mix: Mix {
        get { mixes[scene] }
        set { mixes[scene] = newValue }
    }
}
