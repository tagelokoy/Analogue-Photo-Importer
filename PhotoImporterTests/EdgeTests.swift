import Foundation
import Testing
@testable import PhotoImporter

struct EdgeTests {
    private func light(_ phase: EdgePhase, time: Double = 10, connected: Double = 10, progress: Double = 0) -> EdgeLight {
        EdgeLight(
            phase: phase, time: time, sinceConnected: connected, clock: 3, progress: progress,
            segments: [EdgeSegment(end: 0.5, color: MediaKind.photo.color), EdgeSegment(end: 1, color: MediaKind.raw.color)]
        )
    }

    @Test func pointsStartAtThePortAndHaveNoSeam() throws {
        for (port, turn) in [(PortSide.right, 0.0), (.bottom, 0.25), (.left, 0.5), (.top, 0.75)] {
            let points = EdgeGeometry.points(width: 1210, height: 834, port: port, count: 400)
            #expect(points.first?.turn == 0)
            #expect(points.last?.turn == 1)
            #expect(points.first?.distance == points.last?.distance)
            #expect(zip(points, points.dropFirst()).allSatisfy { $0.turn <= $1.turn })
            let nearest = try #require(points.min { $0.distance < $1.distance })
            #expect(nearest.distance < 0.01)
            #expect(abs(nearest.turn - turn) < 0.01 || abs(nearest.turn - turn) > 0.99)
            #expect(points.allSatisfy { (0...1).contains($0.distance) })
        }
    }

    @Test func lightRunsOutFromThePort() {
        // Early on, only the part near the port is lit. Later, everything is.
        #expect(light(.reading, connected: 0.4).sample(at: 0.05).intensity > 0.4)
        #expect(light(.reading, connected: 0.4).sample(at: 0.95).intensity < 0.05)
        #expect(light(.reading, connected: 3).sample(at: 0.95).intensity > 0.4)
        #expect(light(.away).sample(at: 0).intensity == 0)
    }

    @Test func importColoursFollowTheFiles() {
        let half = light(.importing, progress: 0.8)
        #expect(half.segmentColor(at: 0.2) == MediaKind.photo.color)
        #expect(half.segmentColor(at: 0.7) == MediaKind.raw.color)
        #expect(half.sample(at: 0.3).intensity > 0.8)
        #expect(half.sample(at: 0.95).intensity < 0.2)
    }

    @Test func progressReachesTheEndExactly() {
        let progress = EdgeProgress([(100, MediaKind.photo.color), (10_000, MediaKind.raw.color)])
        #expect(progress.position(copiedBytes: 0) == 0)
        #expect(progress.position(copiedBytes: 10_100) == 1)
        // Few bytes of photos still get a visible part of the edge.
        #expect(progress.segments[0].end > 0.05)
        let steps = stride(from: Int64(0), through: 10_100, by: 50).map { progress.position(copiedBytes: $0) }
        #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(EdgeProgress([]).position(copiedBytes: 5) == 1)
    }
}
