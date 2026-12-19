import ActivityKit
import UIKit

@MainActor
final class LivePlanet {
    private var current: Activity<PlanetActivity>?
    private var last: PlanetActivity.ContentState?
    private var attempted = false
    private var updateTask: Task<Void,Never>?

    init() {
        // Audio cannot survive a process restart.
        for old in Activity<PlanetActivity>.activities {
            Task { await old.end(nil,dismissalPolicy:.immediate) }
        }
    }

    func show(_ state: PlanetActivity.ContentState, since start: Date) {
        guard state != last else { return }
        let content = ActivityContent(state:state, staleDate:start.addingTimeInterval(8*3600))
        if let current {
            last = state
            let previous = updateTask
            updateTask = Task {
                await previous?.value
                guard !Task.isCancelled else { return }
                await current.update(content)
            }
        } else if !attempted && UIApplication.shared.applicationState == .active {
            attempted = true
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            do {
                current = try Activity.request(attributes:PlanetActivity(start:start),content:content,pushType:nil)
                last = state
            } catch {
                // MPNowPlayingInfoCenter remains available when Live Activities are unavailable.
                #if DEBUG
                print("Live Activity",error)
                #endif
            }
        }
    }

    func stop() {
        attempted = false
        last = nil
        guard let activity = current else { return }
        current = nil
        let pending = updateTask
        updateTask = nil
        Task {
            await pending?.value
            await activity.end(nil,dismissalPolicy:.immediate)
        }
    }
}
