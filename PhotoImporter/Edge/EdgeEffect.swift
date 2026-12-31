#if os(iOS)
import SwiftUI
import UIKit

/// Light around the edge of the screen, with an "island" that grows out of
/// the frame where the USB-C port is.
struct EdgeEffect: View {
    let state: EdgeState

    var body: some View {
        ZStack {
            if state.snapshot.phase != .away {
                EdgeGlow(progress: state.snapshot.progress, state: state)
                    .animation(.linear(duration: 0.35), value: state.snapshot.progress)
            }
            Island(state: state)
            PortReader { state.port = $0 }
                .frame(width: 1, height: 1)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct EdgeGlow: View, Animatable {
    var progress: Double
    let state: EdgeState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { context in
            GeometryReader { geometry in
                let light = light(at: context.date)
                let samples = EdgeGeometry
                    .points(width: geometry.size.width, height: geometry.size.height, port: state.port, count: 160)
                    .map { (turn: $0.turn, light: light.sample(at: $0.distance)) }
                let isDark = colorScheme == .dark

                ZStack {
                    layer(samples, width: 76, blur: 32) { ($0.intensity * 0.6, $0.color) }
                    layer(samples, width: 150, blur: 26) { (min(1, $0.bulge * 0.55), $0.color) }
                    layer(samples, width: 30, blur: 9) { ($0.intensity * 0.9, $0.color) }
                    layer(samples, width: 9, blur: 0.6) {
                        ($0.intensity * 0.95, $0.color.mixed(with: .white, isDark ? 0.35 : 0.15))
                    }
                }
            }
        }
    }

    private func light(at date: Date) -> EdgeLight {
        EdgeLight(
            phase: state.snapshot.phase,
            // Without motion, everything shows its settled look right away.
            time: reduceMotion ? 10 : date.timeIntervalSince(state.phaseStart),
            sinceConnected: reduceMotion ? 10 : date.timeIntervalSince(state.connectedAt),
            clock: reduceMotion ? 0 : date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000),
            progress: progress,
            segments: state.snapshot.segments
        )
    }

    private func layer(
        _ samples: [(turn: Double, light: EdgeLight.Sample)],
        width: Double,
        blur: Double,
        paint: (EdgeLight.Sample) -> (opacity: Double, color: RGB)
    ) -> some View {
        let stops = samples.map { sample in
            let (opacity, color) = paint(sample.light)
            return Gradient.Stop(
                color: Color(.sRGB, red: color.red, green: color.green, blue: color.blue, opacity: opacity),
                location: sample.turn
            )
        }
        // The corners follow the rounding of the display itself.
        return ConcentricRectangle()
            .stroke(AngularGradient(stops: stops, center: .center), lineWidth: width)
            .blur(radius: blur)
    }
}

// MARK: - Island

private struct Island: View {
    let state: EdgeState

    private static let wide = 250.0
    private static let tall = 78.0

    var body: some View {
        let side = state.port
        let isSideways = side == .left || side == .right
        // Leave the import button free when the port is at the bottom.
        let isInTheWay = state.snapshot.phase == .ready && side == .bottom
        let isShown = state.showsIsland && !isInTheWay
        let glow = glowColor

        IslandShape(side: side, amount: isShown ? 1 : 0)
            .fill(.black)
            .shadow(color: isShown ? glow.opacity(0.9) : .clear, radius: 14)
            .overlay {
                VStack(spacing: 2) {
                    Text(state.snapshot.title).fontWeight(.semibold)
                    Text(state.snapshot.detail).font(.footnote).foregroundStyle(.white.opacity(0.7))
                }
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .opacity(isShown ? 1 : 0)
                .animation(isShown ? .easeOut(duration: 0.2).delay(0.18) : .easeIn(duration: 0.1), value: isShown)
            }
            .animation(.spring(duration: 0.5, bounce: 0.35), value: isShown)
            .frame(width: Self.wide, height: Self.tall + (isSideways ? 8 : 0))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment(side))
    }

