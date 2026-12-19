import SwiftUI

struct MixerView: View {
    @ObservedObject var player: Player
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    layer("海浪","water.waves", $player.preferences.mix.sea)
                    layer("细雨","cloud.rain", $player.preferences.mix.rain)
                    layer("林风","wind", $player.preferences.mix.wind)
                    layer("和弦","music.note", $player.preferences.mix.pad)
                } footer: {
                    if player.preferences.mix.silent { Text("所有声部已静音，播放和唤醒已停止。").foregroundStyle(.orange) }
                }
                Button("恢复当前声景默认混音") {
                    player.preferences.mix = Mix.scenes[player.preferences.scene]
                }
            }
            .navigationTitle(player.name + " · 混音").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.confirmationAction) { Button("完成") { dismiss() } }
            }
        }.tint(.white)
    }

    private func layer(_ name:String, _ symbol:String, _ binding:Binding<Double>) -> some View {
        HStack {
            Image(systemName:symbol).frame(width:24).accessibilityHidden(true)
            Text(name).font(.subheadline).fixedSize()
            Slider(value:binding).accessibilityLabel(name)
            Text(binding.wrappedValue,format:.percent.precision(.fractionLength(0))).font(.caption)
                .monospacedDigit().frame(minWidth:38).foregroundStyle(.secondary)
        }
    }
}

struct WakeView: View {
    @ObservedObject var player: Player
    @State var draft: WakePlan
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    private let gold = Color(red:1,green:0.79,blue:0.56)
    private var time: Binding<Date> {
        Binding {
            Calendar.current.date(from:DateComponents(year:2001,month:1,day:1,hour:draft.hour,minute:draft.minute)) ?? Date()
        } set:{ date in
            draft.hour = Calendar.current.component(.hour, from:date)
            draft.minute = Calendar.current.component(.minute, from:date)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("渐强唤醒",isOn:$draft.enabled)
                    if draft.enabled {
                        DatePicker("起床时间",selection:time,displayedComponents:.hourAndMinute)
                            .environment(\.locale,Locale(identifier:"zh_CN"))
                            .datePickerStyle(.wheel).labelsHidden()
                            .frame(maxWidth:.infinity)
                        Picker("提前渐强",selection:$draft.rise) {
                            ForEach([1,5,10,15,20,30,45,60],id:\.self) { n in
                                Text("\(n) 分钟").tag(n)
                            }
                        }
                    }
                } footer:{
                    if draft.enabled {
                        TimelineView(.everyMinute) { tick in
                            Text(summary(at:tick.date))
                        }
                    } else {
                        Text("声音会保持夜间音量，直到你暂停播放。")
                    }
                }
                Section("应用内音量") {
                    level("夜间", $draft.night, 0.05...0.80)
                    if draft.enabled {
                        level("清晨", $draft.morning, 0.10...1)
                        Button {
                            player.previewing ? player.stopPreview() : player.preview(draft)
                        } label:{
                            Label(player.previewing ? "停止试听" : "试听渐强 · 20 秒",
                                  systemImage:player.previewing ? "stop.circle":"play.circle")
                        }
                        .accessibilityIdentifier("preview")
                        .disabled(player.preferences.mix.silent)
                        if player.preferences.mix.silent {
                            Text("请先在混音中调高一个声部。").font(.footnote).foregroundStyle(.secondary)
                        }
                        if player.previewing {
                            Sky(scene:player.preferences.scene,moving:true,dawn:player.dawn,guidance:player.guidance)
                                .frame(height:155)
                            ProgressView(value:player.dawn).tint(gold)
                        }
                    }
                }
                if let error = player.error { Text(error).foregroundStyle(.orange) }
                if draft.enabled {
                    Section {
                        Text("睡前请开始播放并确认能听见声音。锁屏后可继续播放，暂停、断开耳机或关闭应用会中止唤醒。请保持手机电量充足。")
                        Text("清晨音乐会慢慢变响，到点后继续播放，直到你手动停止。应用不会响铃或改变系统音量。重要日程建议另设闹钟。")
                    }.font(.footnote).foregroundStyle(.secondary)
                }
            }
            .onChange(of:draft) { _,_ in player.stopPreview() }
            .onChange(of:phase) { _, state in if state == .background { player.stopPreview() } }
            .onDisappear { player.stopPreview() }
            .navigationTitle("渐强唤醒").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("保存") { player.save(draft); dismiss() }
                }
            }
        }.tint(gold)
    }

    private func summary(at now: Date) -> String {
        let unchanged = player.preferences.plan
        let existing = player.playing && draft.hour == unchanged.hour && draft.minute == unchanged.minute
        guard let target = (existing ? player.target : nil) ?? draft.next(after:now) else { return "" }
        if target <= now { return "已达到清晨音量，音乐将继续播放。" }
        if existing && player.target != nil && target.timeIntervalSince(now) < Double(draft.rise*60) {
            return "音乐正在渐强，将于 " + draft.label + " 达到清晨音量。"
        }
        let today = Calendar.current.isDate(target,inSameDayAs:now)
        let begin = max(now,target.addingTimeInterval(-Double(draft.rise*60)))
        let comps = Calendar.current.dateComponents([.hour,.minute],from:begin)
        let beginLabel = String(format:"%02d:%02d",comps.hour ?? 0,comps.minute ?? 0)
        let prefix = player.playing ? "" : "现在开始播放，"
        return prefix + "\(beginLabel) 开始渐强，\(today ? "今天":"明天") \(draft.label) 达到清晨音量。"
    }

    private func level(_ label:String, _ level:Binding<Double>, _ range:ClosedRange<Double>) -> some View {
        HStack {
            Text(label).fixedSize()
            Slider(value:Binding(get:{level.wrappedValue},set:{ v in
                level.wrappedValue = v
                if label == "夜间" { draft.morning = max(draft.morning, v+0.05) }
                else { draft.night = min(draft.night, v-0.05) }
            }),in:range,step:0.01).accessibilityLabel(label+"音量")
                .accessibilityValue(Text(level.wrappedValue,format:.percent.precision(.fractionLength(0))))
            Text(level.wrappedValue,format:.percent.precision(.fractionLength(0)))
                .monospacedDigit().frame(minWidth:55,alignment:.trailing)
        }
    }
}
