import SwiftUI
import SceneKit

/// Home screen: a 3D solar system. The sun opens all files; each planet is a language.
struct LauncherView: View {
    @EnvironmentObject private var store: ProjectStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: String?

    static let planets: [(name: String, color: UIColor)] = [
        ("C", .systemTeal), ("C++", .systemPurple), ("Python", .systemYellow), ("SQL", .systemOrange),
        ("HTML", .systemPink), ("JavaScript", .systemGreen), ("Swift", .systemRed), ("Lua", .systemBlue),
    ]

    var body: some View {
        ZStack {
            SolarSystem(still: reduceMotion) { name in
                if name == "files" { router.open(.files) } else { picked = name }
            }
            .ignoresSafeArea()
            VStack(alignment: .leading) {
                Text("Brace Space").font(.system(size: 44, weight: .black, design: .rounded)).foregroundStyle(BraceStyle.glow)
                Text("Tap the sun for all files, or a planet for a language. Drag to rotate, pinch to zoom.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.75))
                Spacer()
                HStack(spacing: 12) {
                    Button { router.open(.files) } label: { pill("All files", icon: "sun.max.fill") }
                    Menu {
                        ForEach(Self.planets, id: \.name) { planet in Button(planet.name) { picked = planet.name } }
                    } label: { pill("Languages", icon: "globe") }
                    Menu {
                        ForEach(store.recentFiles, id: \.url) { item in
                            Button(item.name) { store.open(item.url); router.go(.workspace) }
                        }
                    } label: { pill("Recent", icon: "clock") }
                    Button { router.open(.settings) } label: { pill("Settings", icon: "gearshape.fill") }
                    Button { router.go(.intro) } label: { pill("Replay", icon: "play.circle.fill") }
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .fullScreenCover(isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } })) {
            if let language = picked { fileList(language) }
        }
    }

    private func fileList(_ language: String) -> some View {
        let files = store.allFiles(for: language)
        return NavigationStack {
            List {
                if files.isEmpty { Text("No \(language) files yet").foregroundStyle(.secondary) }
                ForEach(files, id: \.path) { url in
                    Button {
                        picked = nil
                        store.languageFilter = language
                        store.open(url)
                        router.go(.workspace)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(url.lastPathComponent).font(.system(.body, design: .monospaced))
                            Text(url.deletingLastPathComponent().lastPathComponent).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Button {
                    picked = nil
                    store.navigateToProjectRoot()
                    store.openOrCreateLanguageFile(language)
                    router.go(.workspace)
                } label: {
                    Label(files.isEmpty ? "Create a \(language) file" : "Open the main \(language) file",
                          systemImage: files.isEmpty ? "plus" : "doc")
                }
            }
            .scrollContentBackground(.hidden)
            .background(CometField().ignoresSafeArea())
            .navigationTitle("\(language) files")
            .toolbar { Button("Close") { picked = nil } }
        }
        .preferredColorScheme(.dark)
    }

    private func pill(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(.white.opacity(0.10), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.22)))
    }

}

/// Twinkling stars with comets crossing, behind the file list.
private struct CometField: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                SpaceRenderer.draw(&context, size: size, time: t)
                for i in 0..<4 {
                    let seed = Double(i) + 3
                    let p = (t / (4 + Double(i)) + SpaceRenderer.unit(seed)).truncatingRemainder(dividingBy: 1)
                    let head = CGPoint(x: size.width * (1.2 - 1.5 * p), y: size.height * (SpaceRenderer.unit(seed * 5) * 0.7 + 0.45 * p))
                    let tail = CGPoint(x: head.x + 150, y: head.y - 45)
                    var path = Path()
                    path.move(to: head)
                    path.addLine(to: tail)
                    context.stroke(path, with: .linearGradient(Gradient(colors: [.white, BraceStyle.cyan.opacity(0)]),
                                                               startPoint: head, endPoint: tail), lineWidth: 3)
                    context.fill(Path(ellipseIn: CGRect(x: head.x - 3, y: head.y - 3, width: 6, height: 6)), with: .color(.white))
                }
            }
        }
    }
}

