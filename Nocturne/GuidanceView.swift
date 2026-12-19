import SwiftUI
import HealthKit

@MainActor
final class GuideController: ObservableObject {
    @Published private(set) var enabled = UserDefaults.standard.bool(forKey:"night.guide")
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    @Published private(set) var watchStatus = "正在检查配对"
    @Published private(set) var reading = Guidance()
    @Published private(set) var healthLocked = false
    @Published private(set) var watchReceived: Date?
    private let link = Link()
    private let feed = HealthFeed()
    func history(from: Date, until: Date) async -> HealthFeed.History {
        guard enabled else { return .init() }
        return await feed.history(from:from,until:until)
    }
    private var phone = Snapshot(), watch = Snapshot()
    private var guide: SleepGuide?
    private var checked = Date.distantPast
    var running: Bool { guide != nil }

    init() {
        link.onState = { [weak self] in
            guard let self else { return }
            self.watchStatus = !self.link.paired ? "未配对" : self.link.reachable ? "已连接" :
                self.link.confirmed ? "已确认配对" : self.link.installed ? "已安装" : "未安装伴侣"
        }
        link.onReadings = { [weak self] samples in
            guard let self, self.enabled, self.running else { return }
            self.watch = samples
            self.watchReceived = Date()
            self.update(Date())
        }
        link.activate()
    }

    func setEnabled(_ value: Bool) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        message = nil
        if value {
            guard HKHealthStore.isHealthDataAvailable() else {
                message = "这台设备无法读取健康数据。"
                return
            }
            do { try await feed.ask() }
            catch { message = "健康授权未完成，请稍后重试。"; return }
        }
        enabled = value
        UserDefaults.standard.set(value,forKey:"night.guide")
        if value && running { connect() }
        else if !value { disconnect(); update(Date()) }
    }

    func begin(at now: Date) {
        guide = SleepGuide(start:now)
        if enabled { connect() }
        update(now)
    }

    func end() {
        guide = nil
        disconnect()
        reading = Guidance()
    }

    private func connect() {
        checked = Date()
        link.request(true)
        feed.listen { [weak self] snapshot in
            guard let self, self.enabled, self.running else { return }
            self.phone = snapshot
            self.healthLocked = snapshot.unavailable
            self.update(Date())
        }
    }

    private func disconnect() {
        if link.live { link.request(false) }
        feed.stop()
        phone = Snapshot()
        watch = Snapshot()
        watchReceived = nil
        healthLocked = false
    }

    func refresh() {
        if running && enabled { Task { await feed.refresh() } }
    }

    func update(_ date: Date) {
        guard let result = guide?.sample(at:date,phone:phone,watch:watch) else { return }
        if reading != result { reading = result }
        if date.timeIntervalSince(checked) >= 120 {
            checked = date
            refresh()
        }
    }
}

struct GuideButton: View {
    @ObservedObject var guide: GuideController
    let playing: Bool
    let waking: Bool
    let action: () -> Void
    var body: some View {
        Button(action:action) {
            HStack(spacing:6) {
                Image(systemName:guide.enabled ? "applewatch":"waveform")
                Text(playing && !waking ? "入睡引导 · " + guide.reading.label : "入睡引导")
                Image(systemName:"chevron.right").font(.caption2)
            }
            .font(.subheadline)
            .foregroundStyle(Color(white:0.74))
            .frame(minHeight:44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("guide")
    }
}

struct GuidanceView: View {
    @AppStorage("night.breath") private var breathing = true
    @ObservedObject var guide: GuideController
    @ObservedObject var player: Player
    @Environment(\.scenePhase) private var phase
    let waking: Bool
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("当前声音",value:waking ? "晨醒渐强" : guide.running ? guide.reading.label : player.previewing ? "入睡试听" : "等待播放")
                    Text("和弦先像呼吸一样轻轻起伏，间隔逐渐拉长。约半小时后，旋律慢慢退去，留下低音与环境声。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if !player.playing {
                        Button {
                            player.previewing ? player.stopPreview() : player.previewDrift()
                        } label:{
                            Label(player.previewing ? "停止试听":"两分钟试听入睡过程",
                                  systemImage:player.previewing ? "stop.circle":"play.circle")
                        }.disabled(player.preferences.mix.silent).accessibilityIdentifier("listen-drift")
                        if let progress = player.driftProgress {
                            ProgressView(value:progress)
                            Text("加速演示 · 不读取健康数据").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    Toggle("跟随星球呼吸",isOn:$breathing)
                } footer:{
                    Text("星球随声音起伏。变大时吸气，变小时呼气，按自己舒适的节奏来。")
                }
                Section {
                    Toggle("根据心率与睡眠调节",isOn:Binding(get:{guide.enabled},set:{ value in
                        Task { await guide.setEnabled(value) }
                    })).disabled(guide.busy)
                    LabeledContent("数据来源",value:guide.watchReceived == nil ? "iPhone 健康" : "健康与手表伴侣")
                    if let message = guide.message { Text(message).font(.footnote) }
                } footer:{
                    Text("只需在 iPhone 授权，即可读取已同步的心率和睡眠记录。回放时重新读取，眠屿不保存这些读数。")
                }
                if guide.enabled {
                    Section {
                        if let pulse = guide.reading.pulse {
                            LabeledContent("最近心率", value:"\(Int(pulse.bpm.rounded())) 次/分")
                            LabeledContent("记录时间") { Text(pulse.at,style:.time) }
                        } else { LabeledContent("最近心率",value:"暂无近期记录") }
                        LabeledContent("睡眠记录",value:guide.reading.stage?.mark.rawValue ?? "暂无近期记录")
                        if let ref = guide.reading.baseline {
                            LabeledContent("近期睡眠心率中位数",value:"\(Int(ref.rounded())) 次/分")
                        }
                        if let date = guide.watchReceived {
                            LabeledContent("手表上次同步") { Text(date,style:.time) }
                        }
                        if guide.healthLocked { Text("暂时无法读取手机健康数据。").font(.footnote) }
                    } header:{ Text("本次播放") } footer:{
                        Text("心率逐渐回落时，音乐和星轨会更慢。有本次睡眠记录时，旋律会进一步淡出。记录可能延迟，超过 10 分钟的记录不会被当成当前状态。无数据时按时间过渡，晨醒时间保持不变。")
                    }
                }
            }
            .onChange(of:phase) { _, state in if state == .background { player.stopPreview() } }
            .onDisappear { player.stopPreview() }
            .navigationTitle("入睡引导").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button("完成") { dismiss() } } }
        }.tint(Color(red:1,green:0.79,blue:0.56))
    }
}
