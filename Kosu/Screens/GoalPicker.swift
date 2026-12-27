import SwiftUI

/// Chooses the daily step goal.
struct GoalPicker: View {
    @Binding var goal: Int

    var body: some View {
        Stepper(value: $goal, in: AppModel.goalRange, step: AppModel.goalStep) {
            VStack(alignment: .leading) {
                Text(goal.inTurkish)
                    .font(.largeTitle.bold())
                    .monospacedDigit()
                Text("adım / gün")
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityValue("Günde \(goal.inTurkish) adım")
    }
}

extension Int {
    /// Groups digits the Turkish way: 6.240
    var inTurkish: String { formatted(.number.locale(Locale(identifier: "tr_TR"))) }
}
