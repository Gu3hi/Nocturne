import ActivityKit
import Foundation

struct PlanetActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let scene: String
        let stage: String
        let wake: String?
        let light: Int
        let muted: Bool
    }
    let start: Date
}
