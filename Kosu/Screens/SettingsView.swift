import CoreLocation
import KosuCore
import SwiftUI

struct SettingsView: View {
    let model: AppModel

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var location = CLLocationManager().authorizationStatus

    var body: some View {
        Form {
            Section {
                GoalPicker(goal: Binding(get: { model.goal }, set: { model.setGoal($0) }))
            } header: {
                Text("Günlük hedef")
            } footer: {
                Text("Yeni hedef bugünden başlar. Geçmiş günler kendi hedefiyle kalır.")
            }
            Section {
                Picker("Sesli koç", selection: Binding(get: { model.coachInterval }, set: { model.setCoachInterval($0) })) {
                    Text("Kapalı").tag(CoachInterval?.none)
                    Text("Her 1 km").tag(CoachInterval?.some(.kilometer))
                    Text("Her 500 metre").tag(CoachInterval?.some(.halfKilometer))
                }
            } header: {
                Text("Koşu")
            } footer: {
                Text("Koşarken tempon sesli söylenir. O sırada müziğin kısılır.")
            }
            Section {
                permission("Hareket", model.motionDenied ? "Kapalı" : "Açık")
                permission("Konum", locationText)
                Button("iPhone Ayarları'nı aç") {
                    openURL(URL(string: UIApplication.openSettingsURLString)!)
                }
            } header: {
                Text("İzinler")
            } footer: {
                Text("Hareket izni adımların için. Konum yalnızca koşarken kullanılır.")
            }
            Section("Verilerin") {
                Text("Verilerin yalnızca bu telefonda durur; uygulamayı silersen onlar da silinir.")
            }
        }
        .navigationTitle("Ayarlar")
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { location = CLLocationManager().authorizationStatus }
        }
    }

    private var locationText: String {
        switch location {
        case .authorizedWhenInUse, .authorizedAlways: "Açık"
        case .notDetermined: "İlk koşuda sorulacak"
        default: "Kapalı"
        }
    }

    private func permission(_ name: String, _ status: String) -> some View {
        LabeledContent(name, value: status)
    }
}
