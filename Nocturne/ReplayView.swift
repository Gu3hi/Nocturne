import SwiftUI

struct ReplayView: View {
    @ObservedObject var player: Player
    @ObservedObject var guide: GuideController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var selected: Date?
    @State private var pending: Date?
    @State private var history = HealthFeed.History()
    @State private var loading = false
    @State private var reload = 0
    private var nights: [NightLog] { player.history.nights }
    private var night: NightLog? { nights.first { $0.id == selected } ?? nights.first }
    private let gold = Color(red:1,green:0.79,blue:0.56)

    var body: some View {
        NavigationStack {
            Group {
                if let night {
                    ScrollView {
                        VStack(alignment:.leading,spacing:20) {
                            HStack {
                                Menu {
                                    ForEach(nights) { item in
                                        Button {
                                            selected = item.id
                                        } label:{
                                            let date = item.id.formatted(.dateTime.month().day().weekday().locale(Locale(identifier:"zh_CN")))
                                            if item.id == night.id { Label(date,systemImage:"checkmark") }
                                            else { Text(date) }
                                        }
                                    }
                                } label:{
                                    HStack(spacing:6) {
                                        Text(night.id,format:.dateTime.month().day().locale(Locale(identifier:"zh_CN")))
                                        Image(systemName:"chevron.down").font(.caption)
                                    }.font(.headline).frame(minHeight:44)
                                }.accessibilityHint("选择要回放的夜晚")
                                Spacer()
                                Button(role:.destructive) { pending = night.id } label:{
                                    Image(systemName:"trash").frame(width:44,height:44)
                                }.foregroundStyle(.secondary).accessibilityLabel("删除当晚回放")
                            }
                            NightPlots(night:night,history:history,enabled:guide.enabled,loading:loading)
                                .id(night.id)
                            if player.writeFailed {
                                Text("保存失败，请检查可用空间。").foregroundStyle(.orange)
                            }
                            Divider()
                            Text("按开始播放的日期归档，凌晨至中午前计入前一晚。只在本机保留最近 7 晚的声音变化。健康记录按需读取，稍后同步的数据可下拉刷新。")
                                .font(.footnote).foregroundStyle(.secondary)
                        }.padding(.horizontal,24).padding(.bottom,32)
                    }.refreshable { await load(night) }
                } else {
                    ContentUnavailableView("还没有回放",systemImage:"moon.stars",
                        description:Text("开始播放声景后，就能在这里查看最近 7 晚的变化。试听不会生成回放。"))
                }
            }
            .navigationTitle("睡眠回放").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button("完成") { dismiss() } } }
            .confirmationDialog("删除当晚回放？",isPresented:Binding(get:{pending != nil},set:{if !$0 {pending=nil}}),
                                titleVisibility:.visible,presenting:pending) { id in
                Button("删除回放",role:.destructive) {
                    player.deleteNight(id)
                    selected = nil
                }
                Button("取消",role:.cancel) {}
            } message: { id in
                Text(player.isRecordingNight(id) ? "删除后音乐继续，这次播放将停止记录。「健康」中的数据会保留。" : "只删除眠屿的播放记录。「健康」中的数据会保留。")
            }
            .task(id:night?.id) {
                history = .init()
                if let night { await load(night) }
            }
            .onChange(of:phase) { _,state in
                if state == .active, let night { Task { await load(night) } }
            }
        }.tint(gold)
    }

    private func load(_ item: NightLog) async {
        reload += 1
        let version = reload
        loading = true
        let result = await guide.history(from:item.start,until:item.end)
        guard !Task.isCancelled, version == reload, item.id == night?.id else { return }
        history = result
        loading = false
    }
}

