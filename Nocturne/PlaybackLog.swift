import Foundation

struct SoundPoint: Codable, Equatable {
    let time: Date
    let scene: Int
    let volume: Double
    let dawn: Double
    let muted: Bool
    let power: Float
    var decibels: Double { muted ? -80 : max(-80,10*log10(max(1e-8,Double(power)))) }
}

struct Listening: Codable, Identifiable {
    let id: UUID
    var points: [SoundPoint]
    var start: Date { points[0].time }
    var end: Date { points[points.count-1].time }
}

struct NightLog: Codable, Identifiable {
    // The local date at noon names the following night, including early AM starts.
    let id: Date
    var sessions: [Listening]
    var start: Date { sessions[0].start }
    var end: Date { sessions[sessions.count-1].end }
    var duration: TimeInterval { sessions.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } }
    static func key(_ time: Date, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: time)
        let date = calendar.component(.hour, from:time) < 12 ? calendar.date(byAdding:.day,value:-1,to:day)! : day
        return calendar.date(bySettingHour:12,minute:0,second:0,of:date)!
    }
    func sound(at date: Date) -> SoundPoint? {
        guard let session = sessions.last(where: { $0.start <= date && date <= $0.end }) else { return nil }
        return session.points.last { $0.time <= date }
    }
}

struct PlaybackLog: Codable {
    private(set) var nights: [NightLog] = []

    mutating func remove(_ id: Date) { nights.removeAll { $0.id == id } }

    @discardableResult
    mutating func record(_ point: SoundPoint, session: UUID, final: Bool = false) -> Bool {
        if let last = nights.first?.sessions.last, last.id == session, let prev = last.points.last {
            let elapsed = point.time.timeIntervalSince(prev.time)
            guard elapsed >= 0 else { return false }
            let changed = prev.scene != point.scene || prev.muted != point.muted ||
                abs(point.volume - prev.volume) > 0.02 || (prev.dawn == 0 && point.dawn > 0)
            guard final || elapsed >= (point.dawn > 0 && point.dawn < 1 ? 5 : 30) || changed else { return false }
            let index = nights[0].sessions.count-1
            nights[0].sessions[index].points.append(point)
        } else {
            let key = NightLog.key(point.time)
            var night = nights.first(where: { $0.id == key }) ?? NightLog(id:key, sessions:[])
            remove(key)
            night.sessions.append(Listening(id:session,points:[point]))
            nights.insert(night,at:0)
            nights = Array(nights.prefix(7))
        }
        return true
    }
}

final class LogFile {
    private let queue = DispatchQueue(label:"nocturne.playback",qos:.utility)
    private let url: URL
    init(directory: URL = URL.applicationSupportDirectory) {
        url = directory.appendingPathComponent("SoundHistory", isDirectory:true).appendingPathComponent("sessions.json")
    }
    func read() -> PlaybackLog {
        guard let data = try? Data(contentsOf:url),
              let log = try? JSONDecoder().decode(PlaybackLog.self, from:data),
              log.nights.allSatisfy({ !$0.sessions.isEmpty && $0.sessions.allSatisfy {
                  !$0.points.isEmpty && $0.points.allSatisfy { Mix.names.indices.contains($0.scene) }
              }}) else { return PlaybackLog() }
        return log
    }
    func save(_ log: PlaybackLog, completion: @escaping (Bool) -> Void) {
        queue.async { [url] in
            do {
                var dir = url.deletingLastPathComponent()
                try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
                var options = URLResourceValues()
                options.isExcludedFromBackup = true
                try dir.setResourceValues(options)
                let data = try JSONEncoder().encode(log)
                #if os(iOS)
                try data.write(to:url,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
                #else
                try data.write(to:url,options:.atomic)
                #endif
                completion(true)
            } catch { completion(false) }
        }
    }
}