    private var glowColor: Color {
        let snapshot = state.snapshot
        let color: RGB = switch snapshot.phase {
        case .importing: snapshot.segments.first { snapshot.progress < $0.end }?.color ?? .teal
        case .finished, .leaving: .green
        case .interrupted: .red
        case .away, .reading, .ready: .teal
        }
        return Color(.sRGB, red: color.red, green: color.green, blue: color.blue)
    }

    private func alignment(_ side: PortSide) -> Alignment {
        switch side {
        case .right: .trailing
        case .left: .leading
        case .top: .top
        case .bottom: .bottom
        }
    }
}

/// Grows out of one side of its frame with soft, liquid corners.
struct IslandShape: Shape {
    var side: PortSide
    var amount: Double

    var animatableData: Double {
        get { amount }
        set { amount = newValue }
    }

    nonisolated func path(in rect: CGRect) -> Path {
        guard amount > 0.01 else { return Path() }
        let isSideways = side == .left || side == .right
        // Drawn as if it grows down from the top edge, then turned.
        let fullLength = isSideways ? rect.height : rect.width
        let fullDepth = isSideways ? rect.width : rect.height
        let depth = fullDepth * amount
        let half = fullLength / 2 * (0.35 + 0.65 * min(1.08, amount))
        let radius = min(depth * 0.5, 28)
        let neck = min(18, depth * 0.5)

        var path = Path()
        path.move(to: CGPoint(x: -half - neck, y: -4))
        path.addLine(to: CGPoint(x: -half - neck, y: 0))
        path.addQuadCurve(to: CGPoint(x: -half, y: neck), control: CGPoint(x: -half, y: 0))
        path.addLine(to: CGPoint(x: -half, y: depth - radius))
        path.addQuadCurve(to: CGPoint(x: -half + radius, y: depth), control: CGPoint(x: -half, y: depth))
        path.addLine(to: CGPoint(x: half - radius, y: depth))
        path.addQuadCurve(to: CGPoint(x: half, y: depth - radius), control: CGPoint(x: half, y: depth))
        path.addLine(to: CGPoint(x: half, y: neck))
        path.addQuadCurve(to: CGPoint(x: half + neck, y: 0), control: CGPoint(x: half, y: 0))
        path.addLine(to: CGPoint(x: half + neck, y: -4))
        path.closeSubpath()

        let (x, y, angle): (Double, Double, Double) = switch side {
        case .top: (rect.midX, rect.minY, 0)
        case .right: (rect.maxX, rect.midY, .pi / 2)
        case .bottom: (rect.midX, rect.maxY, .pi)
        case .left: (rect.minX, rect.midY, -.pi / 2)
        }
        return path.applying(CGAffineTransform(translationX: x, y: y).rotated(by: angle))
    }
}

// MARK: - Port

/// Finds out which side of the screen the port is on, from how the iPad is
/// held. The port sits at the bottom when the iPad is upright.
private struct PortReader: UIViewRepresentable {
    let found: (PortSide) -> Void

    func makeUIView(context: Context) -> ReaderView { ReaderView() }

    func updateUIView(_ view: ReaderView, context: Context) {
        view.found = found
        view.read()
    }

    final class ReaderView: UIView {
        var found: ((PortSide) -> Void)?
        private var timer: Task<Void, Never>?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            timer?.cancel()
            guard window != nil else { return }
            // Turning the iPad half around changes no sizes, so there is no
            // layout pass to react to.
            timer = Task { [weak self] in
                while !Task.isCancelled {
                    self?.read()
                    try? await Task.sleep(for: .seconds(0.5))
                }
            }
        }

        func read() {
            guard let orientation = window?.windowScene?.effectiveGeometry.interfaceOrientation else { return }
            let side: PortSide = switch orientation {
            case .landscapeRight: .right
            case .landscapeLeft: .left
            case .portraitUpsideDown: .top
            default: .bottom
            }
            guard side != last else { return }
            last = side
            #if DEBUG
            if ProcessInfo.processInfo.environment["PHOTOIMPORTER_EDGE"] != nil { return }
            #endif
            let found = found
            Task { found?(side) }
        }

        private var last: PortSide?
    }
}
#endif
