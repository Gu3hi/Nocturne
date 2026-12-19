import Foundation

@main struct LogTests {
    static func main() throws {
        let cal = Calendar.current
        let day = cal.date(from:DateComponents(year:2026,month:12,day:28,hour:23))!
        var log = PlaybackLog()
        func sample(_ seconds: Double, _ scene: Int = 0, _ dawn:Double = 0) -> SoundPoint {
            SoundPoint(time:day.addingTimeInterval(seconds),scene:scene,volume:0.3,dawn:dawn,muted:false,power:0.001)
        }
        let a = UUID(), b = UUID()
        precondition(log.record(sample(0),session:a))
        precondition(!log.record(sample(1),session:a))
        precondition(log.record(sample(2,1),session:a))
        precondition(log.record(sample(3,1),session:a,final:true))
        precondition(log.record(sample(7200),session:b))
        precondition(log.record(sample(7201,0,0.01),session:b))
        precondition(log.record(sample(7206,0,0.1),session:b))
        precondition(log.nights.count == 1 && log.nights[0].duration == 9)
        precondition(log.nights[0].sound(at:sample(200).time) == nil)
        precondition(log.nights[0].sound(at:sample(2.5).time)?.scene == 1)
        for n in 1...8 {
            log.record(sample(Double(n)*86400),session:UUID())
        }
        precondition(log.nights.count == 7 && log.nights.last!.start == sample(2*86400).time)
        log.remove(log.nights[2].id)
        precondition(log.nights.count == 6)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:directory) }
        let file = LogFile(directory:directory)
        let saved = DispatchSemaphore(value:0)
        file.save(log) { success in precondition(success); saved.signal() }
        precondition(saved.wait(timeout:.now()+5) == .success)
        precondition(file.read().nights.map(\.id) == log.nights.map(\.id))
        print("Playback log passed")
    }
}
