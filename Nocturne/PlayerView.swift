import SwiftUI
import AVKit

@main
struct NocturneApp: App {
    @StateObject private var player = Player()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            PlayerView(player:player)
                .preferredColorScheme(.dark)
                .onChange(of:phase) { _, new in if new == .active { player.guidance.refresh() } }
                .onReceive(NotificationCenter.default.publisher(for:UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in
                    player.guidance.refresh()
                }
        }
    }
}

struct OutputPicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .white
        picker.activeTintColor = .systemOrange
        return picker
    }
    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}

private enum Panel: String, Identifiable {
    case mix, wake, guide, replay
    var id: String { rawValue }
}

struct PlayerView: View {
    @ObservedObject var player: Player
    @State private var panel: Panel?
    @AppStorage("night.breath") private var breathing = true
    @Environment(\.dynamicTypeSize) private var textSize
    private var plan: WakePlan { player.preferences.plan }
    private var waking: Bool { player.playing && player.dawn > 0 && !player.previewing }

    var body: some View {
        GeometryReader { geo in
            let small = geo.size.height < 700
            ScrollView {
                VStack(spacing:0) {
                    header
                    Sky(scene:player.preferences.scene, moving:player.active, dawn:player.dawn, guidance:player.guidance, breath:{ breathing ? player.breath : nil })
                        .frame(height:max(211,geo.size.height * (small ? 0.375:0.445)))
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance:25).onEnded { drag in
                            if abs(drag.translation.width) > abs(drag.translation.height) {
                                player.change(drag.translation.width < 0 ? 1:-1)
                            }
                        })
                    Text(player.name).font(.title.weight(.medium)).tracking(2)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration:0.35),value:player.name)
                        .accessibilityAddTraits(.isHeader)
                    HStack(spacing:8) {
                        ForEach(Mix.names.indices,id: \.self) { i in
                            Circle().fill(.white.opacity(i == player.preferences.scene ? 0.95:0.28))
                                .frame(width:5,height:5)
                        }
                    }.padding(.top,14).accessibilityHidden(true)
                    GuideButton(guide:player.guidance,playing:player.playing,waking:waking) { panel = .guide }
                    Spacer(minLength:small ? 6:12)
                    controls(small:small)
                    Spacer(minLength:small ? 20:34)
                    wakeRow.padding(.horizontal,28)
                }
                .padding(.top,6).padding(.bottom,small ? 10:24)
                .frame(minHeight:geo.size.height)
            }.scrollBounceBehavior(.basedOnSize)
        }
        .background(Color(red:0.015,green:0.021,blue:0.039).ignoresSafeArea())
        .sheet(item:$panel, onDismiss:{ player.stopPreview() }) { which in
            Group {
                switch which {
                case .replay: ReplayView(player:player,guide:player.guidance)
                case .guide: GuidanceView(guide:player.guidance,player:player,waking:waking)
                case .mix: MixerView(player:player).presentationDetents([.medium,.large])
                case .wake: WakeView(player:player, draft:plan)
                }
            }.presentationDragIndicator(.visible).preferredColorScheme(.dark)
        }
        .alert("播放提示",isPresented:Binding(get:{player.error != nil && panel == nil},set:{ if !$0 {player.error=nil} })) {
            Button("好") { player.error=nil }
        } message:{ Text(player.error ?? "") }
    }

    private var header: some View {
        ZStack {
            if breathing && player.playing && !waking {
                TimelineView(.periodic(from:.now,by:0.12)) { _ in
                    Text((player.breath ?? 0) < 1 ? "吸气" : "呼气")
                        .font(.headline).tracking(2).contentTransition(.opacity)
                }.accessibilityLabel("跟随星球呼吸")
            } else {
                Text(waking ? "晨醒" : "睡眠").font(.headline).tracking(2)
            }
            HStack {
                Button { panel = .mix } label:{
                    Image(systemName:"slider.horizontal.3").font(.title3).frame(width:48,height:48).contentShape(Rectangle())
                }.accessibilityLabel("声景混音")
                Spacer()
                Button { panel = .replay } label:{
                    Image(systemName:"clock.arrow.circlepath").font(.title3).frame(width:44,height:44)
                        .contentShape(Rectangle())
                }.accessibilityLabel("睡眠回放").accessibilityIdentifier("replay")
                OutputPicker().frame(width:44,height:44)
            }
        }.padding(.horizontal,19).buttonStyle(.plain)
    }

    private func controls(small:Bool) -> some View {
        HStack(spacing:small ? 28:39) {
            Button { player.change(-1) } label:{
                Image(systemName:"backward.end.fill").frame(width:48,height:48).contentShape(Rectangle())
            }.accessibilityLabel("上一个声景")
            Button { player.playing ? player.pause() : player.play() } label:{
                Image(systemName:player.playing ? (waking ? "stop.fill":"pause.fill"):"play.fill")
                    .font(.largeTitle.weight(.medium)).foregroundStyle(.black)
                    .offset(x:player.playing ? 0:2)
                    .frame(width:small ? 76:88,height:small ? 76:88)
                    .background(Color(white:0.95),in:Circle())
            }
            .accessibilityLabel(player.playing ? (waking ? "结束晨醒":"暂停播放"):"开始播放")
            .accessibilityHint("暂停后也会停止渐强唤醒")
            Button { player.change(1) } label:{
                Image(systemName:"forward.end.fill").frame(width:48,height:48).contentShape(Rectangle())
            }.accessibilityLabel("下一个声景")
        }.buttonStyle(.plain).font(.title2)
    }

    private var status: String {
        if player.preferences.mix.silent { return "混音静音，唤醒已停止" }
        if player.muted { return "当前静音，请检查音量" }
        if !plan.enabled { return "仅播放整晚声景" }
        if waking { return player.dawn >= 1 ? "已达到清晨音量" : "音乐渐强中" }
        return player.playing ? "已开启 · 提前 \(plan.rise) 分钟" : "播放后开启 · 提前 \(plan.rise) 分钟"
    }

    private var wakeRow: some View {
        Button { panel = .wake } label:{
            VStack(spacing:0) {
                Divider()
                HStack(spacing:13) {
                    Image(systemName:"sunrise").font(.title2)
                        .foregroundStyle(plan.enabled ? Color(red:1,green:0.79,blue:0.56):.secondary)
                    VStack(alignment:.leading,spacing:5) {
                        Text("渐强唤醒").font(.headline)
                        Text(status).font(.subheadline).foregroundStyle(Color(white:0.68))
                    }
                    Spacer(minLength:2)
                    if !textSize.isAccessibilitySize {
                        Text(plan.enabled ? plan.label:"关闭").font(.title.weight(.light)).monospacedDigit()
                    }
                    Image(systemName:"chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                }.padding(.vertical,18)
                if textSize.isAccessibilitySize && plan.enabled { Text(plan.label).font(.title) }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
