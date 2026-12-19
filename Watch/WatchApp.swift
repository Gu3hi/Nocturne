import SwiftUI
import HealthKit
import WatchKit
import WatchConnectivity

@MainActor
final class WatchModel: ObservableObject {
    static let shared = WatchModel()
    @Published private(set) var enabled = UserDefaults.standard.bool(forKey:"watch.guide")
    @Published private(set) var samples = Snapshot()
    @Published private(set) var status = "等待 iPhone 播放"
    @Published var message: String?
    @Published var busy = false
    let link = Link()
    private let feed = HealthFeed()
    private var listening = false
    private var activeToken = ""

    private init() {
        link.onState = { [weak self] in self?.update() }
        link.restoreLease()
        if enabled && link.live { update() }
        link.activate()
    }

    func update() {
        guard enabled, link.live else {
            if listening { feed.stop() }
            listening = false
            samples = Snapshot()
            status = "等待 iPhone 播放"
            return
        }
        if activeToken != link.token {
            if listening { feed.stop() }
            listening = false
            samples = Snapshot()
            activeToken = link.token
        }
        status = link.reachable ? "已连接 iPhone" : "等待手机连接"
        if !listening {
            listening = true
            feed.listen { [weak self] reading in
                guard let self, self.enabled else { return }
                guard self.link.live else { self.update(); return }
                self.samples = reading
                self.link.send(reading)
            }
        } else {
            Task { await feed.refresh() }
        }
    }

    func toggle() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        message = nil
        if enabled {
            enabled = false
        } else {
            do {
                try await feed.ask()
                enabled = true
            } catch {
                message = "无法请求健康权限，请检查手表设置。"
            }
        }
        UserDefaults.standard.set(enabled,forKey:"watch.guide")
        update()
    }
}

final class WakeDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        _ = WatchModel.shared
    }
    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            if let connection = task as? WKWatchConnectivityRefreshBackgroundTask {
                Task { @MainActor in
                    // Allow the connectivity delegate to receive the new playback context.
                    for _ in 0..<40 {
                        if WCSession.default.activationState == .activated && !WCSession.default.hasContentPending { break }
                        try? await Task.sleep(for:.milliseconds(100))
                    }
                    WatchModel.shared.update()
                    connection.setTaskCompletedWithSnapshot(false)
                }
            } else { task.setTaskCompletedWithSnapshot(false) }
        }
    }
}

@main
struct NocturneWatch: App {
    @WKApplicationDelegateAdaptor(WakeDelegate.self) var delegate
    @StateObject private var model = WatchModel.shared
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            ScrollView {
                VStack(spacing:10) {
                    Label("眠屿",systemImage:"moon.stars.fill").font(.headline)
                    if model.enabled {
                        Text(model.status).font(.footnote).foregroundStyle(.secondary)
                        TimelineView(.everyMinute) { tick in
                            let recent = tick.date.addingTimeInterval(-600)
                            if let pulse = model.samples.pulses.first, pulse.at >= recent {
                                Label("\(Int(pulse.bpm.rounded())) 次/分",systemImage:"heart.fill").monospacedDigit()
                                Text(pulse.at,style:.time).font(.caption2).foregroundStyle(.secondary)
                            } else { Text("等待心率记录").font(.footnote) }
                            if let sleep = model.samples.sleep, sleep.to >= recent {
                                Text("最近记录 · " + sleep.mark.rawValue).font(.footnote)
                            } else { Text("暂无近期睡眠记录").font(.caption2).foregroundStyle(.secondary) }
                        }
                    } else {
                        Text("播放时，音乐随心率与睡眠记录逐渐放缓。")
                            .font(.footnote).multilineTextAlignment(.center).padding(.horizontal,10)
                    }
                    if let message = model.message { Text(message).font(.caption2) }
                    Button(model.enabled ? "关闭同步":"允许读取健康数据") {
                        Task { await model.toggle() }
                    }.disabled(model.busy)
                    Text("在手机「入睡引导」中开启健康调节。")
                        .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }.onChange(of:phase) { _, new in
                if new == .active { model.link.syncIfReachable(); model.update() }
            }
        }
    }
}
