import Foundation
import KosuCore

/// One drawing of the character. Distances are on a 200 × 200 canvas, angles in degrees.
struct CharacterPose {
    enum Eyes { case open, closed, happy }

    var lift = 0.0
    var lean = 0.0
    var bodyHeight = 108.0
    /// How far the face is turned to the right.
    var faceShift = 0.0
    var eyes = Eyes.open
    var mouthOpen = false
    /// Arm angle from hanging straight down. Positive swings right.
    var leftArm = 20.0
    var rightArm = -20.0
    /// Foot offset from its resting place: x to the right, y up.
    var leftFoot = CGPoint.zero
    var rightFoot = CGPoint.zero
    /// Letters floating beside the head, with progress from 0 to 1.
    var floating: (symbol: String, progress: Double)?
}

/// The character's frames. A pose depends only on the frame number, never on the
/// clock, so the shared GIF can use exactly the same frames as the screen.
enum CharacterArt {
    static let framesPerSecond = 12.0

    static func frameCount(_ mood: Mood) -> Int {
        switch mood {
        case .sleeping, .awake: 36
        case .walking, .dancing: 12
        case .running: 8
        }
    }

    static func pose(_ mood: Mood, frame: Int) -> CharacterPose {
        let progress = Double(frame % frameCount(mood)) / Double(frameCount(mood))
        let wave = sin(progress * 2 * .pi)
        var pose = CharacterPose()

        switch mood {
        case .sleeping:
            pose.bodyHeight = 90 + 3 * wave
            pose.eyes = .closed
            pose.leftArm = 12
            pose.rightArm = -12
            pose.floating = ("z", progress)

        case .awake:
            pose.bodyHeight = 108 + 2 * wave
            pose.eyes = (30...31).contains(frame % frameCount(mood)) ? .closed : .open

        case .walking:
            step(&pose, wave: wave, progress: progress, stride: 13, footLift: 8)
            pose.lift = 3 * abs(wave)
            pose.lean = 2
            pose.faceShift = 9
            pose.leftArm = -30 * wave
            pose.rightArm = 30 * wave

        case .dancing:
            pose.lift = 12 * abs(wave)
            pose.lean = 9 * wave
            pose.eyes = .happy
            pose.mouthOpen = true
            pose.leftArm = 140 + 18 * wave
            pose.rightArm = -140 + 18 * wave
            pose.leftFoot.y = 10 * max(0, wave)
            pose.rightFoot.y = 10 * max(0, -wave)
            pose.floating = ("♪", progress)

        case .running:
            step(&pose, wave: wave, progress: progress, stride: 26, footLift: 20)
            pose.lift = 9 * abs(wave)
            pose.lean = 9
            pose.faceShift = 14
            pose.mouthOpen = true
            pose.leftArm = -65 * wave
            pose.rightArm = 65 * wave
        }
        return pose
    }

    /// Feet move in opposite circles: forward in the air, back on the ground.
    private static func step(_ pose: inout CharacterPose, wave: Double, progress: Double, stride: Double, footLift: Double) {
        let turn = cos(progress * 2 * .pi)
        pose.leftFoot = CGPoint(x: stride * wave, y: footLift * max(0, turn))
        pose.rightFoot = CGPoint(x: -stride * wave, y: footLift * max(0, -turn))
    }
}
