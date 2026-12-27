import KosuStore
import SwiftData
import SwiftUI

@main
struct KosuApp: App {
    @State private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if targetEnvironment(simulator)
        let source = FakeStepSource()
        #else
        let source = PedometerStepSource()
        #endif
        do {
            _model = State(initialValue: AppModel(container: try ModelContainer(for: StoredDay.self), source: source))
        } catch {
            fatalError("Could not open the app's storage: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if model.isSetUp {
                    HomeView(model: model)
                } else {
                    OnboardingView(model: model)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                Task { await model.refresh() }
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { Task { await model.refresh() } }
        }
    }
}
