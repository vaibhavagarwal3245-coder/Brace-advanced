import SwiftUI

/// Symbols feed a core, an exploded reactor assembles around it, then collapses into the Brace logo.
struct IntroAnimationView: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private static let duration = 7.4
    private static let symbols = ["{", "}", "</>", ";", "( )", "=>", "#", "++", "[ ]", "&&", "def", "int", "::", "!="]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion)) { timeline in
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

    private static let teal = Color(red: 0.39, green: 0.90, blue: 0.89)
    private static let orange = Color(red: 1.0, green: 0.60, blue: 0.27)
    private static let backdrop = Color(red: 0.027, green: 0.063, blue: 0.082)

    /// Position along the axis (-1...1), radius, and ring style.
    private static let layers: [(p: Double, r: Double, kind: Int)] = [
        (-0.62, 0.07, 0), (-0.54, 0.10, 1), (-0.47, 0.06, 3), (-0.36, 0.17, 2), (-0.30, 0.27, 0), (-0.25, 0.23, 1), (-0.19, 0.19, 2),
        (0.20, 0.21, 2), (0.25, 0.27, 1), (0.31, 0.31, 0), (0.37, 0.24, 2), (0.47, 0.08, 3), (0.55, 0.13, 1), (0.62, 0.08, 0),
    ]

    private func draw(_ context: inout GraphicsContext, size: CGSize, t: Double) {
        let w = Double(size.width), h = Double(size.height), unit = min(w, h)
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Self.backdrop))
        var grid = Path()
        for x in stride(from: 0.0, to: w, by: 44) { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: h)) }
        for y in stride(from: 0.0, to: h, by: 44) { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: w, y: y)) }
        context.stroke(grid, with: .color(Self.teal.opacity(0.05)), lineWidth: 1)

        let merge = ease((t - 4.6) / 1.1)
        readouts(&context, w: w, h: h, t: t)

        var glow = context
        glow.blendMode = .plusLighter
        glow.translateBy(x: w / 2, y: h / 2)

        // Code symbols are pulled into the core.
        for i in 0..<48 {
            let seed = Double(i) + 1
            let k = ease((t - SpaceRenderer.unit(seed) * 0.8) / 2.6)
            if k >= 1 { continue }
            var symbol = glow
            symbol.opacity = (1 - k) * ease(t / 0.5)
            symbol.draw(Text(Self.symbols[i % Self.symbols.count])
                .font(.system(size: 14 + 8 * SpaceRenderer.unit(seed * 3), design: .monospaced))
                .foregroundColor(i % 4 == 0 ? Self.orange : Self.teal),
                at: CGPoint(x: (SpaceRenderer.unit(seed * 7) - 0.5) * w * 1.2 * (1 - k),
                            y: (SpaceRenderer.unit(seed * 11) - 0.5) * h * 1.2 * (1 - k)))
        }

        // Slow push-in and sway so the assembly reads as a 3D object.
        var axis = glow
        let zoom = 0.92 + 0.14 * ease(t / 4.6)
        axis.scaleBy(x: zoom, y: zoom)
        axis.rotate(by: .radians(-min(1.1, max(0.55, atan2(h, w))) + 0.07 * sin(t * 0.7)))
        let length = hypot(w, h) * 0.62

        func reactor(_ target: GraphicsContext) {
            var spine = Path()
            for offset in [-0.05, 0.0, 0.05] {
                spine.move(to: CGPoint(x: -length * 0.66 * (1 - merge), y: offset * unit))
                spine.addLine(to: CGPoint(x: length * 0.66 * (1 - merge), y: offset * unit))
            }
            target.stroke(spine, with: .color(Self.teal.opacity(0.18)), style: StrokeStyle(lineWidth: 1, dash: [2, 7], dashPhase: t * 30))
            for layer in Self.layers where layer.p < 0 { ring(target, layer, t: t, unit: unit, length: length, merge: merge) }
            core(target, t: t, unit: unit, merge: merge)
            for layer in Self.layers where layer.p > 0 { ring(target, layer, t: t, unit: unit, length: length, merge: merge) }
        }

        // Bloom pass first, then the sharp detail on top.
        var bloom = axis
        bloom.addFilter(.blur(radius: 10))
        bloom.drawLayer { soft in
            var light = soft
            light.blendMode = .plusLighter
            reactor(light)
        }
        reactor(axis)

        // Drifting dust in front of the machine.
        var dust = Path()
        for i in 0..<220 {
            let seed = Double(i) + 500
            let x = (SpaceRenderer.unit(seed) * w + t * (6 + 20 * SpaceRenderer.unit(seed * 3))).truncatingRemainder(dividingBy: max(w, 1)) - w / 2
            let y = (SpaceRenderer.unit(seed * 7) - 0.5) * h
            let d = 0.6 + 1.6 * SpaceRenderer.unit(seed * 11)
            dust.addEllipse(in: CGRect(x: x, y: y, width: d, height: d))
        }
        glow.fill(dust, with: .color(Self.teal.opacity(0.35)))

        // Shockwave, then the braces open around the logo.
        let burst = ease((t - 4.8) / 1.1)
        guard burst > 0 else { return }
        let r = unit * 0.8 * burst
        glow.stroke(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)),
                    with: .color(Self.teal.opacity(1 - burst)), lineWidth: 3)
        var braces = glow
        braces.opacity = burst
        braces.addFilter(.shadow(color: Self.teal, radius: 22))
        for (glyph, side) in [("{", -1.0), ("}", 1.0)] {
            braces.draw(Text(glyph).font(.system(size: unit * 0.46, weight: .ultraLight, design: .rounded)).foregroundColor(.white),
                        at: CGPoint(x: side * unit * (0.34 + 0.15 * (1 - burst)), y: 0))
        }
    }

    private func ring(_ context: GraphicsContext, _ layer: (p: Double, r: Double, kind: Int),
                      t: Double, unit: Double, length: Double, merge: Double) {
        let e = ease((t - 0.3 - abs(layer.p) * 1.3) / 1.5)
        guard e > 0 else { return }
        var c = context
        c.translateBy(x: layer.p * length * (1 + (1 - e) * 1.6) * (1 - merge * 0.93), y: 0)
        c.opacity = e * (1 - merge * 0.6)
        let r = layer.r * unit * (0.4 + 0.6 * e) * (1 - merge * 0.25)
        let spin = t * (layer.kind % 2 == 0 ? 1.0 : -1.0)

        func oval(_ scale: Double) -> Path {
            Path(ellipseIn: CGRect(x: -r * scale * 0.45, y: -r * scale, width: r * scale * 0.9, height: r * scale * 2))
        }
        func dots(_ scale: Double, _ count: Int, _ color: Color, _ speed: Double) {
            var path = Path()
            for i in 0..<count {
                let a = Double(i) / Double(count) * 2 * .pi + spin * speed
                let j = scale * (1 + (SpaceRenderer.unit(Double(i)) - 0.5) * 0.07)
                path.addRect(CGRect(x: cos(a) * r * 0.45 * j, y: sin(a) * r * j, width: 2, height: 2))
            }
            c.fill(path, with: .color(color))
        }
        func line(_ scale: Double, _ color: Color, _ width: Double, _ dash: [CGFloat], _ speed: Double) {
            c.stroke(oval(scale), with: .color(color), style: StrokeStyle(lineWidth: width, dash: dash, dashPhase: spin * speed))
        }

        // Thickness: dim slices behind each ring, joined by struts.
        for slice in 1...4 {
            var back = c
            back.translateBy(x: -Double(slice) * unit * 0.007, y: 0)
            back.stroke(oval(1), with: .color(Self.teal.opacity(0.28 / Double(slice))), lineWidth: 1.5)
        }
        var teeth = Path(), struts = Path(), bolts = Path()
        for i in 0..<72 {
            let a = Double(i) / 72 * 2 * .pi + spin * 0.25
            let x = cos(a) * r * 0.45, y = sin(a) * r
            teeth.move(to: CGPoint(x: x * 1.02, y: y * 1.02))
            teeth.addLine(to: CGPoint(x: x * (i % 6 == 0 ? 1.17 : 1.07), y: y * (i % 6 == 0 ? 1.17 : 1.07)))
            if i % 6 == 0 {
                struts.move(to: CGPoint(x: x, y: y))
                struts.addLine(to: CGPoint(x: x - unit * 0.028, y: y))
                bolts.addEllipse(in: CGRect(x: x * 1.2 - 2.5, y: y * 1.2 - 2.5, width: 5, height: 5))
            }
        }
        c.stroke(teeth, with: .color(Self.teal.opacity(0.55)), lineWidth: 1)
        c.stroke(struts, with: .color(.white.opacity(0.35)), lineWidth: 1)
        c.stroke(bolts, with: .color(layer.kind == 2 ? Self.orange : Self.teal), lineWidth: 1)
        dots(1.28, 130, Self.teal.opacity(0.35), -0.1)
        dots(0.4, 40, Self.orange.opacity(0.8), 0.6)

        switch layer.kind {
        case 0:
            line(1, Self.teal.opacity(0.8), 1, [], 0)
            line(0.88, Self.teal.opacity(0.7), 5, [2, 5], 24)
            dots(1.12, 90, Self.teal, 0.15)
        case 1:
            dots(1, 100, Self.teal, 0.2)
            dots(0.78, 56, .white.opacity(0.6), -0.4)
            line(0.55, Self.teal.opacity(0.6), 1, [6, 4], 20)
        case 2:
            line(1, Self.orange, 2, [CGFloat(r * 0.7), CGFloat(r * 0.3)], 50)
            line(0.82, Self.teal.opacity(0.6), 1.5, [], 0)
            line(0.66, Self.teal.opacity(0.55), 7, [1, 4], -30)
            dots(0.92, 48, Self.orange, -0.3)
        default:
            for k in -5...5 {
                var coil = c
                coil.translateBy(x: Double(k) * unit * 0.006, y: 0)
                coil.stroke(oval(1), with: .color(k % 3 == 0 ? Self.teal : Self.orange),
                            style: StrokeStyle(lineWidth: 1.5, dash: [3, 3], dashPhase: spin * 40))
            }
        }
    }

    private func core(_ context: GraphicsContext, t: Double, unit: Double, merge: Double) {
        let e = ease((t - 1.4) / 1.4)
        guard e > 0 else { return }
        var c = context
        c.opacity = e * (1 - merge * 0.75)
        let r = unit * (0.13 + 0.03 * merge) * e
        c.fill(Path(ellipseIn: CGRect(x: -r * 2, y: -r * 2, width: r * 4, height: r * 4)),
               with: .radialGradient(Gradient(colors: [Self.orange.opacity(0.35), .clear]), center: .zero, startRadius: 0, endRadius: r * 2))
        var hot = Path(), cool = Path()
        for i in 0..<1600 {
            let seed = Double(i) + 1
            let a = SpaceRenderer.unit(seed) * 2 * .pi + t * (0.2 + SpaceRenderer.unit(seed * 3) * 0.5)
            let d = sqrt(SpaceRenderer.unit(seed * 7)) * r * (1 + 0.08 * sin(t * 3 + seed))
            let dot = CGRect(x: cos(a) * d, y: sin(a) * d * 0.85, width: 2, height: 2)
            if i % 5 == 0 { cool.addRect(dot) } else { hot.addRect(dot) }
        }
        // Orbiting coils around the core.
        for i in 0..<7 {
            var orbit = c
            orbit.rotate(by: .radians(Double(i) * .pi / 7 + t * 0.6))
            orbit.stroke(Path(ellipseIn: CGRect(x: -r * 1.25, y: -r * 0.4, width: r * 2.5, height: r * 0.8)),
                         with: .color((i % 2 == 0 ? Self.orange : Self.teal).opacity(0.45)),
                         style: StrokeStyle(lineWidth: 1.2, dash: [14, 6, 2, 6], dashPhase: t * 60))
        }
        c.fill(hot, with: .color(Self.orange))
        c.fill(cool, with: .color(Self.teal))
    }

    private func readouts(_ context: inout GraphicsContext, w: Double, h: Double, t: Double) {
        var c = context
        c.opacity = ease((t - 0.6) / 1.0)
        c.draw(Text(t < 4.6 ? "ASSEMBLING CORE" : "CORE ONLINE").font(.system(size: 22, design: .monospaced)).foregroundColor(.white),
               at: CGPoint(x: 28, y: 64), anchor: .leading)
        c.fill(Path(CGRect(x: 28, y: 84, width: 220 * min(1, t / 4.6), height: 3)), with: .color(t < 4.6 ? Self.orange : Self.teal))
        for (i, name) in ["C", "C++", "Python", "SQL", "HTML", "JavaScript"].enumerated() {
            var row = c
            row.opacity = ease((t - 1.2 - Double(i) * 0.3) / 0.4)
            row.draw(Text(name).font(.system(size: 13, design: .monospaced)).foregroundColor(Self.teal),
                     at: CGPoint(x: 28, y: h - 170 + Double(i) * 20), anchor: .leading)
        }
        var wave = Path()
        for i in 0..<Int(w / 6) {
            let v = 3 + abs(sin(Double(i) * 0.4 + t * 4) * SpaceRenderer.unit(Double(i))) * 16
            wave.addRect(CGRect(x: Double(i) * 6, y: h - 28 - v / 2, width: 2, height: v))
        }
        c.fill(wave, with: .color(Self.teal.opacity(0.5)))
    }

    private func ease(_ x: Double) -> Double {
        let c = min(max(x, 0), 1)
        return c * c * (3 - 2 * c)
    }
}
