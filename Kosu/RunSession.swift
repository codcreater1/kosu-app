import Foundation
import KosuCore
import KosuStore
import Observation

/// One run, from the countdown to the saved result.
@MainActor
@Observable
final class RunSession: Identifiable {
    enum Phase: Equatable {
        case preparing
        case countdown(Int)
        case active
        case finished(RunSummary, saved: Bool)
    }

    private(set) var phase = Phase.preparing
    private(set) var tracker = RunTracker(startedAt: .now)
    private(set) var access = LocationTracker.Access.precise
    private(set) var isFinishing = false

    private let location = LocationTracker()
    private let source: MotionSource
    private let runs: RunStore
    private let drafts: RunDraftStore
    private var saving: Task<Void, Never>?
    /// Nil when the coach is off.
    private var coach: PaceCoach?
    private let voice = CoachVoice()

    private static let saveInterval = Duration.seconds(10)

    init(source: MotionSource, runs: RunStore, drafts: RunDraftStore, coachInterval: CoachInterval?) {
        self.source = source
        self.runs = runs
        self.drafts = drafts
        coach = coachInterval.map(PaceCoach.init)
    }

    var completedKilometers: Int { Int(tracker.distanceMeters / 1_000) }

    /// Asks for location, counts down and starts. Cancelling the task stops it before the run begins.
    func start() async {
        guard phase == .preparing else { return }
        access = await location.requestAccess()
        for number in [3, 2, 1] {
            guard !Task.isCancelled else { return }
            phase = .countdown(number)
            try? await Task.sleep(for: .seconds(1))
        }
        guard !Task.isCancelled else { return }

        tracker = RunTracker(startedAt: .now)
        phase = .active
        location.onFix = { [weak self] fix in
            self?.tracker.add(
                latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude,
                altitude: fix.altitude, accuracy: fix.horizontalAccuracy, at: fix.timestamp
            )
            self?.speakIfDue(at: fix.timestamp)
        }
        location.start()
        saving = Task { [weak self] in
            while !Task.isCancelled {
                self?.saveDraft()
                try? await Task.sleep(for: Self.saveInterval)
            }
        }
    }

    func pause() {
        tracker.pause(at: .now)
        location.stop()
        voice.stop()
        saveDraft()
    }

    func resume() {
        tracker.resume(at: .now)
        location.start()
        saveDraft()
    }

    func finish() async {
        guard phase == .active, !isFinishing else { return }
        isFinishing = true
        let end = Date.now
        tracker.pause(at: end)
        location.stop()
        saving?.cancel()
        saveDraft()
        let meters = await Self.pedometerMeters(for: tracker, until: end, source: source)
        complete(tracker.finish(at: end, pedometerMeters: meters))
    }

    /// Finishes a run that was cut off when the app closed.
    func recover(_ draft: RunDraft) async {
        let meters = await Self.pedometerMeters(for: draft.tracker, until: draft.savedAt, source: source)
        complete(draft.finish(pedometerMeters: meters))
    }

    private func speakIfDue(at date: Date) {
        let message = coach?.update(meters: tracker.distanceMeters, activeSeconds: tracker.activeDuration(at: date))
        if let message { voice.say(message.text) }
    }

    private func complete(_ summary: RunSummary) {
        guard summary.isSaveable else {
            drafts.clear()
            phase = .finished(summary, saved: false)
            return
        }
        do {
            try runs.save(summary)
            drafts.clear()
            phase = .finished(summary, saved: true)
        } catch {
            // The draft stays, so the run is offered again at the next launch.
            phase = .finished(summary, saved: false)
        }
    }

    private func saveDraft() {
        try? drafts.save(RunDraft(tracker: tracker, savedAt: .now))
    }

    /// Distance from the step counter, needed only when GPS gave none.
    private static func pedometerMeters(for tracker: RunTracker, until end: Date, source: MotionSource) async -> Double? {
        guard tracker.distanceMeters == 0 else { return nil }
        var total: Double?
        for period in tracker.activePeriods(at: end) {
            if let meters = try? await source.meters(from: period.start, to: period.end) {
                total = (total ?? 0) + meters
            }
        }
        return total
    }
}
