import SwiftUI
import SceneKit
import simd

/// Symbols feed a core, an exploded reactor assembles around it, then collapses into the Brace logo.
struct IntroAnimationView: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private static let duration = 10.0

    var body: some View {
        ZStack {
            ReactorScene(still: reduceMotion).accessibilityHidden(true)
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
                logo(t: reduceMotion ? Self.duration : timeline.date.timeIntervalSince(start) - 2.6)
            }
        }
        .ignoresSafeArea()
        .overlay { IntroHUD(still: reduceMotion).allowsHitTesting(false).accessibilityHidden(true) }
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

    private func ease(_ x: Double) -> Double {
        let c = min(max(x, 0), 1)
        return c * c * (3 - 2 * c)
    }
}

/// Exploded reactor in real 3D: dotted rings, end coils and a dense core on a diagonal axis.
private struct ReactorScene: UIViewRepresentable {
    let still: Bool

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        let scene = SCNScene()
        view.scene = scene
        view.backgroundColor = UIColor(red: 0.055, green: 0.090, blue: 0.115, alpha: 1)
        view.antialiasingMode = .multisampling4X

        let teal = UIColor(red: 0.45, green: 0.80, blue: 0.82, alpha: 1)
        let orange = UIColor(red: 0.95, green: 0.55, blue: 0.25, alpha: 1)
        let pale = UIColor(white: 0.75, alpha: 1)

        func paint(_ geometry: SCNGeometry, _ color: UIColor) -> SCNNode {
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = color
            geometry.materials = [material]
            return SCNNode(geometry: geometry)
        }
        func ring(_ radius: CGFloat, _ pipe: CGFloat, _ color: UIColor, z: Float = 0) -> SCNNode {
            let node = paint(SCNTorus(ringRadius: radius, pipeRadius: pipe), color)
            node.eulerAngles.x = .pi / 2
            node.position.z = z
            return node
        }
        // Thousands of tiny points are cheap as one geometry.
        func cloud(_ points: [SCNVector3], _ color: UIColor) -> SCNNode {
            let element = SCNGeometryElement(indices: (0..<Int32(points.count)).map { $0 }, primitiveType: .point)
            element.pointSize = 0.035
            element.minimumPointScreenSpaceRadius = 0.8
            element.maximumPointScreenSpaceRadius = 2.2
            return paint(SCNGeometry(sources: [SCNGeometrySource(vertices: points)], elements: [element]), color)
        }
        func random(_ i: Int, _ k: Double) -> Float { Float(SpaceRenderer.unit(Double(i) * k + k)) }
        func dotted(_ radius: Float, _ count: Int, spread: Float, depth: Float) -> [SCNVector3] {
            (0..<count).map { i in
                let a = Float(i) / Float(count) * 2 * .pi
                let r = radius + (random(i, 3.1) - 0.5) * spread
                return SCNVector3(cos(a) * r, sin(a) * r, (random(i, 7.7) - 0.5) * depth)
            }
        }
        func disc(_ radius: Float) -> SCNNode {
            let node = SCNNode()
            let r = CGFloat(radius)
            for (scale, pipe, color) in [(1.0, 0.012, teal), (0.9, 0.035, teal.withAlphaComponent(0.35)), (0.78, 0.012, pale),
                                         (0.66, 0.025, orange), (0.60, 0.010, teal), (0.45, 0.008, pale.withAlphaComponent(0.5))] {
                node.addChildNode(ring(r * scale, pipe, color))
            }
            node.addChildNode(cloud(dotted(radius * 1.12, 240, spread: 0.06, depth: 0.1), teal))
            node.addChildNode(cloud(dotted(radius * 1.26, 110, spread: 0.04, depth: 0.05), pale))
            node.addChildNode(cloud(dotted(radius * 0.84, 500, spread: radius * 0.1, depth: 0.2), teal.withAlphaComponent(0.8)))
            node.addChildNode(cloud(dotted(radius * 0.72, 220, spread: radius * 0.05, depth: 0.3), orange))
            let tooth = paint(SCNBox(width: 0.025, height: 0.14, length: 0.08, chamferRadius: 0), teal.withAlphaComponent(0.8))
            let bolt = paint(SCNTorus(ringRadius: 0.07, pipeRadius: 0.015), pale)
            bolt.eulerAngles.x = .pi / 2
            for i in 0..<72 {
                let a = Float(i) / 72 * 2 * .pi
                let part = tooth.clone()
                part.position = SCNVector3(cos(a) * radius * 1.04, sin(a) * radius * 1.04, 0)
                part.eulerAngles.z = a - .pi / 2
                node.addChildNode(part)
                if i % 6 == 0 {
                    let knob = bolt.clone()
                    knob.position = SCNVector3(cos(a) * radius * 0.95, sin(a) * radius * 0.95, 0.12)
                    node.addChildNode(knob)
                }
            }
            return node
        }
        // The ribbed cylinder near each end.
        func coil() -> SCNNode {
            let node = SCNNode()
            for i in 0..<14 { node.addChildNode(ring(0.55, 0.04, i % 4 == 0 ? teal : orange, z: Float(i) * 0.11 - 0.7)) }
            node.addChildNode(cloud((0..<700).map { i in
                let a = random(i, 1.3) * 2 * .pi
                return SCNVector3(cos(a) * 0.62, sin(a) * 0.62, random(i, 2.9) * 1.5 - 0.75)
            }, orange))
            return node
        }

