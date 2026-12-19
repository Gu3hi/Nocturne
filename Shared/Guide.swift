import Foundation

enum SleepMark: String, Codable {
    case asleep = "睡眠", core = "核心睡眠", deep = "深度睡眠", rem = "快速眼动", awake = "清醒"
}

struct Pulse: Codable, Equatable {
    let at: Date
    let bpm: Double
}

struct Segment: Codable, Equatable {
    let from: Date
    let to: Date
    let mark: SleepMark
}

struct Snapshot: Codable, Equatable {
    var pulses: [Pulse] = []
    var sleep: Segment?
    var baseline: Double?
    var unavailable = false

    // Calculate locally. Yesterday's stages never become tonight's stage.
    static func sleepMedian(pulses: [Pulse], segments: [Segment], now: Date) -> Double? {
        let valid = segments.filter { $0.mark != .awake && $0.to < now.addingTimeInterval(-3600) }
        let values = pulses.filter { p in
            p.at >= now.addingTimeInterval(-36*3600) && (25...220).contains(p.bpm)
                && valid.contains { $0.from <= p.at && p.at <= $0.to }
        }.map(\.bpm)
        return values.count >= 3 ? median(values) : nil
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return (sorted[(sorted.count-1)/2]+sorted[sorted.count/2])/2
    }
}

struct Guidance: Equatable {
    var depth = 0.0
    var pace = 0.0
    var pulse: Pulse?
    var stage: Segment?
    var baseline: Double?
    var label: String { depth < 0.18 ? "放松" : (depth < 0.80 ? "舒缓" : "静夜") }
}

struct SleepGuide {
    let start: Date
    private var heldDepth = 0.0

    init(start: Date) { self.start = start }

    mutating func sample(at now: Date, phone: Snapshot, watch: Snapshot) -> Guidance {
        let x = min(1,max(0,now.timeIntervalSince(start)/1800))
        let natural = x*x*(3-2*x)
        let oldest = max(start.addingTimeInterval(-600), now.addingTimeInterval(-900))
        var unique = [Date:Double]()
        for p in phone.pulses + watch.pulses where p.at >= oldest && p.at <= now && (25...220).contains(p.bpm) {
            unique[p.at] = p.bpm
        }
        let readings = unique.map { Pulse(at:$0.key,bpm:$0.value) }.sorted { $0.at < $1.at }
        let recent = readings.filter { now.timeIntervalSince($0.at) <= 600 }
        let baseline = phone.baseline ?? watch.baseline
        var tempo = 0.0
        if let last = recent.last {
            let current = Snapshot.median(recent.suffix(3).map(\.bpm))
            let freshness = min(1,(600-now.timeIntervalSince(last.at))/240)
            // Compare a small recent window with earlier readings, never chase individual beats.
            if readings.count >= 4 {
                let prior = Snapshot.median(readings.dropLast(2).suffix(5).map(\.bpm))
                let ending = Snapshot.median(readings.suffix(2).map(\.bpm))
                tempo = min(0.65,max(0,(prior-ending)/18))
            } else if let first = readings.first, last.at.timeIntervalSince(first.at) >= 90 {
                // Sparse background samples can nudge, but never dominate, the pace.
                tempo = min(0.25,max(0,(first.bpm-last.bpm)/40))
            }
            if let baseline {
                tempo += 0.35 * min(1,max(0,1-(current-baseline)/18))
            }
            tempo *= freshness
        }
        let stage = [phone.sleep,watch.sleep].compactMap { $0 }.filter {
            $0.to >= start && $0.from <= $0.to && $0.to <= now && now.timeIntervalSince($0.to) <= 600
        }.max { $0.to < $1.to }
        var floor = 0.0
        switch stage?.mark {
        case .deep: floor = 1
        case .core, .asleep, .rem: floor = 0.87
        case .awake, nil: break
        }
        if let stage, floor > 0 { tempo = max(tempo, floor*min(1,(600-now.timeIntervalSince(stage.to))/240)) }
        // Once the high register recedes, stale or missing samples cannot bring it back.
        heldDepth = max(heldDepth, natural, floor, natural+(1-natural)*tempo*0.34)
        return Guidance(depth:heldDepth,pace:tempo,pulse:recent.last,stage:stage,baseline:baseline)
    }
}
