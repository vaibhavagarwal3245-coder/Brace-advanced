import SwiftUI

enum BraceStyle {
    static let violet = Color(red: 0.95, green: 0.55, blue: 0.25)
    static let pink = Color(red: 1.00, green: 0.68, blue: 0.34)
    static let cyan = Color(red: 0.45, green: 0.85, blue: 0.86)
    static let mint = Color(red: 0.360, green: 1.000, blue: 0.750)
    static let space = Color(red: 0.055, green: 0.090, blue: 0.115)
    static let glow = LinearGradient(colors: [cyan, violet, pink], startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Nebula and three parallax star layers, drawn in one pass.
enum SpaceRenderer {
    static func draw(_ context: inout GraphicsContext, size: CGSize, time: Double) {
        let bounds = CGRect(origin: .zero, size: size)
        context.fill(Path(bounds), with: .color(BraceStyle.space))
        let clouds: [(Color, Double, Double)] = [(BraceStyle.violet, 0.25, 0.30), (BraceStyle.pink, 0.78, 0.68), (BraceStyle.cyan, 0.62, 0.18)]
        for (i, cloud) in clouds.enumerated() {
            let phase = time * 0.12 + Double(i) * 2.1
            let center = CGPoint(x: size.width * (cloud.1 + 0.05 * sin(phase)), y: size.height * (cloud.2 + 0.05 * cos(phase)))
            context.fill(Path(bounds), with: .radialGradient(
                Gradient(colors: [cloud.0.opacity(0.24), .clear]),
                center: center, startRadius: 0, endRadius: max(size.width, size.height) * 0.45))
        }
        for layer in 1...3 {
            var stars = Path()
            for i in 0..<45 {
                let seed = Double(i * 37 + layer * 101)
                let x = (unit(seed) * size.width + time * Double(layer) * 4).truncatingRemainder(dividingBy: max(size.width, 1))
                let y = unit(seed + 7) * size.height
                let r = Double(layer) * 0.45 + unit(seed + 13)
                stars.addEllipse(in: CGRect(x: x, y: y, width: r, height: r))
            }
            context.fill(stars, with: .color(.white.opacity(0.18 * Double(layer) + 0.08 * sin(time * 2 + Double(layer)))))
        }
    }

    /// Deterministic pseudo-random value in 0..<1, so nothing has to be stored per particle.
    static func unit(_ seed: Double) -> Double {
        let v = sin(seed * 12.9898) * 43758.5453
        return v - v.rounded(.down)
    }
}
