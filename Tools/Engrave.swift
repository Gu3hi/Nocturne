// Run from the project root with swift Tools/Engrave.swift on macOS.
import AppKit
let n = 1024
var seed: UInt32 = 8344
func random() -> Double {
    seed = 1664525 &* seed &+ 1013904223
    return Double(seed)/4294967296
}
func clip(_ x: Double) -> Double { min(1,max(0,x)) }
func image(icon: Bool) {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:n*4,
                        space:colorSpace,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    let b = ctx.data!.assumingMemoryBound(to:UInt8.self)
    for j in 0..<n {
        for i in 0..<n {
            let x = Double(i-512)/(icon ? 302:510), y = Double(j-512)/(icon ? 302:510)
            let r = hypot(x,y)
            let index = (j*n+i)*4
            if r > 1 {
                if icon {
                    let glow = 12*exp(-4*(r-1))
                    b[index]=UInt8(5+glow); b[index+1]=UInt8(8+glow); b[index+2]=UInt8(16+glow*2)
                    b[index+3]=255
                }
                continue
            }
            let z = sqrt(max(0,1-r*r))
            let u = -x*0.77 + y*0.53 - z*0.38
            let rim = pow(r,45)
            let grain = random()
            let cloud = (sin(x*13+sin(y*7))+sin(x*7+y*14)+sin(x*22-y*4+sin(y*21)))*0.022
            let lit = clip((u+0.12)*1.55 + cloud)
            let stipple = grain < lit ? 0.88 : 0.055
            let level = clip(0.026 + 0.072*r*r + 0.015*grain + 0.33*rim + 0.50*lit + 0.41*stipple + 0.095*random()*lit)
            b[index]=UInt8(255*clip(level*1.03-0.018))
            b[index+1]=UInt8(255*clip(level*1.025))
            b[index+2]=UInt8(255*clip(level+0.044))
            b[index+3]=255
        }
    }
    if icon {
        ctx.setStrokeColor(gray:1,alpha:0.91)
        ctx.setLineWidth(9)
        ctx.translateBy(x:512,y:512)
        ctx.rotate(by:0.55)
        ctx.scaleBy(x:1,y:0.29)
        ctx.addArc(center:.zero,radius:468,startAngle:2.23,endAngle:7.20,clockwise:false)
        ctx.strokePath()
        ctx.scaleBy(x:1,y:1/0.29)
        ctx.rotate(by:-0.55)
        ctx.setFillColor(gray:1,alpha:1)
        ctx.translateBy(x:135,y:128)
        for _ in 0..<4 {
            ctx.move(to:.zero)
            ctx.addLine(to:CGPoint(x:0,y:90))
            ctx.addQuadCurve(to:CGPoint(x:90,y:0),control:CGPoint(x:4,y:4))
            ctx.fillPath()
            ctx.rotate(by:.pi/2)
        }
    }
    let output=NSBitmapImageRep(cgImage:ctx.makeImage()!)
    let path=icon ? "Nocturne/Assets.xcassets/AppIcon.appiconset/Night.png" : "Nocturne/Moon.png"
    try! output.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
}
image(icon:false)
image(icon:true)
