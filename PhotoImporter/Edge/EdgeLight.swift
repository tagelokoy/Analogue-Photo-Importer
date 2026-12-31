import Foundation

nonisolated struct RGB: Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    init(_ red: Double, _ green: Double, _ blue: Double) {
        self.red = red / 255
        self.green = green / 255
        self.blue = blue / 255
    }

    func mixed(with other: RGB, _ amount: Double) -> RGB {
        var result = self
        result.red += (other.red - red) * amount
        result.green += (other.green - green) * amount
        result.blue += (other.blue - blue) * amount
        return result
    }

    static let white = RGB(255, 255, 255)
    static let teal = RGB(24, 190, 214)
    static let blue = RGB(90, 130, 255)
    static let green = RGB(46, 204, 113)
    static let red = RGB(255, 59, 48)
}

nonisolated enum EdgePhase: Equatable, Sendable {
    /// No card.
    case away
    /// A card was found, and its files are being read.
    case reading
    case ready
    case importing
    case finished
    /// The card disappeared, or something failed.
    case interrupted
    /// The card was removed after everything went well.
    case leaving
}

/// A stretch of the edge with one colour. `end` is how far from the port it
/// reaches: 0 is at the port, 1 is on the opposite side of the screen.
nonisolated struct EdgeSegment: Equatable, Sendable {
    var end: Double
    var color: RGB
}

/// How the edge looks at one moment. Pure arithmetic, so it can be tested
/// without a screen.
nonisolated struct EdgeLight: Sendable {
    struct Sample: Equatable, Sendable {
        var intensity: Double
        var color: RGB
        /// Extra thickness, where the light bulges into the screen.
        var bulge: Double
    }

    var phase: EdgePhase
    /// Seconds since the phase started.
    var time: Double
    /// Seconds since the card was connected. Kept apart from `time` so the
    /// first sweep plays to the end even when the card is read in an instant.
    var sinceConnected: Double
    /// Runs forever and drives the slow shimmer.
    var clock: Double
    var progress: Double
    var segments: [EdgeSegment]

    /// The light `distance` from the port, from 0 to 1.
    func sample(at distance: Double) -> Sample {
        let wave = 0.5 + 0.5 * sin(distance * 9 - clock * 1.7) * sin(distance * 4.3 + clock * 0.9)

        switch phase {
        case .away:
            return Sample(intensity: 0, color: .teal, bulge: 0)

        case .reading:
            return sweepIn(over: Sample(intensity: 0.72 + 0.28 * wave, color: .teal, bulge: 0), at: distance)

        case .ready:
            let calm = Sample(
                intensity: 0.62 + 0.2 * sin(clock * 1.6) + 0.12 * wave,
                color: RGB.teal.mixed(with: .blue, wave * 0.35),
                bulge: 0
            )
            return sweepIn(over: calm, at: distance)

        case .importing:
            guard distance <= progress else { return Sample(intensity: 0.16, color: .teal, bulge: 0) }
            let front = bump(distance, at: progress, width: 0.03)
            return Sample(
                intensity: 0.85 + 0.15 * wave,
                color: segmentColor(at: distance).mixed(with: .white, front * 0.6),
                bulge: front * 1.1 + 0.25 * wave
            )

        case .finished:
            let reach = easeOut(time / 0.9) * 1.1
            let head = bump(distance, at: reach, width: 0.06)
            let isGreen = distance < reach
            let settled = 0.95 - 0.35 * clamp((time - 1.6) / 1.5) + 0.08 * sin(clock * 1.4)
            return Sample(
                intensity: clamp((isGreen ? settled : 0.9) + head),
                color: (isGreen ? .green : segmentColor(at: distance)).mixed(with: .white, head * 0.7),
                bulge: head * 1.4 + (isGreen ? 0.4 * exp(-time) : 0)
            )

        case .interrupted:
            let reach = 1.1 - easeOut((time - 0.35) / 0.9) * 1.2
            let burst = exp(-time * 1.6)
            return Sample(
                intensity: distance < reach ? 0.95 : 0,
                color: .red,
                bulge: burst * (distance < 0.1 ? 2.4 * (1 - distance / 0.1) : 0.5)
            )

        case .leaving:
            let reach = 1.1 - easeOut(time / 0.8) * 1.2
            return Sample(intensity: distance < reach ? 0.8 : 0, color: .green, bulge: 0)
        }
    }

    func segmentColor(at distance: Double) -> RGB {
        segments.first { distance <= $0.end }?.color ?? segments.last?.color ?? .teal
    }

    /// Light that pops out of the port and runs both ways around the screen.
    private func sweepIn(over settled: Sample, at distance: Double) -> Sample {
        guard sinceConnected < 1.8 else { return settled }
        let reach = easeOut((sinceConnected - 0.2) / 1.15) * 1.12
        let head = bump(distance, at: reach, width: 0.05)
        let lit = clamp((reach - distance) * 14)
        let pop = bump(distance, at: 0, width: 0.055)
            * exp(-sinceConnected * 2.1) * max(0, sin(min(sinceConnected * 7, 2.5)))
        return Sample(
            intensity: clamp(settled.intensity * lit + head),
            color: settled.color.mixed(with: .white, clamp(head * 0.75)),
            bulge: settled.bulge + pop * 3 + head * 0.9
        )
    }

    private func bump(_ x: Double, at center: Double, width: Double) -> Double {
        exp(-pow((x - center) / width, 2))
    }

    private func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private func easeOut(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 3) }
}
