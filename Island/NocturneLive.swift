import SwiftUI
import WidgetKit
import ActivityKit

private struct Orb: View {
    let light: Int
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(stops:[
                .init(color:.white,location:0.05),
                .init(color:Color(red:0.73,green:0.80,blue:0.96),location:0.29),
                .init(color:Color(red:0.16,green:0.21,blue:0.32),location:0.49),
                .init(color:Color(red:0.04,green:0.055,blue:0.1),location:0.84)
            ],startPoint:.bottomLeading,endPoint:.topTrailing))
            Circle().fill(LinearGradient(colors:[.white, .yellow, .orange],
                                         startPoint:.topLeading,endPoint:.bottomTrailing))
                .opacity(Double(light)/4)
            Circle().stroke(.white.opacity(0.55),lineWidth:0.7)
            Ellipse().stroke(.white.opacity(0.78),lineWidth:0.8)
                .scaleEffect(x:1.38,y:0.36).rotationEffect(.degrees(-31))
        }.aspectRatio(1,contentMode:.fit).accessibilityHidden(true)
    }
}

private struct Summary: View {
    let state: PlanetActivity.ContentState
    var body: some View {
        HStack(spacing:18) {
            Orb(light:state.light).frame(width:48,height:48).padding(.leading,8)
            VStack(alignment:.leading,spacing:5) {
                Text(state.scene).font(.headline)
                Text(state.muted ? "当前静音" : state.stage)
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength:0)
            if let time = state.wake {
                VStack(alignment:.trailing,spacing:3) {
                    Image(systemName:"sunrise").foregroundStyle(.orange)
                    Text(time).monospacedDigit().font(.headline)
                }.accessibilityElement(children:.ignore).accessibilityLabel("渐强唤醒 "+time)
            }
        }.lineLimit(1).minimumScaleFactor(0.75)
    }
}

@main
struct NocturneLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for:PlanetActivity.self) { context in
            Summary(state:context.state).padding(18)
                .activityBackgroundTint(Color(red:0.04,green:0.055,blue:0.1))
                .activitySystemActionForegroundColor(.white)
                .environment(\.colorScheme,.dark)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Text("眠屿").font(.caption).foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Summary(state:context.state).padding(.horizontal,12).padding(.bottom,6)
                }
            } compactLeading: {
                Orb(light:context.state.light).frame(width:17,height:17).padding(.horizontal,3)
            } compactTrailing: {
                Text(context.state.scene).font(.caption2).lineLimit(1).minimumScaleFactor(0.83)
            } minimal: {
                Orb(light:context.state.light).frame(width:16,height:16)
                    .accessibilityHidden(false).accessibilityLabel(context.state.scene)
            }
        }
    }
}
