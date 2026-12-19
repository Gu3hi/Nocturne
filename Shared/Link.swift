import Foundation
import WatchConnectivity

// Only a short-lived session ID travels by application context. Health readings
// travel directly to the reachable paired phone and are never queued on disk.
@MainActor
final class Link: NSObject, WCSessionDelegate {
    var onState: (() -> Void)?
    var onReadings: ((Snapshot) -> Void)?
    private(set) var token = ""
    private var until = Date.distantPast
    private var sequence = 0.0
    #if os(iOS)
    private(set) var confirmed = false
    #endif
    private var session: WCSession?
    var live: Bool { !token.isEmpty && Date() < until }
    var reachable: Bool { session?.activationState == .activated && session?.isReachable == true }

    #if os(watchOS)
    // Restore just the previous lease on a HealthKit background launch, before
    // WCSession completes activation. No heart rate or sleep samples are saved.
    func restoreLease() {
        let defaults = UserDefaults.standard
        token = defaults.string(forKey:"sync.lease") ?? ""
        until = Date(timeIntervalSince1970:defaults.double(forKey:"sync.until"))
    }
    #endif

    func activate() {
        guard WCSession.isSupported() else { return }
        session = .default
        session?.delegate = self
        session?.activate()
    }
    #if os(iOS)
    var paired: Bool { session?.activationState == .activated && session?.isPaired == true }
    var installed: Bool { paired && session?.isWatchAppInstalled == true }

    func request(_ active: Bool) {
        token = active ? UUID().uuidString : ""
        until = active ? Date().addingTimeInterval(24*3600) : .distantPast
        publish()
    }

    private var state: [String:Any] {
        ["night":token,"until":until.timeIntervalSince1970,"issued":Date().timeIntervalSince1970]
    }

    private func publish() {
        guard paired, let session else { return }
        if installed || confirmed { try? session.updateApplicationContext(state) }
        if reachable { session.sendMessage(state,replyHandler:nil,errorHandler:{ _ in }) }
    }

    // The watch can reach the phone before iOS refreshes its installation cache.
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String:Any],
                             replyHandler: @escaping ([String:Any]) -> Void) {
        guard message["request"] as? String == "playback" else { replyHandler([:]); return }
        Task { @MainActor in
            confirmed = true
            replyHandler(state)
            onState?()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData messageData: Data) {
        guard let packet = try? JSONDecoder().decode(Packet.self,from:messageData) else { return }
        Task { @MainActor in
            guard live, packet.token == token else { return }
            onReadings?(packet.samples)
        }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in confirmed = false; publish(); onState?() }
    }
    #else
    private func requestPlayback() {
        guard reachable else { return }
        session?.sendMessage(["request":"playback"],replyHandler:{ [weak self] state in
            Task { @MainActor in self?.receive(state) }
        },errorHandler:{ _ in })
    }

    func syncIfReachable() { requestPlayback() }

    func send(_ samples: Snapshot) {
        guard live, reachable, let data = try? JSONEncoder().encode(Packet(token:token,samples:samples)) else { return }
        session?.sendMessageData(data,replyHandler:nil,errorHandler:{ _ in })
    }
    private func receive(_ state: [String:Any]) {
        let issued = state["issued"] as? Double ?? 0
        guard issued >= sequence else { return }
        sequence = issued
        token = state["night"] as? String ?? ""
        until = Date(timeIntervalSince1970:state["until"] as? Double ?? 0)
        UserDefaults.standard.set(token,forKey:"sync.lease")
        UserDefaults.standard.set(until.timeIntervalSince1970,forKey:"sync.until")
        onState?()
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String:Any]) {
        Task { @MainActor in receive(message) }
    }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String:Any]) {
        Task { @MainActor in receive(applicationContext) }
    }
    #endif

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        Task { @MainActor in
            guard activationState == .activated else { onState?(); return }
            #if os(iOS)
            publish()
            onState?()
            #else
            receive(session.receivedApplicationContext)
            requestPlayback()
            #endif
        }
    }
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            #if os(iOS)
            if reachable { publish() }
            #else
            requestPlayback()
            #endif
            onState?()
        }
    }
    private struct Packet: Codable { let token: String; let samples: Snapshot }
}