private struct SolarSystem: UIViewRepresentable {
    let still: Bool
    let onSelect: (String) -> Void

    final class Coordinator: NSObject {
        var onSelect: (String) -> Void = { _ in }
        @objc func tap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? SCNView else { return }
            var node = view.hitTest(gesture.location(in: view), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue]).first?.node
            while let current = node {
                if let name = current.name { onSelect(name); return }
                node = current.parent
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func updateUIView(_ view: SCNView, context: Context) { context.coordinator.onSelect = onSelect }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        let scene = SCNScene()
        view.scene = scene
        view.antialiasingMode = .multisampling4X
        scene.background.contents = SpaceArt.nebula()
        let root = scene.rootNode

        func flat(_ geometry: SCNGeometry, _ contents: Any) -> SCNNode {
            geometry.firstMaterial?.diffuse.contents = contents
            geometry.firstMaterial?.lightingModel = .constant
            geometry.firstMaterial?.isDoubleSided = true
            return SCNNode(geometry: geometry)
        }
        func label(_ text: String, height: Float) -> SCNNode {
            let shape = SCNText(string: text, extrusionDepth: 0)
            shape.font = UIFont.systemFont(ofSize: 12, weight: .bold)
            shape.flatness = 0.1
            let node = flat(shape, UIColor(white: 0.82, alpha: 1))
            let box = node.boundingBox
            node.pivot = SCNMatrix4MakeTranslation((box.max.x + box.min.x) / 2, 0, 0)
            node.scale = SCNVector3(0.06, 0.06, 0.06)
            node.position.y = height
            node.constraints = [SCNBillboardConstraint()]
            return node
        }
        func spin(_ node: SCNNode, _ seconds: Double) {
            if !still { node.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: seconds))) }
        }

        // Sun: turbulent surface plus a breathing corona that always faces the camera.
        let sun = flat(SCNSphere(radius: 2.1), SpaceArt.sun())
        sun.name = "files"
        spin(sun, 40)
        root.addChildNode(sun)
        let corona = flat(SCNPlane(width: 8, height: 8), SpaceArt.halo())
        corona.geometry?.firstMaterial?.blendMode = .add
        corona.geometry?.firstMaterial?.writesToDepthBuffer = false
        corona.constraints = [SCNBillboardConstraint()]
        corona.name = "files"
        if !still {
            corona.runAction(.repeatForever(.sequence([.scale(to: 1.08, duration: 2), .scale(to: 1, duration: 2)])))
        }
        root.addChildNode(corona)
        let title = label("All files", height: 2.6)
        title.name = "files"
        root.addChildNode(title)

        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .omni
        light.light?.intensity = 1300
        root.addChildNode(light)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 450
        root.addChildNode(ambient)

        // Orbit colour, two surface colours, size, rings and starting angle for each planet.
        let looks: [(orbit: UIColor, base: UIColor, band: UIColor, size: CGFloat, rings: Bool, angle: Float)] = [
            (.cyan, .darkGray, .systemTeal, 0.48, false, -100),
            (.magenta, .systemPurple, .white, 0.72, true, -25),
            (.systemOrange, .brown, .systemYellow, 0.70, true, 62),
            (.systemYellow, .brown, .systemOrange, 0.62, true, 170),
            (.systemPink, .systemRed, .systemPink, 0.78, false, -68),
            (.systemGreen, .systemGreen, .systemYellow, 0.68, true, 68),
            (.systemRed, .red, .black, 0.68, false, 176),
            (.systemBlue, .systemBlue, .white, 0.82, true, -40),
        ]
        for (i, item) in LauncherView.planets.enumerated() {
            let look = looks[i]
            let distance = 3.5 + Float(i) * 1.2
            root.addChildNode(flat(SCNTorus(ringRadius: CGFloat(distance), pipeRadius: 0.022), look.orbit.withAlphaComponent(0.9)))

            let pivot = SCNNode()
            pivot.eulerAngles.y = look.angle * .pi / 180
            let holder = SCNNode()
            holder.name = item.name
            holder.position.x = distance
            let sphere = SCNSphere(radius: look.size)
            sphere.firstMaterial?.diffuse.contents = SpaceArt.planet(look.base, look.band, seed: Double(i))
            sphere.firstMaterial?.lightingModel = .lambert
            let body = SCNNode(geometry: sphere)
            spin(body, 8)
            holder.addChildNode(body)
            if look.rings {
                for (k, scale) in [1.35, 1.55, 1.72].enumerated() {
                    let ring = flat(SCNTorus(ringRadius: look.size * scale, pipeRadius: k == 1 ? 0.045 : 0.018),
                                    look.band.withAlphaComponent(0.65))
                    ring.eulerAngles.x = 0.3
                    holder.addChildNode(ring)
                }
            }
            holder.addChildNode(label(item.name, height: Float(look.size) + 0.3))
            pivot.addChildNode(holder)
            root.addChildNode(pivot)
            spin(pivot, 110 + Double(i) * 35)
        }
        root.addChildNode(flat(SCNTorus(ringRadius: 13.1, pipeRadius: 0.008), UIColor(white: 1, alpha: 0.25)))

        // Asteroid belt between the Python and SQL orbits.
        let rock = SCNSphere(radius: 0.05)
        rock.segmentCount = 5
        rock.firstMaterial?.diffuse.contents = UIColor(red: 0.75, green: 0.55, blue: 0.3, alpha: 1)
        rock.firstMaterial?.lightingModel = .constant
        let belt = SCNNode()
        for i in 0..<650 {
            let seed = Double(i) + 9
            let a = Float(SpaceRenderer.unit(seed)) * 2 * .pi
            let d = 6.2 + Float(SpaceRenderer.unit(seed * 3)) * 0.6
            let node = SCNNode(geometry: rock)
            node.position = SCNVector3(cos(a) * d, Float(SpaceRenderer.unit(seed * 5) - 0.5) * 0.25, sin(a) * d)
            let size = Float(0.4 + SpaceRenderer.unit(seed * 7))
            node.scale = SCNVector3(size, size, size)
            belt.addChildNode(node)
        }
        let flatBelt = belt.flattenedClone()
        spin(flatBelt, 150)
        root.addChildNode(flatBelt)

        let star = SCNSphere(radius: 0.07)
        star.segmentCount = 5
        star.firstMaterial?.lightingModel = .constant
        let stars = SCNNode()
        for i in 0..<500 {
            let seed = Double(i) + 1
            let a = Float(SpaceRenderer.unit(seed)) * 2 * .pi
            let y = Float(SpaceRenderer.unit(seed * 3)) * 2 - 1
            let node = SCNNode(geometry: star)
            node.position = SCNVector3(cos(a) * sqrt(1 - y * y) * 60, y * 60, sin(a) * sqrt(1 - y * y) * 60)
            stars.addChildNode(node)
        }
        root.addChildNode(stars.flattenedClone())

        let camera = SCNCamera()
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.bloomIntensity = 0.5
        camera.bloomThreshold = 0.85
        camera.bloomBlurRadius = 8
        camera.fieldOfView = 60
        camera.projectionDirection = .horizontal
        camera.zFar = 200
        let eye = SCNNode()
        eye.camera = camera
        eye.position = SCNVector3(0, 13, 21)
        eye.look(at: SCNVector3Zero)
        root.addChildNode(eye)
        view.pointOfView = eye
        view.allowsCameraControl = true
        view.defaultCameraController.interactionMode = .orbitTurntable
        view.defaultCameraController.target = SCNVector3Zero
        view.isPlaying = true
        view.rendersContinuously = !still

        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:))))
        return view
    }
}

