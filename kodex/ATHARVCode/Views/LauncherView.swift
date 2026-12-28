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
                Text("brace").font(.system(size: 44, weight: .black, design: .rounded)).foregroundStyle(BraceStyle.glow)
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
        view.backgroundColor = UIColor(red: 0.015, green: 0.012, blue: 0.045, alpha: 1)
        view.antialiasingMode = .multisampling4X
        let root = scene.rootNode

        func planet(_ radius: CGFloat, _ color: UIColor, lit: Bool) -> SCNNode {
            let image = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 128)).image { drawing in
                color.setFill()
                drawing.fill(CGRect(x: 0, y: 0, width: 256, height: 128))
                for i in 0..<90 {
                    let seed = Double(i) + Double(radius) * 100
                    UIColor(white: i % 2 == 0 ? 0 : 1, alpha: 0.16).setFill()
                    drawing.cgContext.fillEllipse(in: CGRect(x: SpaceRenderer.unit(seed) * 256, y: SpaceRenderer.unit(seed * 3) * 128,
                                                             width: 6 + SpaceRenderer.unit(seed * 5) * 40, height: 3 + SpaceRenderer.unit(seed * 7) * 8))
                }
            }
            let sphere = SCNSphere(radius: radius)
            sphere.firstMaterial?.diffuse.contents = image
            sphere.firstMaterial?.lightingModel = lit ? .lambert : .constant
            return SCNNode(geometry: sphere)
        }
        func label(_ text: String, height: Float) -> SCNNode {
            let shape = SCNText(string: text, extrusionDepth: 0)
            shape.font = UIFont.systemFont(ofSize: 10, weight: .bold)
            shape.firstMaterial?.lightingModel = .constant
            let node = SCNNode(geometry: shape)
            let box = node.boundingBox
            node.pivot = SCNMatrix4MakeTranslation((box.max.x + box.min.x) / 2, 0, 0)
            node.scale = SCNVector3(0.055, 0.055, 0.055)
            node.position.y = height
            node.constraints = [SCNBillboardConstraint()]
            return node
        }
        func spin(_ node: SCNNode, _ seconds: Double) {
            if !still { node.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: seconds))) }
        }

        let sun = planet(1.8, .orange, lit: false)
        sun.name = "files"
        spin(sun, 30)
        root.addChildNode(sun)
        let title = label("All files", height: 2.2)
        title.name = "files"
        root.addChildNode(title)

        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .omni
        light.light?.intensity = 1500
        root.addChildNode(light)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 250
        root.addChildNode(ambient)

        for (i, item) in LauncherView.planets.enumerated() {
            let distance = 3.4 + Float(i) * 1.25
            let orbit = SCNTorus(ringRadius: CGFloat(distance), pipeRadius: 0.012)
            orbit.firstMaterial?.diffuse.contents = item.color.withAlphaComponent(0.45)
            orbit.firstMaterial?.lightingModel = .constant
            root.addChildNode(SCNNode(geometry: orbit))

            let pivot = SCNNode()
            pivot.eulerAngles.y = Float(i) * 2.4
            let holder = SCNNode()
            holder.name = item.name
            holder.position.x = distance
            let body = planet(0.45 + CGFloat(i % 3) * 0.12, item.color, lit: true)
            spin(body, 6)
            holder.addChildNode(body)
            holder.addChildNode(label(item.name, height: 0.85))
            if i == 5 {
                let ring = SCNNode(geometry: SCNTube(innerRadius: 0.95, outerRadius: 1.3, height: 0.02))
                ring.geometry?.firstMaterial?.diffuse.contents = item.color.withAlphaComponent(0.6)
                ring.eulerAngles.x = 0.35
                holder.addChildNode(ring)
            }
            pivot.addChildNode(holder)
            root.addChildNode(pivot)
            spin(pivot, 40 + Double(i) * 16)
        }

        let star = SCNSphere(radius: 0.06)
        star.segmentCount = 5
        star.firstMaterial?.lightingModel = .constant
        let stars = SCNNode()
        for i in 0..<600 {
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
        camera.bloomIntensity = 0.9
        camera.bloomThreshold = 0.6
        camera.bloomBlurRadius = 12
        camera.fieldOfView = 58
        camera.projectionDirection = .horizontal
        camera.zFar = 200
        let eye = SCNNode()
        eye.camera = camera
        eye.position = SCNVector3(0, 14, 22)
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
