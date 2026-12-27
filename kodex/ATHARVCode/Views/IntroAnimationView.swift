// Intro Animation View - Cinematic Opening with Real-Time Particle System
// Features a robust particle system that runs continuously

import SwiftUI
import CoreGraphics

// MARK: - Particle Structure with Physics
struct Particle: Identifiable, Hashable {
    let id: UUID
    var position: CGPoint
    var velocity: CGPoint
    var acceleration: CGPoint
    var size: CGFloat
    var color: Color
    var life: CGFloat = 1.0
    var maxLife: CGFloat = 1.0
    var friction: CGFloat = 0.99
    var spin: CGFloat = 0
    var spinRate: CGFloat = 0
}

// MARK: - Particle System Manager
@MainActor
@Observable
class ParticleSystem {
    var particles: [Particle] = []
    var emitterPosition: CGPoint = .zero
    var emitterVelocity: CGPoint = .zero
    var emissionRate: CGFloat = 10
    var gravity: CGPoint = CGPoint(x: 0, y: 0.5)
    var wind: CGPoint = .zero
    var time: CGFloat = 0

    init() {
        // Initialize with a burst of particles
        for _ in 0..<150 {
            addParticle(at: .zero, velocity: .random(in: -5...5))
        }
    }

    mutating func addParticle(at position: CGPoint, velocity: CGPoint) {
        let particle = Particle(
            id: UUID(),
            position: position,
            velocity: velocity,
            acceleration: .zero,
            size: CGFloat.random(in: 2...8),
            color: [cyanAccent, violetAccent, magentaAccent, .white].randomElement()!
        )
        particle.maxLife = CGFloat.random(in: 1.5...3.5)
        particle.life = particle.maxLife
        particles.append(particle)
    }

    mutating func update(delta: CGFloat) {
        time += delta

        // Update all particles
        for i in particles.indices.reversed() {
            var particle = particles[i]

            // Apply physics
            particle.position.x += particle.velocity.x
            particle.position.y += particle.velocity.y
            particle.velocity.x += gravity.x + wind.x
            particle.velocity.y += gravity.y + wind.y
            particle.velocity.x *= friction
            particle.velocity.y *= friction
            particle.spin += spinRate
            particle.life -= delta / maxLife

            // Apply emission
            particle.position.x += emitterVelocity.x
            particle.position.y += emitterVelocity.y

            // Remove dead particles
            if particle.life <= 0 || particle.position.y > UIScreen.main.bounds.height + 200 {
                particles.remove(at: i)
            }
        }

        // Emit new particles
        emissionRate -= delta * 0.01
        if emissionRate <= 0 {
            addParticle(at: emitterPosition, velocity: emitterVelocity)
            emissionRate = 10
        }
    }
}

// MARK: - Intro Animation View
struct IntroAnimationView: View {
    // Animation state
    @State private var currentState: IntroState = .initial
    @State private var progress: CGFloat = 0.0
    @State private var showingLauncher = false

    // Particle system - observed for SwiftUI updates
    @State private var particleSystem = ParticleSystem()

    // Logo animation
    @State var logoScale: CGFloat = 0.5
    @State var logoOpacity: Double = 0.0
    @State var taglineOpacity: Double = 0.0

    // Color animation
    @State var gradientProgress: Double = 0.0

    // Environment
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ProjectStore
    @EnvironmentObject var console: ConsoleModel

