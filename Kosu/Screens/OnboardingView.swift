import KosuCore
import SwiftUI

/// First launch: what the app does, motion permission, then the daily goal.
struct OnboardingView: View {
    let model: AppModel

    private enum Page { case welcome, motion, goal }
    @State private var page = Page.welcome
    @State private var goal = AppModel.defaultGoal
    @State private var isWorking = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                AnimatedCharacterView(mood: mood, stage: 1)
                    .frame(maxWidth: 260)
                Text(title)
                    .font(.largeTitle.bold())
                Text(message)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                if page == .goal {
                    GoalPicker(goal: $goal)
                        .padding()
                        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 20))
                }
            }
            .multilineTextAlignment(.center)
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Button(action: next) {
                Text(buttonTitle).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isWorking)
            .padding(24)
            .background(Color(.systemBackground))
        }
    }

    private func next() {
        switch page {
        case .welcome:
            page = .motion
        case .motion:
            isWorking = true
            Task {
                await model.requestMotionPermission()
                isWorking = false
                page = .goal
            }
        case .goal:
            isWorking = true
            Task { await model.finishSetup(goal: goal) }
        }
    }

    private var mood: Mood {
        switch page {
        case .welcome: .awake
        case .motion: .walking
        case .goal: .dancing
        }
    }

    private var title: String {
        switch page {
        case .welcome: "Merhaba!"
        case .motion: "Adımlarınla yaşarım"
        case .goal: "Günlük hedefin ne olsun?"
        }
    }

    private var message: String {
        switch page {
        case .welcome: "Ben senin yol arkadaşınım. Sen yürüdükçe uyanır, hedefini tutturunca dans ederim."
        case .motion: "Bunun için hareket iznine ihtiyacım var. Adımların yalnızca bu telefonda kalır."
        case .goal: "Emin değilsen böyle bırak."
        }
    }

    private var buttonTitle: String {
        switch page {
        case .welcome: "Tanışalım"
        case .motion: "Devam"
        case .goal: "Başla"
        }
    }
}