        let camera = SCNCamera()
        camera.wantsHDR = true
        camera.bloomIntensity = 0.6
        camera.bloomThreshold = 0.55
        camera.bloomBlurRadius = 6
        camera.fieldOfView = 46
        camera.projectionDirection = .horizontal
        let eye = SCNNode()
        eye.camera = camera
        eye.position = SCNVector3(0, 0, 22)
        scene.rootNode.addChildNode(eye)

        let machine = SCNNode()
        // Lower-left end is nearer the viewer, upper-right end farther, as in the reference.
        machine.simdOrientation = simd_quatf(from: simd_float3(0, 0, 1), to: simd_normalize(simd_float3(0.74, 0.42, -0.53)))
        scene.rootNode.addChildNode(machine)

        let parts: [(node: SCNNode, z: Float)] = [
            (disc(0.9), -9.2), (disc(1.1), -8.4), (coil(), -7.2), (disc(1.3), -6.2), (disc(2.5), -5.0), (disc(3.0), -4.2), (disc(2.4), -3.4),
            (disc(2.6), 3.4), (disc(3.3), 4.3), (disc(2.9), 5.1), (disc(1.8), 6.1), (coil(), 7.2), (disc(1.1), 8.4), (disc(0.8), 9.2),
        ]
        for (index, part) in parts.enumerated() {
            machine.addChildNode(part.node)
            if still { part.node.position.z = part.z; continue }
            part.node.position.z = part.z * 3
            part.node.opacity = 0
            let delay = 0.3 + Double(abs(part.z)) * 0.08
            let arrive = SCNAction.group([.move(to: SCNVector3(0, 0, part.z), duration: 1.6), .fadeIn(duration: 1.2)])
            arrive.timingMode = .easeOut
            let collapse = SCNAction.group([.move(to: SCNVector3(0, 0, part.z * 0.05), duration: 1.0), .fadeOpacity(to: 0.12, duration: 1.0)])
            collapse.timingMode = .easeIn
            part.node.runAction(.sequence([.wait(duration: delay), arrive, .wait(duration: 5.2 - delay), collapse]))
            part.node.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: index % 2 == 0 ? 0.6 : -0.6, duration: 3)))
        }

        // Core: a lumpy orange ball of points between two flanges.
        let core = SCNNode()
        func lump(_ count: Int, _ k: Double) -> [SCNVector3] {
            (0..<count).map { i in
                let a = random(i, k) * 2 * .pi
                let y = random(i, k + 1.7) * 2 - 1
                let x = cos(a) * sqrt(1 - y * y), z = sin(a) * sqrt(1 - y * y)
                let d = 1.35 * (0.75 + 0.25 * sin(x * 7) * sin(y * 6) * sin(z * 8) + 0.2 * random(i, k + 3.3))
                return SCNVector3(x * d, y * d, z * d * 1.15)
            }
        }
        core.addChildNode(cloud(lump(5000, 1.9), orange))
        core.addChildNode(cloud(lump(1500, 5.3), teal))
        for z: Float in [-1.8, -1.55, 1.55, 1.8] {
            core.addChildNode(ring(1.1, 0.05, abs(z) > 1.6 ? teal : orange, z: z))
            let rim = cloud(dotted(1.25, 200, spread: 0.1, depth: 0.1), pale)
            rim.position.z = z
            core.addChildNode(rim)
        }
        machine.addChildNode(core)
        if !still {
            core.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 2 * .pi, duration: 14)))
            eye.runAction(.move(to: SCNVector3(0, 0, 20), duration: 9))
        }
        view.isPlaying = !still
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {}
}

