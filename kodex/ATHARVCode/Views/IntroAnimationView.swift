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
        GeometryReader { proxy in
            ZStack {
                // Half height in reference pixels, so the 1280 x 800 layout always fits.
                ReactorScene(still: reduceMotion, half: Double(max(400, 640 * proxy.size.height / max(proxy.size.width, 1))))
                IntroHUD(still: reduceMotion).allowsHitTesting(false)
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
                    logo(t: reduceMotion ? Self.duration : timeline.date.timeIntervalSince(start) - 2.6)
                }
            }
            .accessibilityElement(children: .ignore)
        }
        .ignoresSafeArea()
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

/// The exploded reactor built by scripts/make_intro.py: points and lines in true 3D.
private struct ReactorScene: UIViewRepresentable {
    let still: Bool
    let half: Double

    func updateUIView(_ view: SCNView, context: Context) { view.pointOfView?.camera?.orthographicScale = half }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        let scene = SCNScene()
        view.scene = scene
        view.backgroundColor = UIColor(red: 0.055, green: 0.09, blue: 0.115, alpha: 1)
        view.antialiasingMode = .multisampling4X
        scene.background.contents = BundledFile.image("app/intro/backdrop.png")
        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = half
        camera.zFar = 4000
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.bloomIntensity = 0.7
        camera.bloomThreshold = 0.45
        camera.bloomBlurRadius = 6
        let eye = SCNNode()
        eye.camera = camera
        eye.position = SCNVector3(0, 0, 1500)
        scene.rootNode.addChildNode(eye)
        view.pointOfView = eye
        view.isPlaying = !still

        guard let url = BundledFile.url("app/intro/reactor.bin"), let data = try? Data(contentsOf: url) else {
            // Say so on screen instead of leaving the middle silently empty.
            let note = UILabel(frame: CGRect(x: 40, y: 40, width: 600, height: 30))
            note.text = "Missing file: app/intro/reactor.bin"
            note.textColor = .systemRed
            view.addSubview(note)
            return view
        }
        var offset = 0
        func int() -> Int {
            defer { offset += 4 }
            return Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: Int32.self) })
        }
        func float() -> Float { Float(bitPattern: UInt32(bitPattern: Int32(int()))) }

        // Same colours as the script, already dimmed because they are added together.
        let colors: [(CGFloat, CGFloat, CGFloat)] = [(0.17, 0.34, 0.35), (0.08, 0.19, 0.22), (0.52, 0.29, 0.12),
                                                    (0.22, 0.24, 0.25), (0.12, 0.14, 0.16)]
        let materials = colors.map { color -> SCNMaterial in
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = UIColor(red: color.0, green: color.1, blue: color.2, alpha: 1)
            material.blendMode = .add
            material.writesToDepthBuffer = false
            return material
        }
        // Rings are tilted so they look like the reference: axis rising at 30 degrees.
        let angle: Float = .pi / 6, k: Float = 0.62, flat = sqrt(1 - k * k)
        let axis = simd_float3(flat * cos(angle), flat * sin(angle), -k)
        let side = simd_float3(-sin(angle), cos(angle), 0)
        let tilt = simd_quatf(simd_float3x3(columns: (side, simd_cross(axis, side), axis)))
        let center = SCNVector3(-30, -20, 0)

        for _ in 0..<int() {
            let x = Float(int()), y = Float(int()), spin = CGFloat(int()) / 1000
            let holder = SCNNode(), body = SCNNode()
            holder.simdOrientation = tilt
            holder.addChildNode(body)
            for _ in 0..<int() {
                let color = int(), kind = int(), count = int()
                var vertices: [SCNVector3] = []
                vertices.reserveCapacity(count)
                for _ in 0..<count { vertices.append(SCNVector3(float(), float(), float())) }
                let element = SCNGeometryElement(indices: Array(0..<Int32(count)), primitiveType: kind == 0 ? .point : .line)
                if kind == 0 {
                    element.pointSize = 1.6
                    element.minimumPointScreenSpaceRadius = 0.6
                    element.maximumPointScreenSpaceRadius = 2
                }
                let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices)], elements: [element])
                geometry.materials = [materials[color]]
                body.addChildNode(SCNNode(geometry: geometry))
            }
            scene.rootNode.addChildNode(holder)
            let home = SCNVector3(x - 640, 400 - y, 0)
            if still { holder.position = home; continue }
            // Burst out of the core, keep turning, then fall back in before the logo.
            holder.position = center
            holder.opacity = 0
            holder.scale = SCNVector3(0.35, 0.35, 0.35)
            let delay = Double(abs(x - 610)) / 1000
            let out = SCNAction.group([.move(to: home, duration: 1.8), .fadeIn(duration: 0.8), .scale(to: 1, duration: 1.8)])
            out.timingMode = .easeInEaseOut
            let back = SCNAction.group([.move(to: center, duration: 0.9), .scale(to: 0.25, duration: 0.9), .fadeOpacity(to: 0.1, duration: 0.9)])
            back.timingMode = .easeIn
            holder.runAction(.sequence([.wait(duration: delay), out, .wait(duration: 4.4 - delay), back]))
            body.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: spin, duration: 1)))
        }
        return view
    }
}

