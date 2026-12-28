import SwiftUI

/// Three scenes: symbols drifting in space, converging into braces, then the Brace logo.
struct IntroAnimationView: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private static let duration = 7.4
    private static let symbols = ["{", "}", "</>", ";", "( )", "=>", "#", "++", "[ ]", "&&", "def", "int", "::", "!="]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? Self.duration : timeline.date.timeIntervalSince(start)
            ZStack {
                Canvas { context, size in draw(&context, size: size, t: t) }
                    .accessibilityHidden(true)
                logo(t: t)
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .bottomTrailing) {
            Button("Skip intro", action: onFinish)
                .font(.system(.body, design: .rounded).weight(.semibold))
                .padding(.horizontal, 20).padding(.vertical, 11)
                .background(.white.opacity(0.10), in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.25)))
                .foregroundStyle(.white)
                .padding(28)
        }
        .task {
            start = Date()
            let seconds = reduceMotion ? 1.8 : Self.duration
            do { try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) } catch { return }
            onFinish()
        }
    }

    private func logo(t: Double) -> some View {
        let reveal = ease((t - 4.8) / 1.0)
        let tag = ease((t - 5.5) / 0.8)
        return VStack(spacing: 14) {
            Text("brace")
                .font(.system(size: 84, weight: .black, design: .rounded))
                .foregroundStyle(BraceStyle.glow)
                .overlay {
                    // A band of light passes across the letters once.
                    GeometryReader { geo in
                        LinearGradient(colors: [.clear, .white.opacity(0.9), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.35)
                            .offset(x: -geo.size.width * 0.4 + geo.size.width * 1.5 * ease((t - 5.3) / 1.3))
                    }
                    .mask(Text("brace").font(.system(size: 84, weight: .black, design: .rounded)))
                }
                .shadow(color: BraceStyle.violet.opacity(0.8), radius: 24)
                .scaleEffect(0.7 + 0.3 * reveal)
                .opacity(reveal)
            Text("Write it. Run it. Offline.")
                .font(.system(.title3, design: .rounded).weight(.medium))
                .foregroundStyle(.white.opacity(0.88))
                .opacity(tag)
                .offset(y: 14 * (1 - tag))
        }
        .accessibilityElement(children: .combine)
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, t: Double) {
        SpaceRenderer.draw(&context, size: size, time: t)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let unit = min(size.width, size.height)
        let gather = ease((t - 2.4) / 2.0)
        let morph = ease((t - 4.6) / 0.9)

        // Scene 2: tilted rings turning around the meeting point.
        let ringStrength = ease((t - 2.9) / 1.0)
        if ringStrength > 0 {
            for i in 0..<3 {
                var ring = context
                ring.translateBy(x: center.x, y: center.y)
                ring.rotate(by: .radians(t * (0.5 + Double(i) * 0.25) * (i == 1 ? -1 : 1)))
                let r = unit * (0.30 + Double(i) * 0.06) * (1.4 - 0.4 * ringStrength)
                let rect = CGRect(x: -r, y: -r * 0.42, width: r * 2, height: r * 0.84)
                ring.stroke(Path(ellipseIn: rect), with: .linearGradient(
                    Gradient(colors: [BraceStyle.cyan.opacity(0.8 * ringStrength), .clear, BraceStyle.pink.opacity(0.6 * ringStrength)]),
                    startPoint: CGPoint(x: -r, y: 0), endPoint: CGPoint(x: r, y: 0)), lineWidth: 1.5)
            }
        }

        // Symbols float (scene 1), then fly into the two brace outlines with light trails (scene 2).
        let resolved = Self.symbols.map {
            context.resolve(Text($0).font(.system(size: 26, weight: .bold, design: .monospaced)).foregroundColor(BraceStyle.cyan))
        }
        let count = 64
        for i in 0..<count {
            let seed = Double(i) + 1
            let depth = 0.5 + SpaceRenderer.unit(seed * 3)
            let home = CGPoint(
                x: SpaceRenderer.unit(seed * 5) * size.width + sin(t * depth * 0.6 + seed) * 30 * depth,
                y: SpaceRenderer.unit(seed * 11) * size.height + cos(t * depth * 0.5 + seed) * 26 * depth)
            let target = bracePoint(index: i, count: count, center: center, height: unit * 0.46)
            func position(_ p: Double) -> CGPoint {
                let swirl = sin(p * .pi) * unit * 0.16
                return CGPoint(x: home.x + (target.x - home.x) * p + cos(seed) * swirl,
                               y: home.y + (target.y - home.y) * p + sin(seed) * swirl)
            }
            let now = position(gather)
            let alpha = (0.35 + 0.45 * (depth - 0.5)) * (1 - morph) * ease(t / 0.8)
            if gather > 0.02 && gather < 0.98 {
                var trail = Path()
                trail.move(to: position(max(0, gather - 0.12)))
                trail.addLine(to: now)
                context.stroke(trail, with: .color(BraceStyle.violet.opacity(0.6 * alpha)), lineWidth: 2 * depth)
            }
            var symbol = context
            symbol.opacity = alpha
            symbol.translateBy(x: now.x, y: now.y)
            symbol.scaleBy(x: depth * (1 - 0.45 * gather), y: depth * (1 - 0.45 * gather))
            symbol.draw(resolved[i % resolved.count], at: .zero)
        }

        // The assembled braces glow, then part to frame the logo (scene 3).
        let braces = ease((t - 3.9) / 0.8)
        guard braces > 0 else { return }
        let spread = unit * 0.20 * morph
        for (glyph, side) in [("{", -1.0), ("}", 1.0)] {
            var layer = context
            layer.opacity = braces
            layer.addFilter(.shadow(color: BraceStyle.violet, radius: 26))
            let text = layer.resolve(Text(glyph)
                .font(.system(size: unit * 0.46, weight: .ultraLight, design: .rounded))
                .foregroundColor(.white.opacity(1 - 0.35 * morph)))
            layer.draw(text, at: CGPoint(x: center.x + side * (unit * 0.17 + spread), y: center.y))
        }

        // A burst of light at the moment of transformation, followed by ripples.
        for i in 0..<3 {
            let p = (t - 4.6 - Double(i) * 0.28) / 1.6
            if p > 0 && p < 1 {
                let r = unit * 0.75 * p
                context.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                               with: .color(BraceStyle.cyan.opacity(0.55 * (1 - p))), lineWidth: 2)
            }
        }
    }

    /// Point on the outline of "{" (even indices) or "}" (odd indices).
    private func bracePoint(index: Int, count: Int, center: CGPoint, height: Double) -> CGPoint {
        let side: Double = index % 2 == 0 ? -1 : 1
        let p = Double(index / 2) / Double(count / 2 - 1)
        let y = (p - 0.5) * height
        let fromMiddle = abs(p - 0.5) * 2
        let tip = pow(max(0, 1 - fromMiddle * 4), 2) * 0.10
        let hook = pow(max(0, fromMiddle - 0.75) * 4, 2) * 0.09
        let x = height * (0.37 + tip - hook)
        return CGPoint(x: center.x + side * x, y: center.y + y)
    }

    private func ease(_ x: Double) -> Double {
        let c = min(max(x, 0), 1)
        return c * c * (3 - 2 * c)
    }
}
