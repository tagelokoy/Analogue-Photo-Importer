import Foundation
import Observation

/// What the import wants the edge to show.
struct EdgeSnapshot: Equatable {
    var phase: EdgePhase
    var title = ""
    var detail = ""
    var progress = 0.0
    var segments: [EdgeSegment] = []
}

/// Keeps track of when things happened, so the light can be animated.
@Observable
final class EdgeState {
    private(set) var snapshot = EdgeSnapshot(phase: .away)
    private(set) var phaseStart = Date.distantPast
    private(set) var connectedAt = Date.distantPast
    private(set) var showsIsland = false
    var port = PortSide.bottom

    private var hideIsland: Task<Void, Never>?

    func show(_ new: EdgeSnapshot) {
        let old = snapshot
        snapshot = new
        guard old.phase != new.phase else { return }

        let now = Date()
        phaseStart = now
        let wasConnected = [.reading, .ready, .importing, .finished].contains(old.phase)
        if !wasConnected, new.phase == .reading || new.phase == .ready { connectedAt = now }

        hideIsland?.cancel()
        showsIsland = !new.title.isEmpty
        // During an import the island stays, otherwise it steps aside.
        let visibleFor: Duration? = switch new.phase {
        case .importing: nil
        case .reading, .ready: .seconds(2.8)
        default: .seconds(4.5)
        }
        if let visibleFor {
            hideIsland = Task {
                try? await Task.sleep(for: visibleFor)
                if !Task.isCancelled { showsIsland = false }
            }
        }
    }
}