/// Data panels around the reactor, laid out on the reference picture's 1280 x 800 grid.
private struct IntroHUD: View {
    let still: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: still)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                let fit = min(size.width / 1280, size.height / 800)
                context.translateBy(x: (size.width - 1280 * fit) / 2, y: (size.height - 800 * fit) / 2)
                context.scaleBy(x: fit, y: fit)
                // Large instrument arcs turning behind the right-hand rings.
                for (radius, speed) in [(212.0, 0.15), (196.0, -0.25)] {
                    var arc = context
                    arc.translateBy(x: 875, y: 262)
                    arc.rotate(by: .radians(t * speed))
                    arc.stroke(Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)),
                               with: .color(.white.opacity(0.18)),
                               style: StrokeStyle(lineWidth: 1.5, dash: [CGFloat(radius), 40, 6, 40]))
                }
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
                for i in 0..<5 {
                    box(Double(i * 7), 28 + Double(i) * 8, 30 + 40 * SpaceRenderer.unit(Double(i) + floor(t * 2)), 2, teal.opacity(0.6))
                }
                text("TIME TO WRITE SOME CODE", 2, 109, 7, teal)
                text("OFFLINE WORKSPACE", 2, 118, 7, teal)
                let code = ["{", "  int status = BRACE_OK;        // RETURN CODE", "  // LOAD EVERY LANGUAGE ENGINE ON THIS IPAD"]
                for (i, line) in code.enumerated() {
                    text(String(line.prefix(Int(t.truncatingRemainder(dividingBy: 6) * 30))), 175, 171 + Double(i) * 13, 7)
                }
                for (i, r) in [12.0, 20, 28, 36].enumerated() {
                    var gauge = context
                    gauge.translateBy(x: 405, y: 100)
                    gauge.rotate(by: .radians(t * (i % 2 == 0 ? 0.8 : -0.5) + Double(i)))
                    gauge.stroke(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)), with: .color(teal.opacity(0.35)),
                                 style: StrokeStyle(lineWidth: 1, dash: [CGFloat(r * 3), 9, 3, 9]))
                }
                for i in 0..<6 {
                    let x = 18 + Double(i) * 10, y = 432 - Double(i) * 20 + sin(t * 2 + Double(i)) * 3
                    context.fill(Path(ellipseIn: CGRect(x: x - 11, y: y - 11, width: 22, height: 22)), with: .radialGradient(
                        Gradient(colors: [.white.opacity(0.9), .gray.opacity(0.15)]),
                        center: CGPoint(x: x - 3, y: y - 3), startRadius: 0, endRadius: 13))
                }
                text("ATOM_VIEW", 0, 448, 11, teal)
                text("SYNTAX ENGINE", 0, 461, 7)
                for i in 0..<10 { box(Double(i) * 10, 526, 8, 5, teal.opacity(SpaceRenderer.unit(Double(i) + floor(t * 4)))) }
                for (i, line) in ["C   = COMPILED ON DEVICE", "PY  = PYTHON RUNTIME", "SQL = SQLITE DATABASE", "JS  = RUNS INSIDE HTML"].enumerated() {
                    text(line, 720, 692 + Double(i) * 9, 6)
                    text(number(i + 300, 999999), 1070, 668 + Double(i) * 9, 6)
                }
                for i in 1...5 { text("\(i)", 785, 755 + Double(i) * 7, 6) }
                text("DNA", 1258, 668, 11, teal)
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

/// Files shipped in the app folder, found by direct path like the Python runtime does.
enum BundledFile {
    static func url(_ path: String) -> URL? {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(path),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
    static func image(_ path: String) -> UIImage? { url(path).flatMap { UIImage(contentsOfFile: $0.path) } }
}