private struct NightPlots: View {
    let night: NightLog
    let history: HealthFeed.History
    let enabled: Bool
    let loading: Bool
    @State private var fraction: Double?
    @Environment(\.dynamicTypeSize) private var sizeCategory
    private let gold = Color(red:1,green:0.79,blue:0.56)
    private let coral = Color(red:1,green:0.56,blue:0.56)
    private let stages: [SleepMark] = [.awake,.rem,.core,.deep,.asleep]
    private let colors: [Color] = [.orange,.cyan,Color(red:0.34,green:0.64,blue:1),.indigo,.gray]
    private var span: Double { max(1,night.end.timeIntervalSince(night.start)) }
    private var cursor: Date? { fraction.map { night.start.addingTimeInterval($0*span) } }
    private func stamp(_ date: Date) -> String {
        date.formatted(.dateTime.hour(.twoDigits(amPM:.omitted)).minute(.twoDigits).locale(Locale(identifier:"zh_CN")))
    }
    private var played: String {
        let m = Int(night.duration/60)
        if m == 0 { return "\(Int(night.duration)) 秒" }
        return m >= 60 ? "\(m/60) 小时 \(m%60) 分钟" : "\(m) 分钟"
    }
    private var heartText: String {
        if let cursor {
            let nearest = history.pulses.min { abs($0.at.timeIntervalSince(cursor)) < abs($1.at.timeIntervalSince(cursor)) }
            guard let nearest, abs(nearest.at.timeIntervalSince(cursor)) <= 180 else { return "附近无记录" }
            return "\(stamp(nearest.at))  ·  \(Int(nearest.bpm.rounded())) 次/分"
        }
        let values = history.pulses.map { Int($0.bpm.rounded()) }
        guard let lo = values.min(), let hi = values.max() else { return "" }
        return (hi == lo ? "\(hi)" : "\(lo)–\(hi)") + " 次/分"
    }
    private var stageText: String {
        if let cursor {
            return history.segments.first { $0.from <= cursor && cursor <= $0.to }?.mark.rawValue ?? "此时无记录"
        }
        return "睡眠阶段"
    }
    private var soundText: String {
        if let cursor {
            guard let point = night.sound(at:cursor) else { return "未播放" }
            return Mix.names[point.scene] + (point.muted ? " · 静音" : " · \(Int((point.volume*100).rounded()))%")
        }
        let scenes = Set(night.sessions.flatMap { $0.points.map(\.scene) })
        return scenes.count == 1 ? Mix.names[scenes.first!] : "\(scenes.count) 个声景"
    }
    private var missing: String {
        if !enabled { return "在「入睡引导」开启心率与睡眠调节后可查看" }
        if loading { return "正在读取健康记录…" }
        if history.unavailable { return "暂时无法读取，请解锁后下拉刷新" }
        return "这段时间没有可用记录"
    }

    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            Text("播放 " + played).font(.title.weight(.medium)).monospacedDigit()
            HStack {
                Text(stamp(night.start))
                Spacer()
                if let cursor {
                    Button { fraction=nil } label:{ Text(stamp(cursor)+" · 返回全程").frame(minHeight:44) }
                } else { Text("轻触或横滑查看") }
                Spacer()
                Text(stamp(night.end))
            }.font(.subheadline).foregroundStyle(.secondary).monospacedDigit().frame(minHeight:44)
            title("声音强弱",soundText,gold)
            plot(height:94) { c, size in
                for session in night.sessions {
                    let samples = session.points.map { CGPoint(x:x($0.time,size),y:size.height*min(1,max(0,(-$0.decibels-12)/53))) }
                    guard let start = samples.first, let end = samples.last else { continue }
                    var path = Path()
                    path.addLines(samples)
                    c.stroke(path,with:.color(gold),lineWidth:1.6)
                    c.fill(Path(ellipseIn:CGRect(x:end.x-2,y:end.y-2,width:4,height:4)),with:.color(gold))
                    path.addLine(to:CGPoint(x:end.x,y:size.height))
                    path.addLine(to:CGPoint(x:start.x,y:size.height))
                    path.closeSubpath()
                    c.fill(path,with:.linearGradient(Gradient(colors:[gold.opacity(0.36),gold.opacity(0.025)]),
                            startPoint:.zero,endPoint:CGPoint(x:0,y:size.height)))
                }
            }
            if history.pulses.isEmpty && history.segments.isEmpty {
                title("心率与睡眠","",coral)
                placeholder
            } else {
                title("心率",history.pulses.isEmpty ? "" : heartText,coral)
                if history.pulses.isEmpty { placeholder } else {
                    plot(height:94) { c,size in
                        let values = history.pulses.map(\.bpm)
                        let low = (values.min() ?? 0)-4, high = (values.max() ?? 0)+4
                        var last: (Date,CGPoint)?
                        for pulse in history.pulses {
                            let p = CGPoint(x:x(pulse.at,size),y:size.height*(high-pulse.bpm)/(high-low))
                            if let last, abs(last.0.timeIntervalSince(pulse.at)) <= 600 {
                                var line = Path()
                                line.addLines([last.1,p])
                                c.stroke(line,with:.color(coral.opacity(0.78)),lineWidth:1.2)
                            }
                            c.fill(Path(ellipseIn:CGRect(x:p.x-1.7,y:p.y-1.7,width:3.4,height:3.4)),with:.color(coral))
                            last = (pulse.at,p)
                        }
                    }
                }
                title("睡眠",history.segments.isEmpty || cursor == nil ? "" : stageText,.cyan)
                if history.segments.isEmpty { placeholder } else {
                    let used = stages.indices.filter { i in history.segments.contains { $0.mark == stages[i] } }
                    plot(height:CGFloat(used.count*23)) { c,size in
                        for segment in history.segments {
                            guard let index = stages.firstIndex(of:segment.mark), let lane = used.firstIndex(of:index) else { continue }
                            let left = x(segment.from,size)
                            let rect = CGRect(x:left,y:CGFloat(lane*23+2),width:max(1,x(segment.to,size)-left),height:19)
                            c.fill(Path(roundedRect:rect,cornerRadius:min(4,rect.width/2)),with:.color(colors[index]))
                        }
                    }
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:sizeCategory.isAccessibilitySize ? 155:78),alignment:.leading)],alignment:.leading,spacing:8) {
                        ForEach(used,id:\.self) { index in
                            HStack(spacing:4) {
                                Circle().fill(colors[index]).frame(width:7,height:7)
                                Text(["清醒","快速眼动","核心","深度","睡眠"][index])
                            }
                        }
                    }.font(.caption).padding(.top,10)
                }
            }
            Text(history.pulses.isEmpty ? "曲线反映合成声音的强弱，百分比为应用内音量。" : "曲线反映合成声音的强弱，百分比为应用内音量。心率取所选时间前后三分钟内最近的记录。")
                .font(.footnote).foregroundStyle(.secondary).padding(.top,24)
        }
    }

    private var placeholder: some View {
        Text(missing).font(.subheadline).foregroundStyle(.secondary).frame(maxWidth:.infinity,minHeight:68)
            .overlay(alignment:.bottom) { Divider() }
    }
    private func title(_ name:String,_ value:String,_ tint:Color) -> some View {
        ViewThatFits(in:.horizontal) {
            HStack { Text(name).font(.headline); Spacer(); Text(value).foregroundStyle(tint) }.fixedSize(horizontal:false,vertical:true)
            VStack(alignment:.leading) { Text(name).font(.headline); Text(value).foregroundStyle(tint) }
        }.monospacedDigit().padding(.top,22).padding(.bottom,12)
    }
    private func x(_ date:Date,_ size:CGSize) -> CGFloat { size.width*date.timeIntervalSince(night.start)/span }

    private func plot(height:CGFloat, draw:@escaping (inout GraphicsContext, CGSize)->Void) -> some View {
        GeometryReader { geo in
            Canvas { c,size in
                for i in 0...4 {
                    let x = size.width*Double(i)/4
                    c.fill(Path(CGRect(x:x,y:0,width:0.6,height:size.height)),with:.color(.white.opacity(0.15)))
                }
                draw(&c,size)
                if let fraction {
                    c.fill(Path(CGRect(x:size.width*fraction-0.75,y:0,width:1.5,height:size.height)),with:.color(.white))
                }
            }.contentShape(Rectangle())
                .onTapGesture { pt in fraction = min(1,max(0,pt.x/geo.size.width)) }
                .simultaneousGesture(DragGesture(minimumDistance:9).onChanged { touch in
                    if abs(touch.translation.width) > abs(touch.translation.height) {
                        fraction = min(1,max(0,touch.location.x/geo.size.width))
                    }
                })
        }.frame(height:max(44,height))
        .accessibilityElement(children:.ignore).accessibilityLabel("回放时间")
        .accessibilityValue(cursor.map(stamp) ?? "全程")
        .accessibilityAdjustableAction { direction in
            fraction = min(1,max(0,(fraction ?? 0) + (direction == .increment ? 1 : -1)*min(0.05,300/span)))
        }
    }
}