/// Data panels around the reactor, laid out on the reference picture's 1280 x 800 grid.
private struct IntroHUD: View {
    let still: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: still)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                context.scaleBy(x: size.width / 1280, y: size.height / 800)
                let teal = Color(red: 0.45, green: 0.85, blue: 0.86)
                let panel = Color(red: 0.05, green: 0.25, blue: 0.28).opacity(0.7)
                func text(_ string: String, _ x: Double, _ y: Double, _ points: Double = 9, _ color: Color = .white.opacity(0.55)) {
                    context.draw(Text(string).font(.system(size: points, design: .monospaced)).foregroundColor(color),
                                 at: CGPoint(x: x, y: y), anchor: .leading)
                }
                func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Color) {
                    context.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(color))
                }
                func number(_ i: Int, _ digits: Int) -> String {
                    String(Int(SpaceRenderer.unit(Double(i) + floor(t * 2 + Double(i) * 0.3)) * Double(digits)))
                }
                box(100, 103, 312, 52, panel)
                text("ANALYSING DATA", 181, 129, 23, .white.opacity(0.9))
                text("LOADING BRACE WORKSPACE", 181, 147, 8)
                box(137, 72, 184, 2, teal.opacity(0.6))
                box(125, 85, 196, 2, .white.opacity(0.7))
                for i in 0..<24 { text(number(i, 90000), 8 + Double(i % 3) * 38, (i < 12 ? 196 : 262) + Double(i % 12 / 3) * 9, 8) }
                for i in 0..<12 { text(number(i + 40, 9000), 8 + Double(i % 3) * 36, 660 + Double(i / 3) * 9, 8) }
                text("REACTOR CORE", 722, 603, 19, .white.opacity(0.9))
                text("TEMPERATURES", 720, 631, 11, teal)
                for (i, name) in ["REACTOR", "HEAT EXCHANGE", "COOLING TOWER"].enumerated() {
                    text(name, 720, 648 + Double(i) * 11)
                    text(number(i + 70, 300), 812, 648 + Double(i) * 11)
                }
                box(920, 588, 312, 52, panel)
                text("RADIATION_SYSTEM_CHECK", 925, 598, 10)
                for i in 0..<4 { text(number(i + 90, 100) + "%", 925 + Double(i) * 62, 616, 15, teal) }
                for i in 0..<14 {
                    box(950 + Double(i % 3) * 25, 664 + Double(i) * 4.6, 24, 4, teal.opacity(0.2 + 0.6 * SpaceRenderer.unit(Double(i) + floor(t * 3))))
                }
                text("WAVEFORM", 732, 781)
                for i in 0..<140 {
                    let v = 2 + abs(sin(Double(i) * 0.5 + t * 5) * SpaceRenderer.unit(Double(i))) * 18
                    box(795 + Double(i) * 3, 779 - v / 2, 1.5, v, teal.opacity(0.7))
                }
                text("31°", 2, 757, 24, teal)
                box(0, 776, 697, 1, .white.opacity(0.2))
                text("SECTION NAME", 645, 784, 7)
                for i in 0..<16 { box(1220 + Double(i % 2) * 15, 76 + Double(i) * 19, 13, 13, teal.opacity(SpaceRenderer.unit(Double(i) + floor(t)) * 0.9)) }
                for i in 0..<60 { text(number(i + 200, 999999), 1258, 110 + Double(i) * 11.5, 6) }
                for y in [32.0, 257, 352, 456, 551] { text("GT_A", 1258, y, 11, .white.opacity(0.85)) }
            }
        }
    }
}
