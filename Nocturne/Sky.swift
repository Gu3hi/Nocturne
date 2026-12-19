import SwiftUI

struct Sky: View {
    private static let moon = UIImage(named: "Moon.png")?.cgImage
    let scene: Int
    let moving: Bool
    let dawn: Double
    @ObservedObject var guidance: GuideController
    var breath: () -> Double? = { nil }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var epoch = Date()
    @State private var offset = 0.0
    @State private var speed = 1.0
    private var desiredSpeed: Double {
        let g = guidance.reading
        return 1 - (0.42*g.depth+0.24*g.pace)*(1-dawn)
    }
    // Integrate a smoothly changing angular speed. A one-off stage update
    // keeps easing even when the next sample is several minutes away.
    private func movement(after elapsed: Double, toward target: Double) -> Double {
        target*elapsed + (speed-target)*32*(1-exp(-elapsed/32))
    }
    private var animated: Bool { moving && !reduceMotion && phase == .active }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1/18, paused: !animated)) { clock in
            let t = offset + (animated ? movement(after:max(0,clock.date.timeIntervalSince(epoch)),toward:desiredSpeed) : 0)
            let pulse = animated ? breath().map { -cos(.pi * $0) } ?? 0 : 0
            Canvas { context, size in
                let w = min(size.width, size.height * 1.18)
                let tint = Color(red: 0.72 + 0.28*dawn, green: 0.78, blue: 1 - 0.5*dawn)
                context.translateBy(x: size.width/2, y: size.height/2)
                context.scaleBy(x: w/400, y: w/400)
                context.fill(Path(ellipseIn: CGRect(x: -224,y: -224,width: 448,height: 448)),
                             with: .radialGradient(Gradient(colors: [tint.opacity(0.19 + 0.28*dawn + 0.055*pulse*(1-dawn)),tint.opacity(0)]),
                                                   center: .zero, startRadius: 25, endRadius: 197))
                var seed = 43585
                func rand() -> Double {
                    seed = (seed * 16807) % 2147483647
                    return Double(seed)/2147483647
                }
                for i in 0..<232 {
                    let x = rand()*430-215, y = rand()*396-198
                    let r = 0.27 + pow(rand(),3)*0.87
                    let a = (0.18 + rand()*0.72) * (0.83+0.17*sin(Double(i)+t*0.82))
                    context.fill(Path(ellipseIn: CGRect(x:x-r,y:y-r,width:r*2,height:r*2)),with:.color(tint.opacity(a)))
                }
                func spark(_ c: inout GraphicsContext, _ x: Double, _ y: Double, _ radius: Double) {
                    var s = c
                    s.translateBy(x:x,y:y)
                    s.scaleBy(x:radius*0.68,y:radius)
                    var p = Path()
                    p.move(to:CGPoint(x:0,y:-1))
                    for (x,y) in [(1,0),(0,1),(-1,0),(0,-1)] {
                        p.addQuadCurve(to:CGPoint(x:x,y:y),control:.zero)
                    }
                    s.fill(p,with:.color(.white))
                }
                spark(&context,-119,-102,10+sin(t))
                spark(&context,46,-151,5)
                spark(&context,130,94,13+2*cos(t*0.7))
                spark(&context,-62,146,6)
                spark(&context,-169,10,4)
                spark(&context,164,-24,4)
                var orbit = context
                orbit.rotate(by:.degrees([-31.0,-15,-47,20][scene]+1.4*sin(t*0.23)))
                func track(_ c: inout GraphicsContext, front: Bool) {
                    for (idx, radius) in [170.0,179.0,192.0].enumerated() {
                        var line = Path()
                        line.addArc(center:.zero,radius:radius,startAngle:.degrees(front ? 0:180),
                                    endAngle:.degrees(front ? 180:360),clockwise:false)
                        let flat = line.applying(CGAffineTransform(scaleX:1,y:0.275))
                        let color = Color.white.opacity([0.84,0.48,0.28][idx])
                        c.stroke(flat,with:.color(color),style:StrokeStyle(lineWidth:idx==0 ? 1.05:0.72,
                                 lineCap:.round,dash:idx==1 ? [0.3,3.2]:[]))
                    }
                    let a = (t*0.099 + 0.89).truncatingRemainder(dividingBy:2*Double.pi)
                    if (a < .pi) == front {
                        let x = 170*cos(a), y = 170*0.275*sin(a)
                        c.fill(Path(ellipseIn:CGRect(x:x-4,y:y-4,width:8,height:8)),with:.color(.white))
                    }
                }
                track(&orbit, front:false)
                var planet = context
                planet.rotate(by:.degrees([0.0,64,126,192][scene] + 1.2*sin(t*0.29)))
                let r = 94 + 9*pulse*(1-dawn) + 4*dawn
                if let moon = Self.moon {
                    planet.withCGContext { gc in
                        gc.scaleBy(x:1,y:-1)
                        gc.draw(moon,in:CGRect(x:-r,y:-r,width:r*2,height:r*2))
                    }
                }
                if dawn > 0 {
                    let disk = Path(ellipseIn:CGRect(x:-r,y:-r,width:r*2,height:r*2))
                    let colors = [Color(red:1,green:0.99,blue:0.86),
                                  Color(red:1,green:0.81,blue:0.45),Color(red:1,green:0.46,blue:0.18)]
                    planet.opacity = dawn
                    planet.fill(disk,with:.radialGradient(Gradient(colors:colors),
                                center:CGPoint(x:-r*0.32,y:r*0.32),startRadius:0,endRadius:r*1.38))
                    planet.stroke(disk,with:.color(.white.opacity(0.65)),lineWidth:1.5)
                    for radius in [r+6,r+15,r+27] {
                        planet.stroke(Path(ellipseIn:CGRect(x:-radius,y:-radius,width:2*radius,height:2*radius)),
                                      with:.color(.orange.opacity(1.6/(radius-r))),lineWidth:1)
                    }
                }
                track(&orbit, front:true)
                if scene == 0 { var star = context; star.opacity = 1-dawn; spark(&star,36,-36,16) }
            }
        }
        .onChange(of:desiredSpeed) { old, _ in
            let now = Date(), dt = max(0,now.timeIntervalSince(epoch))
            if animated { offset += movement(after:dt,toward:old) }
            speed = old + (speed-old)*exp(-dt/32)
            epoch = now
        }
        .onChange(of:animated) { old, new in
            if old { offset += movement(after:max(0,Date().timeIntervalSince(epoch)),toward:desiredSpeed) }
            if new { epoch = Date(); speed = desiredSpeed }
        }
        .accessibilityHidden(true)
    }
}
