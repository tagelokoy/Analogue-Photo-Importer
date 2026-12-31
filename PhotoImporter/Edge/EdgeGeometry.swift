import Foundation

/// The side of the screen where the USB-C port is right now.
nonisolated enum PortSide: String, Sendable {
    case right, bottom, left, top
}

/// Places points along the edge of the screen.
nonisolated enum EdgeGeometry {
    struct Point: Equatable, Sendable {
        /// Direction from the middle of the screen, clockwise from the right.
        /// 0 to 1 is one full turn, as in an angular gradient.
        var turn: Double
        /// Distance along the edge from the port: 0 at the port, 1 opposite.
        var distance: Double
    }

    /// Evenly spaced along the edge and sorted by direction, with a point at
    /// both 0 and 1 so the gradient has no seam.
    static func points(width: Double, height: Double, port: PortSide, count: Int) -> [Point] {
        guard width > 0, height > 0, count > 0 else { return [] }
        let length = 2 * (width + height)

        // Measured clockwise from the top left corner.
        let portPosition = switch port {
        case .top: width / 2
        case .right: width + height / 2
        case .bottom: width * 1.5 + height
        case .left: width * 2 + height * 1.5
        }

        func distance(_ position: Double) -> Double {
            let gap = abs(position - portPosition)
            return min(gap, length - gap) / (length / 2)
        }

        func turn(_ position: Double) -> Double {
            let (x, y): (Double, Double) = switch position {
            case ..<width: (position, 0)
            case ..<(width + height): (width, position - width)
            case ..<(2 * width + height): (2 * width + height - position, height)
            default: (0, length - position)
            }
            let angle = atan2(y - height / 2, x - width / 2) / (2 * .pi)
            return angle < 0 ? angle + 1 : angle
        }

        var points = (0..<count).map { index in
            let position = length * Double(index) / Double(count)
            return Point(turn: turn(position), distance: distance(position))
        }
        let seam = distance(width + height / 2)
        points.append(Point(turn: 0, distance: seam))
        points.append(Point(turn: 1, distance: seam))
        return points.sorted { $0.turn < $1.turn }
    }
}

/// Translates import progress to a position along the edge.
///
/// A stretch grows with the square root of its size. Otherwise a few
/// gigabytes of video would leave no visible room for the photos.
nonisolated struct EdgeProgress: Equatable, Sendable {
    private(set) var segments: [EdgeSegment] = []
    private var byteEnds: [Double] = []

    init(_ parts: [(bytes: Int64, color: RGB)]) {
        let weights = parts.map { Double(max(1, $0.bytes)).squareRoot() }
        let total = weights.reduce(0, +)
        var end = 0.0
        var bytes = 0.0
        for (part, weight) in zip(parts, weights) {
            end += weight / total
            bytes += Double(max(1, part.bytes))
            segments.append(EdgeSegment(end: end, color: part.color))
            byteEnds.append(bytes)
        }
    }

    func position(copiedBytes: Int64) -> Double {
        let copied = Double(copiedBytes)
        var byteStart = 0.0
        var start = 0.0
        for (segment, byteEnd) in zip(segments, byteEnds) {
            if copied < byteEnd {
                return start + (segment.end - start) * max(0, copied - byteStart) / (byteEnd - byteStart)
            }
            byteStart = byteEnd
            start = segment.end
        }
        return 1
    }
}