/// Textures painted in code, so the app ships no image files.
private enum SpaceArt {
    /// Smooth value noise, several octaves.
    static func noise(_ x: Double, _ y: Double) -> Double {
        func value(_ x: Double, _ y: Double) -> Double {
            let ix = x.rounded(.down), iy = y.rounded(.down)
            let fx = x - ix, fy = y - iy
            let u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy)
            func h(_ a: Double, _ b: Double) -> Double { SpaceRenderer.unit(a * 1.7 + b * 57.3) }
            let top = h(ix, iy) * (1 - u) + h(ix + 1, iy) * u
            let bottom = h(ix, iy + 1) * (1 - u) + h(ix + 1, iy + 1) * u
            return top * (1 - v) + bottom * v
        }
        var total = 0.0, amplitude = 0.5, scale = 1.0
        for _ in 0..<4 { total += value(x * scale, y * scale) * amplitude; amplitude *= 0.5; scale *= 2 }
        return total
    }

    static func paint(_ width: Int, _ height: Int, _ color: (Double, Double) -> (Double, Double, Double)) -> UIImage {
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let c = color(Double(x) / Double(width), Double(y) / Double(height))
                let i = (y * width + x) * 4
                pixels[i] = UInt8(min(max(c.0, 0), 1) * 255)
                pixels[i + 1] = UInt8(min(max(c.1, 0), 1) * 255)
                pixels[i + 2] = UInt8(min(max(c.2, 0), 1) * 255)
            }
        }
        let image = pixels.withUnsafeMutableBytes { buffer -> CGImage? in
            CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
        return image.map { UIImage(cgImage: $0) } ?? UIImage()
    }

    static func sun() -> UIImage {
        paint(384, 192) { u, v in
            let warp = noise(u * 14, v * 14)
            let n = noise(u * 24 + warp * 3, v * 24 + warp * 3)
            let heat = max(0, min(1, (n - 0.3) * 2.2))
            return (0.85 + heat * 0.3, 0.25 + heat * 0.7, heat * heat * 0.45)
        }
    }

    static func planet(_ base: UIColor, _ band: UIColor, seed: Double) -> UIImage {
        var a: (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0), b = a
        base.getRed(&a.0, green: &a.1, blue: &a.2, alpha: &a.3)
        band.getRed(&b.0, green: &b.1, blue: &b.2, alpha: &b.3)
        return paint(256, 128) { u, v in
            let n = noise(u * 8 + seed * 9, v * 8)
            let stripe = 0.5 + 0.5 * sin(v * 34 + n * 7 + seed)
            let m = stripe * 0.75
            let shade = 0.75 + n * 0.5
            return ((Double(a.0) * (1 - m) + Double(b.0) * m) * shade,
                    (Double(a.1) * (1 - m) + Double(b.1) * m) * shade,
                    (Double(a.2) * (1 - m) + Double(b.2) * m) * shade)
        }
    }

    /// Orange glow on black; drawn with additive blending, so black is invisible.
    static func halo() -> UIImage {
        paint(256, 256) { u, v in
            let d = hypot(u - 0.5, v - 0.5) * 2
            let flare = noise(atan2(v - 0.5, u - 0.5) * 5, d * 6)
            let g = pow(max(0, 1 - d), 2) * (0.7 + flare)
            return (g * 1.3, g * 0.6, g * 0.12)
        }
    }

    /// Deep blue sky with a teal cloud on the left and a violet one on the right.
    static func nebula() -> UIImage {
        paint(512, 384) { u, v in
            let n = noise(u * 7, v * 7), fine = noise(u * 22 + 5, v * 22)
            func cloud(_ x: Double, _ y: Double) -> Double {
                max(0, 1 - hypot(u - x, (v - y) * 1.3) * 3.2) * max(0, n * 1.8 + fine - 0.8) * 1.6
            }
            let teal = cloud(0.12, 0.32) + cloud(0.78, 0.42) * 0.7
            let violet = cloud(0.9, 0.22) + cloud(0.72, 0.1) * 0.6
            return (0.03 + violet * 0.65, 0.055 + teal * 0.42 + violet * 0.3, 0.085 + teal * 0.45 + violet * 0.08)
        }
    }
}