    // Body
    var body: some View {
        ZStack {
            // REAL-TIME PARTICLE SYSTEM
            ParticleSystemView(system: particleSystem)

            // Scene transitions based on state
            VStack(spacing: 40) {
                switch currentState {
                case .initial:
                    // Scene 1: Entering digital space
                    ZStack {
                        ForEach(particleSystem.particles.prefix(80)) { particle in
                            Circle()
                                .fill(particle.color.opacity(particle.life))
                                .frame(size: particle.size)
                                .position(particle.position)
                                .onAppear {
                                    withAnimation(.interpolatingSpring(stiffness: 80, damping: 0.3)) {
                                        particle.position = CGPoint(
                                            x: CGFloat.random(in: -100...300),
                                            y: CGFloat.random(in: -100...300)
                                        )
                                        particle.velocity = CGPoint(
                                            x: CGFloat.random(in: -10...10),
                                            y: CGFloat.random(in: -10...10)
                                        )
                                    }
                        }
                    }

                    Text("BRACE")
                        .font(.system(size: 60, weight: .black, design: .rounded))
                        .foregroundStyle(cyanAccent)
                        .offset(y: -150)
                case .bracesForming:
                    BraceFormationView(particleSystem: particleSystem)

                case .explosion:
                    SceneExplosion(particleSystem: particleSystem)

                case .logoReveal:
                    LogoRevealView(
                        logoScale: $logoScale,
                        logoOpacity: $logoOpacity,
                        taglineOpacity: $taglineOpacity
                    )

                case .transition:
                    LaunchTransitionView()
                        .transition(.opacity.combined(with: .scale))
                }
            }

            // Bottom control bar
            VStack(spacing: 30) {
                Text("initializing \(Int(progress * 100))%")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)

                HStack {
                    Spacer()
                    Button("skip intro") {
                        UserDefaults.standard.set(true, forKey: "hasViewedIntro")
                        dismiss()
                    }
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .max, maxHeight: .max)
        .background(
            AnimatedBackgroundView(
                progress: $progress,
                particleSystem: particleSystem
            )
        )
        .onAppear {
            startIntroSequence()
        }
        .onReceive(Timer.publish(every: 1/60, in: .main, repeats: true).autoclosure { _ in
            // REAL-TIME PARTICLE UPDATE - 60 FPS
            particleSystem.update(delta: 1/60)
            // Animate state transitions
            updateAnimationState()
        })
    }
}

// MARK: - Particle System View
struct ParticleSystemView: View {
    @ObservedObject var system: ParticleSystem

    var body: some View {
        ZStack {
            // All particles
            ForEach(particleSystem.particles) { particle in
                Circle()
                    .fill(particle.color.opacity(particle.life))
                    .frame(size: particle.size)
                    .position(particle.position)
                    .rotationEffect(.degrees(particle.spin))
                    .onAppear {
                        // Initialize spin randomness
                        particle.spin = CGFloat.random(in: 0...360)
                        particle.spinRate = CGFloat.random(in: -2...2)
                    }
                    .onDisappear {
                        // Ensure cleanup
                    }
            }
        }
    }
}

// MARK: - Scene Views

// Scene 1: Entering digital space
struct SceneInitial: View {
    @ObservedObject var particleSystem: ParticleSystem
    var body: some View {
        ZStack {
            ForEach(particleSystem.particles.prefix(80)) { particle in
                Circle()
                    .fill(particle.color.opacity(particle.life))
                    .frame(size: particle.size)
                    .position(particle.position)
                    .onAppear {
                        withAnimation(.interpolatingSpring(stiffness: 80, damping: 0.3)) {
                            particle.position = CGPoint(
                                x: CGFloat.random(in: -100...300),
                                y: CGFloat.random(in: -100...300)
                            )
                            particle.velocity = CGPoint(
                                x: CGFloat.random(in: -10...10),
                                y: CGFloat.random(in: -10...10)
                            )
                        }
                    }
            }

            Text("BRACE")
                .font(.system(size: 60, weight: .black, design: .rounded))
                .foregroundStyle(cyanAccent)
                .offset(y: -150)
        }
    }

// Scene 2: Braces formation
struct SceneBraces: View {
    @ObservedObject var particleSystem: ParticleSystem
    var body: some View {
        ZStack {
            // Forming braces from particles
            // Group particles into left and right brace shapes
            // Use convex hull or custom path drawing

            // Simplified: Show brace formation with particle clusters
            ParticleCluster(
                particles: particleSystem.particles.prefix(60),
                shape: .leftBrace,
                color: violetAccent
            )

            ParticleCluster(
                particles: particleSystem.particles.prefix(60).dropFirst(60),
                shape: .rightBrace,
                color: magentaAccent
            )
        }
    }
}

// Scene 3: Explosion
struct SceneExplosion: View {
    @ObservedObject var particleSystem: ParticleSystem
    var body: some View {
        ForEach(particleSystem.particles.prefix(150)) { particle in
            Circle()
                .fill(particle.color.opacity(particle.life))
                .frame(size: particle.size * 2)
                .position(particle.position)
                .transition(.scale)
        }
    }
}

// Scene 4: Logo Reveal
struct LogoRevealView: View {
    @Binding var logoScale: CGFloat
    @Binding var taglineOpacity: Double
    @Binding var logoOpacity: Double

    var body: some View {
        VStack(spacing: 20) {
            Text("BRACE")
                .font(.system(size: 80, weight: .black, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [cyanAccent, violetAccent, magentaAccent],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .mask(Text("BRACE").font(.system(size: 80, weight: .black, design: .rounded)))
                .scaleEffect(logoScale)
                .opacity(logoOpacity)

            Text("Write it. Run it. Offline.")
                .font(.system(size: 24, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .opacity(taglineOpacity)
        }
        .padding(30)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: violetAccent.opacity(0.3), radius: 20, x: 0, y: 10)
    }
}

// Scene 4: Transition
struct LaunchTransitionView: View {
    var body: some View {
        LaunchView()
    }
}

// MARK: - Supporting Views

// Particle cluster assembler
struct ParticleCluster: View {
    let particles: [Particle]
    let shape: ShapeType
    let color: Color

    var body: some View {
        // Group particles into shape using convex hull or custom path
        // Simplified: shows clustered particles with color
        ForEach(particles.prefix(40)) { particle in
            Circle()
                .fill(color.opacity(particle.life))
                .frame(size: particle.size)
                .position(particle.position)
        }
    }

    enum ShapeType {
        case leftBrace, rightBrace, circle, square
    }
}

// MARK: - Intro State Manager
extension IntroAnimationView {
    mutating func startIntroSequence() {
        // Schedule state transitions with delays
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            withAnimation(.easeInOut(duration: 2.0)) {
                self.currentState = .bracesForming
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            withAnimation(.easeInOut(duration: 1.5)) {
                self.currentState = .explosion
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) {
            withAnimation(.easeInOut(duration: 2.0)) {
                self.currentState = .logoReveal
                // Animate logo in
                self.logoScale = 1.0
                self.logoOpacity = 1.0
                self.taglineOpacity = 1.0
            }
        }
    }

    mutating func updateAnimationState() {
        // Progress-based animation
        progress = min(progress + 1/60, 1.0)

        // Update particle system time
        // Handle state transitions based on particle count and progress
        switch currentState {
        case .initial:
            // Particles emerging - already handled in ParticleSystemView
            break

        case .bracesForming:
            // Braces formation - particles organizing
            // Could check particle distribution to decide when to advance
            if particleSystem.particles.count > 80 {
                // Enough particles organized, move to next scene
                // This is a simplified check - real implementation would analyze particle patterns
            }

        case .explosion:
            // Explosion complete when particle count stabilizes
            if particleSystem.particles.count <= 50 {
                // Few particles left, advance to logo
                // In a full implementation, would check transition conditions
            }

        case .logoReveal:
            // Logo reveal complete when animations finish
            // Controlled by explicit timing above
            break

        case .transition:
            progress = 1.0
        }
    }
}

// MARK: - Supporting Types

enum IntroState: CGFloat {
    case initial = 0.0
    case bracesForming = 0.33
    case explosion = 0.66
    case logoReveal = 1.0
    case transition = 1.1
}

// Particle lifecycle enum
enum ParticleState: Int {
    case active = 0
    fading = 1
    expired = 2
}

// Color palette constants
let cyanAccent = Color(red: 0.0, green: 1.0, blue: 0.89)
let violetAccent = Color(red: 0.58, green: 0.0, blue: 1.0)
let magentaAccent = Color(red: 1.0, green: 0.0, blue: 0.65)

// Color constants for UI
let cardBackground = Color(red: 0.07, green: 0.04, blue: 0.1, opacity: 0.85)
let cardShadow = Color.black.opacity(0.4)

// Shape types for particle clustering
enum ShapeType {
    case leftBrace, rightBrace, circle, square
}

// Helper extension for Path drawing (SwiftUI extension)
extension Path {
    mutating func addCurve(to end: CGPoint, control1: CGPoint, control2: CGPoint) {
        // SwiftUI Path curve addition
        self.addQuadCurve(to: end, control: control1)
    }
}

// MARK: - Preview
struct IntroAnimationView_Previews: PreviewProvider {
    static var previews: some View {
        IntroAnimationView()
            .environmentObject(ProjectStore())
            .environmentObject(ConsoleModel())
    }
}
