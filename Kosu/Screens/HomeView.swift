import KosuCore
import SwiftUI

struct HomeView: View {
    let model: AppModel

    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                levelHeader
                AnimatedCharacterView(mood: model.mood, stage: model.level.stage)
                    .frame(maxWidth: 300)
                if model.motionDenied {
                    permissionCard
                } else {
                    steps
                }
            }
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(backdrop)
        .safeAreaInset(edge: .bottom) {
            // Running arrives in the next step of the plan.
            Button {} label: {
                Text("Koşu modu yakında").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(true)
            .padding(24)
            .background(backdrop)
        }
    }

    private var tint: Color { CharacterPalette(stage: model.level.stage).body }

    /// Opaque, so text scrolling under the button stays hidden.
    private var backdrop: some View {
        Color(.systemBackground).overlay(tint.opacity(0.12)).ignoresSafeArea()
    }

    private var levelHeader: some View {
        VStack(spacing: 8) {
            Text("Seviye \(model.level.number)")
                .font(.title.bold())
            ProgressView(value: Double(model.level.stepsIntoLevel), total: Double(model.level.stepsForNext))
                .tint(tint)
                .frame(maxWidth: 180)
                .accessibilityHidden(true)
            Text("Sonraki seviyeye \((model.level.stepsForNext - model.level.stepsIntoLevel).inTurkish) adım")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
    }

    private var steps: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(model.todaySteps.inTurkish)
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("/ \(model.goal.inTurkish) adım")
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement()
            .accessibilityLabel("Bugün \(model.todaySteps.inTurkish) adım, hedef \(model.goal.inTurkish)")
            ProgressView(value: min(1, Double(model.todaySteps) / Double(model.goal)))
                .scaleEffect(y: 2.5)
                .tint(tint)
                .padding(.vertical, 4)
                .accessibilityHidden(true)
            Text(cheer)
                .multilineTextAlignment(.center)
            if model.readFailed {
                Text("Adımlar şu an okunamadı. Uygulamayı yeniden açınca tekrar denenecek.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var permissionCard: some View {
        VStack(spacing: 12) {
            Text("Adımlarını görebilmem için hareket iznini aç")
                .font(.headline)
                .multilineTextAlignment(.center)
            Button("Ayarlar'ı aç") {
                openURL(URL(string: UIApplication.openSettingsURLString)!)
            }
            .buttonStyle(.bordered)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.background, in: .rect(cornerRadius: 20))
    }

    private var cheer: String {
        switch model.mood {
        case .sleeping: "Şşş, uyuyor. Biraz yürürsen uyanır."
        case .awake: "Uyandı! Yarı yola az kaldı."
        case .walking: "Güzel gidiyorsun, birlikte yürüyoruz."
        case .dancing: "Hedef tamam! Bu dans senin için."
        case .running: "Koşuyoruz!"
        }
    }
}
