import AVFoundation
import MediaPlayer
import SwiftUI

private final class Synth: @unchecked Sendable {
    let pointer = tideCreate()!
    deinit { tideDestroy(pointer) }

    func source(format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { [self] _, _, count, list in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard buffers.count == 2,
                  let left = buffers[0].mData, let right = buffers[1].mData else { return -50 }
            tideRender(pointer, left.assumingMemoryBound(to: Float.self),
                       right.assumingMemoryBound(to: Float.self), count)
            return noErr
        }
    }
}

@MainActor
final class Player: NSObject, ObservableObject {
    let guidance = GuideController()
    private let planet = LivePlanet()
    private let file = LogFile()
    @Published private(set) var history: PlaybackLog
    @Published private(set) var writeFailed = false
    private var recording: UUID?
    private var playbackStart = Date()
    var breath: Double? {
        guard let synth, active, !previewing || driftProgress != nil else { return nil }
        return Double(tideBreath(synth.pointer))
    }
    func isRecordingNight(_ id: Date) -> Bool {
        guard let recording else { return false }
        return history.nights.first(where: { $0.id == id })?.sessions.last?.id == recording
    }
    func deleteNight(_ id: Date) {
        if isRecordingNight(id) {
            self.recording = nil // do not recreate a deleted night while it is playing
        }
        history.remove(id)
        persist()
    }
    private var lastSave = Date.distantPast
    private func persist() {
        lastSave = Date()
        file.save(history) { [weak self] success in
            Task { @MainActor in
                guard let self, self.writeFailed != !success else { return }
                self.writeFailed = !success
            }
        }
    }
    private func reflectPlayback(final: Bool = false) {
        guard playing else { return }
        let now = Date(), plan = preferences.plan
        let rise = previewing ? (target.map { plan.progress(at:now,target:$0,start:start) } ?? 0) : dawn
        if let recording, !previewing || final {
            let point = SoundPoint(time:now, scene:preferences.scene,
                                   volume:plan.night+(plan.morning-plan.night)*rise,dawn:rise,muted:muted,power:synth.map { tidePower($0.pointer) } ?? 0)
            var log = history
            if log.record(point,session:recording,final:final) {
                let sceneChanged = history.nights.first?.sessions.last?.points.last?.scene != point.scene
                history = log
                if final || sceneChanged || now.timeIntervalSince(lastSave) >= 120 { persist() }
            }
        }
        if !final {
            let stage = rise >= 1 ? "清晨" : rise > 0 ? "晨醒渐强" : guidance.reading.label
            planet.show(.init(scene:name,stage:stage,wake:target == nil ? nil : plan.label,
                              light:Int((rise*4).rounded()),muted:muted),since:playbackStart)
        }
    }
    @Published var preferences: Preferences {
        didSet {
            if let data = try? JSONEncoder().encode(preferences) {
                UserDefaults.standard.set(data, forKey: "night.v1")
            }
            if preferences.mix.silent {
                if active || interrupted { pause() }
                return
            }
            applyMix()
            if oldValue.scene != preferences.scene && playing { publish() }
        }
    }
    @Published private(set) var playing = false
    @Published private(set) var target: Date?
    @Published private(set) var dawn = 0.0
    @Published private(set) var previewing = false
    @Published private(set) var driftProgress: Double?
    @Published private(set) var muted = false
    @Published var error: String?
    private var start = Date()
    private var previewStart = Date()
    private var previewPlan: WakePlan?
    private var engine: AVAudioEngine?
    private var synth: Synth?
    private var clock: Timer?
    private var interrupted = false
    private var interruptedTarget: Date?
    private var hasPlayed = false
    private lazy var artwork: MPMediaItemArtwork? = {
        guard let moon = UIImage(named: "Moon.png") else { return nil }
        return MPMediaItemArtwork(boundsSize: moon.size) { _ in moon }
    }()
    private let session = AVAudioSession.sharedInstance()
    var name: String { Mix.names[preferences.scene] }
    var active: Bool { playing || previewing }

