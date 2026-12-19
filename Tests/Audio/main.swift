// Offline integration test. No HealthKit stores, network or device data.
import Foundation

let zero = Date(timeIntervalSinceReferenceDate:10000)
let rates: [Double] = [80,78,68,64]
let watch = Snapshot(pulses:rates.enumerated().map { Pulse(at:zero.addingTimeInterval(Double($0.offset)*60),bpm:$0.element) },
                     baseline:61)
let start = zero.addingTimeInterval(180)
let deep = Segment(from:zero,to:start,mark:.deep)
func render(_ snapshot: Snapshot) -> (Double, Double) {
    var guide = SleepGuide(start: zero)
    let synth = tideCreate()!
    defer { tideDestroy(synth) }
    tideSet(synth,0,0,0,0.6,0.30,0.82)
    var l = [Float](repeating:0,count:4410), r = l
    var energy = 0.0, treble = 0.0
    var previous = 0.0
    for frame in 0..<1200 {
        let t = start.addingTimeInterval(Double(frame)/10)
        let value = guide.sample(at:t,phone:Snapshot(),watch:snapshot)
        tideGuide(synth,Float(value.depth),Float(value.pace))
        tideRender(synth,&l,&r,4410)
        for sample in l {
            let y = Double(sample)
            let delta = y-previous
            precondition(abs(delta)<0.02 && y.isFinite)
            if frame>=900 {
                energy += y*y
                treble += delta*delta
            }
            previous = y
        }
    }
    return (sqrt(energy/(30*44100)),sqrt(treble/energy))
}
let reference = render(Snapshot())
let slowing = render(watch)
let settled = render(Snapshot(sleep:deep))
print("RMS, normalized first difference:",reference,slowing,settled)
precondition(settled.0<slowing.0 && slowing.0<reference.0)
precondition(settled.1<slowing.1 && slowing.1<reference.1)
