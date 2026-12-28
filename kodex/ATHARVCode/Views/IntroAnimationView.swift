import SwiftUI
import SceneKit

/// Symbols feed a core, an exploded reactor assembles around it, then collapses into the Brace logo.
struct IntroAnimationView: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private static let duration = 7.4

    var body: some View {
        ZStack {
            ReactorScene(still: reduceMotion).accessibilityHidden(true)
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
                logo(t: reduceMotion ? Self.duration : timeline.date.timeIntervalSince(start))
            }
        }
        .ignoresSafeArea()
        .overlay { IntroSides(still: reduceMotion).allowsHitTesting(false).accessibilityHidden(true) }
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

/// A real 3D reactor: rings fly in along one axis, spin, then collapse into the core.
private struct ReactorScene: UIViewRepresentable {
    let still: Bool

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        let scene = SCNScene()
        view.scene = scene
        view.backgroundColor = UIColor(red: 0.027, green: 0.063, blue: 0.082, alpha: 1)
        view.antialiasingMode = .multisampling4X

        let teal = UIColor(red: 0.39, green: 0.90, blue: 0.89, alpha: 1)
        let orange = UIColor(red: 1.0, green: 0.60, blue: 0.27, alpha: 1)
        func glow(_ geometry: SCNGeometry, _ color: UIColor) -> SCNNode {
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = color
            geometry.materials = [material]
            return SCNNode(geometry: geometry)
        }

        let camera = SCNCamera()
        camera.wantsHDR = true
        camera.bloomIntensity = 1.3
        camera.bloomThreshold = 0.35
        camera.bloomBlurRadius = 14
        camera.fieldOfView = 45
        camera.projectionDirection = .horizontal
        let eye = SCNNode()
        eye.camera = camera
        eye.position = SCNVector3(0, 0, 17)
        scene.rootNode.addChildNode(eye)

        let machine = SCNNode()
        machine.eulerAngles = SCNVector3(0.15, -0.75, 0.55)
        scene.rootNode.addChildNode(machine)

        // Each ring is built around its own z axis, which is the machine's axis.
        let layers: [(z: Float, r: CGFloat)] = [(-6, 0.8), (-5, 1.1), (-3.6, 1.9), (-3, 3), (-2.4, 2.5), (-1.8, 2.1),
                                               (1.8, 2.2), (2.4, 2.8), (3, 3.3), (3.6, 2.4), (5, 1.3), (6, 0.8)]
        for (index, layer) in layers.enumerated() {
            let ring = SCNNode()
            let color = index % 3 == 2 ? orange : teal
            for (scale, pipe) in [(1.0, 0.035), (0.82, 0.09), (0.62, 0.02)] {
                let torus = glow(SCNTorus(ringRadius: layer.r * scale, pipeRadius: pipe), color.withAlphaComponent(pipe > 0.05 ? 0.45 : 1))
                torus.eulerAngles.x = .pi / 2
                ring.addChildNode(torus)
            }
            let tooth = glow(SCNBox(width: 0.07, height: 0.28, length: 0.3, chamferRadius: 0), color)
            for i in 0..<48 {
                let a = Float(i) / 48 * 2 * .pi
                let node = tooth.clone()
                node.position = SCNVector3(cos(a) * Float(layer.r) * 1.1, sin(a) * Float(layer.r) * 1.1, 0)
                node.eulerAngles.z = a - .pi / 2
                if i % 4 != 0 { node.scale = SCNVector3(0.6, 0.5, 0.5) }
                ring.addChildNode(node)
            }
            machine.addChildNode(ring)
            let spin = CGFloat(index % 2 == 0 ? 2 : -2) * .pi
            if still {
                ring.position.z = layer.z
                continue
            }
            ring.position.z = layer.z * 4
            ring.opacity = 0
            let arrive = SCNAction.group([.move(to: SCNVector3(0, 0, layer.z), duration: 1.6), .fadeIn(duration: 1.2)])
            arrive.timingMode = .easeOut
            let collapse = SCNAction.group([.move(to: SCNVector3(0, 0, layer.z * 0.05), duration: 1.0), .fadeOpacity(to: 0.15, duration: 1.0)])
            collapse.timingMode = .easeIn
            ring.runAction(.sequence([.wait(duration: 0.3 + Double(abs(layer.z)) * 0.12), arrive,
                                      .wait(duration: 2.2 - Double(abs(layer.z)) * 0.12), collapse]))
            ring.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: spin, duration: 9)))
        }

        let core = SCNNode()
        let spark = SCNSphere(radius: 0.028)
        spark.segmentCount = 6
        let hot = glow(spark, orange)
        for i in 0..<500 {
            let seed = Double(i) + 1
            let a = Float(SpaceRenderer.unit(seed)) * 2 * .pi
            let y = Float(SpaceRenderer.unit(seed * 3)) * 2 - 1
            let d = Float(0.4 + 0.35 * SpaceRenderer.unit(seed * 7))
            let node = hot.clone()
            node.position = SCNVector3(cos(a) * sqrt(1 - y * y) * d, y * d, sin(a) * sqrt(1 - y * y) * d)
            core.addChildNode(node)
        }
        machine.addChildNode(core.flattenedClone())
        if !still {
            machine.runAction(.rotateBy(x: 0, y: 0.45, z: -0.1, duration: 7))
            eye.runAction(.move(to: SCNVector3(0, 0, 14), duration: 7))
        }
        view.isPlaying = !still
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {}
}

/// Small moving gauges and rings down both sides of the intro.
private struct IntroSides: View {
    let still: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: still)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                for side in [0.0, 1.0] {
                    let x = side == 0 ? 24.0 : size.width - 74
                    for i in 0..<14 {
                        let length = 10 + 40 * abs(sin(t * 1.7 + Double(i) * 0.6 + side))
                        context.fill(Path(CGRect(x: x, y: size.height * 0.36 + Double(i) * 11, width: length, height: 3)),
                                     with: .color((i % 5 == 0 ? Color.orange : BraceStyle.cyan).opacity(0.6)))
                    }
                    for (i, height) in [0.22, 0.78].enumerated() {
                        for r in [14.0, 24.0] {
                            var ring = context
                            ring.translateBy(x: x + 25, y: size.height * height)
                            ring.rotate(by: .radians(t * (r > 20 ? -0.8 : 1.4) + Double(i)))
                            ring.stroke(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)),
                                        with: .color(BraceStyle.cyan.opacity(0.55)),
                                        style: StrokeStyle(lineWidth: 1.5, dash: [CGFloat(r), 8, 3, 8]))
                        }
                    }
                }
            }
        }
    }
}