    override init() {
        let data = UserDefaults.standard.data(forKey: "night.v1") ?? Data()
        preferences = (try? JSONDecoder().decode(Preferences.self, from: data)) ?? Preferences()
        history = file.read()
        super.init()
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(interruption), name: AVAudioSession.interruptionNotification, object: session)
        nc.addObserver(self, selector: #selector(route), name: AVAudioSession.routeChangeNotification, object: session)
        nc.addObserver(self, selector: #selector(config), name: .AVAudioEngineConfigurationChange, object: nil)
        nc.addObserver(self, selector: #selector(resetMedia), name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
        commands()
    }

    func change(_ offset: Int) {
        preferences.scene = (preferences.scene + offset + Mix.names.count) % Mix.names.count
    }

    func save(_ plan: WakePlan) {
        stopPreview()
        interrupted = false
        let old = preferences.plan
        preferences.plan = plan
        if playing && (old.hour != plan.hour || old.minute != plan.minute || old.enabled != plan.enabled) {
            start = Date()
            target = plan.next(after: start)
        }
        tick()
    }

    func play() {
        guard !playing else { return }
        stopPreview()
        if preferences.mix.silent {
            error = "所有声部都已关闭。请先在混音里调高一个声部。"
            return
        }
        start = Date()
        target = preferences.plan.next(after: start)
        guidance.begin(at:start)
        playing = true
        interrupted = false
        activate()
    }

    func pause() {
        reflectPlayback(final:true)
        recording = nil
        planet.stop()
        interrupted = false
        guidance.end()
        playing = false
        driftProgress = nil
        previewing = false
        previewPlan = nil
        target = nil
        dawn = 0
        muted = false
        clock?.invalidate()
        clock = nil
        engine?.stop()
        engine = nil
        synth = nil
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        publish()
    }

    func previewDrift() {
        guard !active, !preferences.mix.silent else { return }
        previewStart = Date()
        driftProgress = 0
        previewing = true
        activate()
    }

    func preview(_ plan: WakePlan) {
        guard !previewing, !preferences.mix.silent else { return }
        previewStart = Date()
        previewPlan = plan
        previewing = true
        if playing { applyMix(); tick(); publish() } else { activate() }
    }

    func stopPreview() {
        guard previewing else { return }
        driftProgress = nil
        previewing = false
        previewPlan = nil
        if playing { applyMix(); tick(); publish() } else { pause() }
    }

    private func activate() {
        do {
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            let engine = AVAudioEngine()
            let synth = Synth()
            let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
            let source = synth.source(format: format)
            engine.attach(source)
            engine.connect(source, to: engine.mainMixerNode, format: format)
            self.synth = synth
            self.engine = engine
            applyMix()
            tick()
            try engine.start()
            if playing {
                hasPlayed = true
                playbackStart = Date()
                lastSave = .distantPast
                recording = UUID()
                reflectPlayback()
            }
            publish()
            clock?.invalidate()
            clock = Timer.scheduledTimer(timeInterval: 0.25, target: self, selector: #selector(tick),
                                         userInfo: nil, repeats: true)
            clock?.tolerance = 0.05
        } catch {
            pause()
            self.error = "无法开始播放，请检查音频设备后重试。\n" + error.localizedDescription
        }
    }

    private func applyMix() {
        guard let synth else { return }
        let m = preferences.mix, p = previewPlan ?? preferences.plan
        tideSet(synth.pointer, Float(m.sea), Float(m.rain), Float(m.wind), Float(m.pad),
                Float(p.night), Float(p.morning))
    }

    @objc private func tick() {
        guard active else { return }
        let now = Date()
        if driftProgress != nil {
            let dt = max(0,now.timeIntervalSince(previewStart))
            if dt >= 120 { stopPreview(); return }
            driftProgress = dt/120
            let x = min(1,dt/70)
            let depth = Float(x*x*(3-2*x))
            if let synth {
                tideGuide(synth.pointer,depth,depth*0.45)
                if dt > 117 { engine?.mainMixerNode.outputVolume = Float((120-dt)/3) }
            }
        } else if previewing {
            let dt = now.timeIntervalSince(previewStart)
            if dt >= 20 { stopPreview(); return }
            let x = min(1, max(0,(dt-1)/16))
            dawn = x*x*(3-2*x)
        } else if let target {
            let value = preferences.plan.progress(at: now, target: target, start: start)
            if dawn != value { dawn = value }
        } else if dawn != 0 {
            dawn = 0
        }
        if let synth {
            if playing {
                guidance.update(now)
                let guide = guidance.reading
                tideGuide(synth.pointer,Float(guide.depth),Float(guide.pace))
            }
            tideWake(synth.pointer, Float(dawn))
        }
        let silent = session.outputVolume == 0 || preferences.mix.silent
        if muted != silent { muted = silent }
        if playing && hasPlayed && engine?.isRunning == true { reflectPlayback() }
    }

    private func publish() {
        guard hasPlayed || active else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: previewing ? (driftProgress == nil ? "渐强试听":"入睡试听") : name,
            MPMediaItemPropertyArtist: "眠屿",
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: active ? 1.0 : 0.0
        ]
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func commands() {
        let c = MPRemoteCommandCenter.shared()
        for (command, action) in [(c.playCommand, 0), (c.pauseCommand, 1), (c.togglePlayPauseCommand, 2),
                                  (c.nextTrackCommand, 3), (c.previousTrackCommand, 4)] {
            command.isEnabled = true
            command.addTarget { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    switch action {
                    case 0: self.play()
                    case 1: self.pause()
                    case 2: self.active ? self.pause() : self.play()
                    case 3: self.change(1)
                    default: self.change(-1)
                    }
                }
                return .success
            }
        }
    }

    @objc nonisolated private func interruption(_ note: Notification) {
        let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        let flags = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        Task { @MainActor in
            if type == AVAudioSession.InterruptionType.began.rawValue {
                guard active else { return }
                let resume = playing
                let oldTarget = target
                pause()
                interrupted = resume
                interruptedTarget = resume ? oldTarget : nil
            } else if interrupted {
                interrupted = false
                if AVAudioSession.InterruptionOptions(rawValue: flags).contains(.shouldResume) {
                    if let old = interruptedTarget, Date().timeIntervalSince(old) > 30*60 { return }
                    guidance.begin(at:start)
                    target = interruptedTarget
                    playing = true
                    activate()
                } else { target = nil }
            }
        }
    }

    @objc nonisolated private func route(_ note: Notification) {
        guard note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ==
                AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
        Task { @MainActor in self.pause() }
    }

    @objc nonisolated private func config(_ note: Notification) {
        guard let changed = note.object as? AVAudioEngine else { return }
        Task { @MainActor in
            guard self.active, self.engine === changed, !changed.isRunning else { return }
            do { try changed.start() }
            catch { self.pause(); self.error = "音频输出已改变，请重新播放。" }
        }
    }

    @objc nonisolated private func resetMedia() {
        Task { @MainActor in
            if self.active { self.pause(); self.error = "系统音频服务已重置，请重新播放。" }
        }
    }
}
