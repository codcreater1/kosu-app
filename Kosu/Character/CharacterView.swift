import KosuCore
import SwiftUI

/// Colors of the character, which change at levels 5 and 10.
struct CharacterPalette {
    let body, belly, limb: Color

    init(stage: Int) {
        switch stage {
        case 1:
            body = Color(red: 0.36, green: 0.80, blue: 0.64)
            belly = Color(red: 0.80, green: 0.96, blue: 0.88)
            limb = Color(red: 0.22, green: 0.62, blue: 0.50)
        case 2:
            body = Color(red: 1.00, green: 0.64, blue: 0.30)
            belly = Color(red: 1.00, green: 0.90, blue: 0.74)
            limb = Color(red: 0.85, green: 0.45, blue: 0.16)
        default:
            body = Color(red: 0.58, green: 0.49, blue: 0.95)
            belly = Color(red: 0.89, green: 0.86, blue: 1.00)
            limb = Color(red: 0.42, green: 0.33, blue: 0.80)
        }
    }
}

/// A single frame of the character.
struct CharacterView: View {
    let mood: Mood
    let stage: Int
    let frameIndex: Int

    private static let ink = Color(red: 0.13, green: 0.16, blue: 0.22)
    private static let ground = 184.0

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 200
            context.translateBy(x: (size.width - 200 * scale) / 2, y: (size.height - 200 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            draw(CharacterArt.pose(mood, frame: frameIndex), in: context)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func draw(_ pose: CharacterPose, in context: GraphicsContext) {
        let colors = CharacterPalette(stage: stage)
        let bodyBottom = Self.ground - 18 - pose.lift
        let top = bodyBottom - pose.bodyHeight

        let shadowWidth = 92 - 2 * pose.lift
        context.fill(
            Path(ellipseIn: CGRect(x: 100 - shadowWidth / 2, y: Self.ground - 4, width: shadowWidth, height: 11)),
            with: .color(.black.opacity(0.14))
        )

        for (hip, foot) in [(82.0, pose.leftFoot), (118.0, pose.rightFoot)] {
            let end = CGPoint(x: hip + foot.x, y: Self.ground - 4 - foot.y)
            var leg = Path()
            leg.move(to: CGPoint(x: hip, y: bodyBottom - 12))
            leg.addLine(to: end)
            context.stroke(leg, with: .color(colors.limb), style: StrokeStyle(lineWidth: 13, lineCap: .round))
            context.fill(
                Path(ellipseIn: CGRect(x: end.x - 9, y: end.y - 7, width: 24, height: 13)),
                with: .color(colors.limb)
            )
        }

        var upper = context
        upper.translateBy(x: 100, y: bodyBottom)
        upper.rotate(by: .degrees(pose.lean))
        upper.translateBy(x: -100, y: -bodyBottom)

        drawLeaves(in: upper, top: top, color: colors.limb)
        drawArm(in: upper, shoulder: CGPoint(x: 58, y: top + pose.bodyHeight * 0.56), angle: pose.leftArm, color: colors.limb)

        let body = CGRect(x: 50, y: top, width: 100, height: pose.bodyHeight)
        upper.fill(Path(roundedRect: body, cornerRadius: 48, style: .continuous), with: .color(colors.body))
        upper.fill(
            Path(ellipseIn: CGRect(x: 70 + pose.faceShift / 2, y: top + pose.bodyHeight * 0.56, width: 60, height: pose.bodyHeight * 0.38)),
            with: .color(colors.belly)
        )

        drawArm(in: upper, shoulder: CGPoint(x: 142, y: top + pose.bodyHeight * 0.56), angle: pose.rightArm, color: colors.limb)
        drawFace(pose, in: upper, center: CGPoint(x: 100 + pose.faceShift, y: top + pose.bodyHeight * 0.36))

        if let floating = pose.floating {
            drawFloating(floating.symbol, progress: floating.progress, top: top, in: context)
        }
    }

    /// One leaf on the head per stage.
    private func drawLeaves(in context: GraphicsContext, top: Double, color: Color) {
        let angles: [Double] = switch stage {
        case 1: [12]
        case 2: [-24, 24]
        default: [-38, 0, 38]
        }
        for angle in angles {
            var leaf = context
            leaf.translateBy(x: 100, y: top + 5)
            leaf.rotate(by: .degrees(angle))
            var path = Path()
            path.move(to: .zero)
            path.addQuadCurve(to: CGPoint(x: 0, y: -26), control: CGPoint(x: -14, y: -15))
            path.addQuadCurve(to: .zero, control: CGPoint(x: 14, y: -15))
            leaf.fill(path, with: .color(color))
        }
    }

    private func drawArm(in context: GraphicsContext, shoulder: CGPoint, angle: Double, color: Color) {
        let radians = angle * .pi / 180
        var arm = Path()
        arm.move(to: shoulder)
        arm.addLine(to: CGPoint(x: shoulder.x - 32 * sin(radians), y: shoulder.y + 32 * cos(radians)))
        context.stroke(arm, with: .color(color), style: StrokeStyle(lineWidth: 13, lineCap: .round))
    }

    private func drawFace(_ pose: CharacterPose, in context: GraphicsContext, center: CGPoint) {
        let line = StrokeStyle(lineWidth: 4, lineCap: .round)
        for side in [-1.0, 1.0] {
            let eye = CGPoint(x: center.x + side * 18, y: center.y)
            switch pose.eyes {
            case .open:
                context.fill(Path(ellipseIn: CGRect(x: eye.x - 6, y: eye.y - 8, width: 12, height: 16)), with: .color(Self.ink))
                context.fill(Path(ellipseIn: CGRect(x: eye.x - 1, y: eye.y - 6, width: 5, height: 5)), with: .color(.white))
            case .closed, .happy:
                let bend = pose.eyes == .closed ? 6.0 : -9.0
                var lid = Path()
                lid.move(to: CGPoint(x: eye.x - 7, y: eye.y))
                lid.addQuadCurve(to: CGPoint(x: eye.x + 7, y: eye.y), control: CGPoint(x: eye.x, y: eye.y + bend))
                context.stroke(lid, with: .color(Self.ink), style: line)
            }
            context.fill(
                Path(ellipseIn: CGRect(x: center.x + side * 31 - 6, y: center.y + 9, width: 12, height: 8)),
                with: .color(Color(red: 1, green: 0.45, blue: 0.5).opacity(0.55))
            )
        }

        var mouth = Path()
        mouth.move(to: CGPoint(x: center.x - 8, y: center.y + 13))
        mouth.addQuadCurve(to: CGPoint(x: center.x + 8, y: center.y + 13), control: CGPoint(x: center.x, y: center.y + (pose.mouthOpen ? 32 : 21)))
        if pose.mouthOpen {
            mouth.closeSubpath()
            context.fill(mouth, with: .color(Self.ink))
        } else {
            context.stroke(mouth, with: .color(Self.ink), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        }
    }

    private func drawFloating(_ symbol: String, progress: Double, top: Double, in context: GraphicsContext) {
        for offset in [0.0, 0.5] {
            let step = (progress + offset).truncatingRemainder(dividingBy: 1)
            var letter = context
            letter.opacity = sin(step * .pi)
            letter.draw(
                Text(symbol)
                    .font(.system(size: 14 + 12 * step, weight: .heavy, design: .rounded))
                    .foregroundStyle(CharacterPalette(stage: stage).limb),
                at: CGPoint(x: 152 + 22 * step, y: top + 14 - 34 * step)
            )
        }
    }
}

/// The character moving on screen. Stands still when Reduce Motion is on.
struct AnimatedCharacterView: View {
    let mood: Mood
    let stage: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / CharacterArt.framesPerSecond, paused: reduceMotion)) { timeline in
            let ticks = Int(timeline.date.timeIntervalSinceReferenceDate * CharacterArt.framesPerSecond)
            CharacterView(mood: mood, stage: stage, frameIndex: reduceMotion ? 2 : ticks % CharacterArt.frameCount(mood))
        }
        .accessibilityElement()
        .accessibilityLabel(label)
    }

    private var label: String {
        switch mood {
        case .sleeping: "Karakterin uyukluyor"
        case .awake: "Karakterin uyanık"
        case .walking: "Karakterin yürüyor"
        case .dancing: "Karakterin dans ediyor"
        case .running: "Karakterin koşuyor"
        }
    }
}

#Preview {
    ScrollView {
        ForEach([Mood.sleeping, .awake, .walking, .dancing, .running], id: \.self) { mood in
            HStack {
                ForEach(1...3, id: \.self) { AnimatedCharacterView(mood: mood, stage: $0) }
            }
        }
    }
}
