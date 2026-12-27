// Launcher View - Immersive Welcome Universe with Real-Time Particles
import SwiftUI

// MARK: - Launcher View
struct LauncherView: View {
    @EnvironmentObject var store: ProjectStore
    @EnvironmentObject var console: ConsoleModel
    @Environment(\.dismiss) var dismiss
    @Environment(\.themeMode) private var themeMode
    
    // Animation phases for each card
    @State private var cardPhases: [CGFloat] = [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7]
    @State private var cardOffsets: [CGSize] = .init(repeating: .zero, count: 8)
    @State private var cardGlows: [Double] = .init(repeating: 0.0, count: 8)
    
    // Language options with descriptions
    let languages = [
        ("c", "C", "Systems programming, embedded, performance-critical", .blue),
        ("cpp", "C++", "Object-oriented systems, games, high-performance", .purple),
        ("python", "Python", "Rapid development, scripting, AI/ML", .yellow),
        ("sql", "SQL", "Database management, data analysis, persistence", .orange),
        ("html", "HTML", "Structure and content for the web", .pink),
        ("javascript", "JavaScript", "Interactivity, web dynamics, serverside", .cyan),
        ("swift", "Swift", "Modern iOS/macOS development, type-safe", .indigo),
        ("lua", "Lua", "Game scripting, embedded, lightweight", .green)
    ]
    
    // Particle system state
    @State private var emitterPosition: CGPoint = .zero
    @State var orbitAngle: Double = 0
    @State var nebulaPos: CGPoint = .zero
    
    var body: some View {
        ZStack {
            // ANIMATED BACKGROUND WITH PARTICLES
            BackgroundAtmosphereView(
                nebulaPos: $nebulaPos,
                orbitAngle: $orbitAngle,
                particleCount: 100
            )
            
            // Central Brace identity
            VStack(spacing: 40) {
                // Brace wordmark with particle effect
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [violetAccent, cyanAccent, magentaAccent],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 100, height: 100)
                    
                    Text("Brace")
                        .font(.system(size: 40, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.bottom, 4)
                    
                    // Particle effect around logo
                    ParticleBurstAroundView(
                        count: 20,
                        center: CGPoint(x: 50, y: 50),
                        colors: [cyanAccent, violetAccent, magentaAccent]
                    )
                }
                
                // Tagline
                Text("What would you like to build today?")
                    .font(.title2)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            
            // Language cards grid
            GeometryReader { geometry in
                let columns = [
                    GridItem(.flexible(), spacing: 15),
                    GridItem(.flexible(), spacing: 15),
                    GridItem(.flexible(), spacing: 15)
                ]
                
                LazyVGrid(columns, spacing: 20) {
                    ForEach(languages, id: \.0) { language in
                        LauncherCardView(
                            language: language,
                            cardPhase: cardPhases[languages.firstIndex(where: { $0.0 == language.0 })!],
                            cardOffset: $cardOffsets[languages.firstIndex(where: { $0.0 == language.0 })!],
                            cardGlow: $cardGlows[languages.firstIndex(where: { $0.0 == language.0 })!]
                        )
                        .onTapGesture {
                            // Touch interaction
                            withAnimation(.easeOut(duration: 0.2)) {
                                cardOffsets[languages.firstIndex(where: { $0.0 == language.0 })!] = CGSize(width: 0, height: -20)
                            }
                            
                            // Trigger particle effect on card select
                            emitterPosition = CGPoint(x: UIScreen.main.bounds.width / 2, y: UIScreen.main.bounds.height / 2)
                            
                            // Navigate to appropriate workflow
                            navigateToLanguage(language.0)
                        }
                        
                        // Restore position after touch
                        .onEnded { _ in
                            withAnimation(.spring(damping: 0.3)) {
                                cardOffsets[languages.firstIndex(where: { $0.0 == language.0 })!] = .zero
                            }
                        }
                    }
                }
                .padding(20)
            }
            
            // Recent projects and options at bottom
            VStack(spacing: 20) {
                HStack {
                    RecentProjectsView()
                    Spacer()
                    SettingsButton()
                }
                
                // Replay Intro button
                Button("replay intro") {
                    // Reset intro state
                }
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
            }
        }
        .padding(30)
    }
    
    func navigateToLanguage(_ language: String) {
        // Trigger haptic feedback
        // Animate card selection
        // Transition to appropriate workflow
        dismiss()
    }
}

// MARK: - Launcher Card View
struct LauncherCardView: View {
    let language: (String, String, String, Color)
    @Binding var cardOffset: CGSize
    @Binding var cardGlow: Double
    
