import SwiftUI
import TurniereCore

struct WinnerCard: View {
    let winner: Team
    let final: Match
    let favorite: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            Label(L10n.text("playoff.winner"), systemImage: "trophy.fill")
                .font(.subheadline.bold()).foregroundStyle(.orange)
            Text(winner.name).font(.title.bold()).multilineTextAlignment(.center)
            Divider()
            MatchRow(match: final, favorite: favorite)
            Label(L10n.text("playoff.open"), systemImage: "arrow.up.forward")
                .font(.subheadline).foregroundStyle(.tint)
        }
        .padding(.vertical, 10)
        .background(alignment: .top) {
            if !reduceMotion {
                Fireworks().frame(height: 92).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }
}

private struct Fireworks: View {
    @State private var progress = 0.0

    var body: some View {
        // A single short burst. No repeating timer or rendering loop between refreshes.
        FireworkSparks(progress: progress)
            .stroke(Color.accentColor.opacity(0.38), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            .onAppear {
                withAnimation(.linear(duration: 1.65)) { progress = 1 }
            }
    }
}

private struct FireworkSparks: Shape {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for i in 0..<3 {
            let t = (progress - Double(i) * 0.18) / 0.62
            guard t > 0 && t < 1 else { continue }
            let x = Double(rect.width) * [0.12, 0.88, 0.26][i]
            let y = Double(rect.height) * [0.38, 0.52, 0.68][i] + 8 * t * t
            let radius = min(Double(rect.width) * 0.11, 33) * (1 - pow(1 - t, 3))
            for ray in 0..<12 {
                let angle = Double(ray) * .pi / 6 + Double(i)
                let length = radius * (ray.isMultiple(of: 2) ? 1 : 0.75)
                func point(_ distance: Double) -> CGPoint {
                    CGPoint(x: x + cos(angle) * distance, y: y + sin(angle) * distance)
                }
                path.move(to: point(length * (0.52 + 0.48 * t)))
                path.addLine(to: point(length))
            }
        }
        return path
    }
}