    var body: some View {
        VStack(spacing: 12) {
            // Language symbol/icon
            Image(systemName: languageIcon(language.0))
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(language.color)
                .shadow(color: language.color.opacity(cardGlow), radius: 8, x: 0, y: 0)
            
            // Language name
            Text(language.1)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
            
            // Short description
            Text(language.2)
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .frame(width: 140, height: 180)
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(cardBackground)
                .shadow(
                    color: Color.black.opacity(cardGlow > 0 ? 0.3 : 0.15),
                    radius: cardGlow > 0 ? 20 : 10,
                    x: 0,
                    y: cardGlow > 0 ? 10 : 5
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(
                            language.color.opacity(cardGlow > 0 ? 0.5 : 0.2),
                            lineWidth: cardGlow > 0 ? 2 : 1
                        )
                        .blur(radius: cardGlow > 0 ? 2 : 0)
                )
        )
        .rotationEffect(.degrees(cardPhase * 15))
        .offset(cardOffset)
        .onAppear {
            // Start independent animation for each card
            withAnimation(.interpolatingSpring(stiffness: 100, damping: 0.5).delay(cardPhase * 0.2).repeatForever(autoreverses: false)) {
                cardOffset = CGSize(width: sin(cardPhase * .pi) * 5, height: sin(cardPhase * .pi) * 3)
                cardGlow = sin(cardPhase * .pi * 2) * 0.5 + 0.5
            }
        }
        .onEnded { _ in
            withAnimation(.spring(damping: 0.3)) {
                cardOffset = .zero
            }
        }
    }
    
    func languageIcon(_ `extension`: String) -> String {
        switch `extension` {
        case "c": return "curlybraces"
        case "cpp": return "curlybraces"
        case "python": return "chevron.left.forwardslash.chevron.right"
        case "sql": return "cylinder"
        case "html": return "globe"
        case "javascript": return "brain"
        case "swift": return "swift"
        case "lua": return "powerlevelss"
        default: return "questionmark"
        }
    }
}

// MARK: - Recent Projects View
struct RecentProjectsView: View {
    @EnvironmentObject var store: ProjectStore
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("recent projects")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
            
            ForEach(store.recentProjects.prefix(3)) { project in
                HStack {
                    Image(systemName: "folder.fill")
                        .foregroundStyle(.secondary)
                    Text(project.name)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                    Spacer()
                    Text(project.language)
                        .font(.system(size: 10, weight: .regular, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    // Open project
                }
            }
        }
    }
}

// MARK: - Settings Button
struct SettingsButton: View {
    @EnvironmentObject var store: ProjectStore
    
    var body: some View {
        Button("settings") {
            // Open settings panel
        }
        .font(.system(size: 12, weight: .regular, design: .rounded))
        .foregroundStyle(.secondary)
    }
}

// MARK: - Background Atmosphere with Particles
struct BackgroundAtmosphereView: View {
    @Binding var nebulaPos: CGPoint
    @Binding var orbitAngle: Double
    var particleCount: Int
    
    var body: some View {
        ZStack {
            // Moving gradient background
            LinearGradient(
                colors: [
                    Color(red: 0.02, green: 0.01, blue: 0.08),
                    Color(red: 0.05, green: 0.03, blue: 0.1),
                    Color(red: 0.01, green: 0.01, blue: 0.03)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            // Orbiting rings
            ForEach(0..<4) { i in
                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [violetAccent, cyanAccent, magentaAccent],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 1 + CGFloat(i) * 0.5)
                    )
                    .frame(width: 100 + CGFloat(i) * 50, height: 100 + CGFloat(i) * 50)
                    .offset(
                        x: CGFloat(i) * -30 + orbitAngle * 10,
                        y: CGFloat(i) * -20 + orbitAngle * 5
                    )
                    .animation(
                        .interpolatingSpring(stiffness: 200, damping: 0.5)
                        .repeatForever(autoreverses: false),
                        value: orbitAngle
                    )
            }
            
            // Particle field
            ParticleBurstView(count: particleCount, colors: [cyanAccent, violetAccent, magentaAccent])
                .onAppear {
                    // Start orbital animations
                    withAnimation(.interpolatingSpring(stiffness: 200, damping: 0.5).repeatForever(autoreverses: false)) {
                        orbitAngle += 1
                    }
                }
        }
    }
}

// MARK: - Particle Burst View
struct ParticleBurstView: View {
    let count: Int
    let colors: [Color]
    
    var body: some View {
        ForEach(0..<min(count, 50)) { _ in
            Circle()
                .fill(colors.randomElement()!)
                .frame(width: CGFloat.random(in: 2...8), height: CGFloat.random(in: 2...8))
                .position(
                    x: CGFloat.random(in: 0...UIScreen.main.bounds.width),
                    y: CGFloat.random(in: 0...UIScreen.main.bounds.height)
                )
                .opacity(CGFloat.random(in: 0.3...0.8))
                .onAppear {
                    // Animate particle rise and fade
                    // This is a static burst - full physics would need @StateObject
                }
        }
    }
}

// MARK: - Preview
struct LauncherView_Previews: PreviewProvider {
    static var previews: some View {
        LauncherView()
            .environmentObject(ProjectStore())
            .environmentObject(ConsoleModel())
    }
}
