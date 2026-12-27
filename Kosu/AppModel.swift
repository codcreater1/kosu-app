import Foundation
import KosuCore
import KosuStore
import Observation
import SwiftData

/// What the screens show: today's steps, the goal and the character's state.
@MainActor
@Observable
final class AppModel {
    static let defaultGoal = 8_000
    static let goalRange = 2_000...30_000
    static let goalStep = 1_000

    private(set) var days: [DayRecord] = []
    private(set) var todaySteps = 0
    private(set) var goal: Int
    /// How often the coach speaks during a run. Nil when it is off, which is the default.
    private(set) var coachInterval: CoachInterval?
    private(set) var isSetUp: Bool
    private(set) var motionDenied = false
    private(set) var readFailed = false

    private(set) var unfinishedRun: RunDraft?
    private(set) var lastRun: RunSummary?

    private(set) var earnedBadges: Set<Badge> = []
    private(set) var wardrobe: Wardrobe
    /// Waiting to be shown, first one first.
    private(set) var celebrations: [Celebration] = []

    private let source: MotionSource
    private let runs: RunStore
    private let badges: BadgeStore
    private let drafts: RunDraftStore
    private let sync: StepSync
    private let defaults: UserDefaults
    private var calendar: Calendar { .current }
    private var liveTask: Task<Void, Never>?
    private var liveDay: DayKey?

    private enum Key {
        static let goal = "goal"
        static let coachInterval = "coachInterval"
        static let installDate = "installDate"
        static let celebratedLevel = "celebratedLevel"
        static let wardrobe = "wardrobe"
    }

    init(container: ModelContainer, source: MotionSource, defaults: UserDefaults = .standard) {
        self.source = source
        self.defaults = defaults
        sync = StepSync(container: container, source: source, calendar: .current)
        runs = RunStore(container: container)
        badges = BadgeStore(container: container)
        wardrobe = defaults.data(forKey: Key.wardrobe).flatMap { try? JSONDecoder().decode(Wardrobe.self, from: $0) } ?? Wardrobe()
        drafts = RunDraftStore(fileURL: .applicationSupportDirectory.appending(path: "ActiveRun/draft.json"))
        unfinishedRun = drafts.load()
        goal = defaults.object(forKey: Key.goal) as? Int ?? Self.defaultGoal
        coachInterval = CoachInterval(rawValue: defaults.integer(forKey: Key.coachInterval))
        isSetUp = defaults.object(forKey: Key.installDate) != nil
    }

    var level: Level {
        let today = DayKey(.now, calendar: calendar)
        let past = days.filter { $0.day != today }.reduce(0) { $0 + $1.steps }
        return Level(totalSteps: past + todaySteps)
    }

    var mood: Mood { Mood.current(steps: todaySteps, goal: goal, isRunning: false) }

    /// Asks for motion permission. The system shows its question on the first read.
    func requestMotionPermission() async {
        _ = try? await source.steps(from: .now.addingTimeInterval(-60), to: .now)
        motionDenied = source.isDenied
    }

    func finishSetup(goal: Int) async {
        self.goal = goal
        defaults.set(goal, forKey: Key.goal)
        defaults.set(Date.now, forKey: Key.installDate)
        isSetUp = true
        await refresh()
    }

    /// Changes today's goal and the goal of the days to come.
    func setGoal(_ goal: Int) {
        self.goal = goal
        defaults.set(goal, forKey: Key.goal)
        try? sync.setGoal(goal, today: DayKey(.now, calendar: calendar))
        days = (try? sync.records()) ?? days
    }

    /// Takes effect with the next run.
    func setCoachInterval(_ interval: CoachInterval?) {
        coachInterval = interval
        defaults.set(interval?.rawValue, forKey: Key.coachInterval)
    }

    /// All runs, newest first.
    func loadRuns() async throws -> [RunSummary] { try await runs.all() }

    func deleteRun(id: UUID) throws {
        try runs.delete(id: id)
        lastRun = try runs.latest()
    }

    func makeRunSession() -> RunSession {
        RunSession(source: source, runs: runs, drafts: drafts, coachInterval: coachInterval)
    }

    /// Hands over the run that was cut off, so it is asked about only once.
    func takeUnfinishedRun() -> RunDraft? {
        defer { unfinishedRun = nil }
        return unfinishedRun
    }

    func discardUnfinishedRun() {
        unfinishedRun = nil
        drafts.clear()
    }

    func refresh() async {
        guard let installDate = defaults.object(forKey: Key.installDate) as? Date else { return }
        motionDenied = source.isDenied
        if !motionDenied {
            do {
                try await sync.sync(now: .now, installDay: DayKey(installDate, calendar: calendar), currentGoal: goal)
                readFailed = false
            } catch {
                readFailed = true
                motionDenied = source.isDenied
            }
        }
        days = (try? sync.records()) ?? days
        lastRun = try? runs.latest()

        let today = DayKey(.now, calendar: calendar)
        let stored = days.last { $0.day == today }?.steps ?? 0
        todaySteps = liveDay == today ? max(todaySteps, stored) : stored
        followLiveSteps(today: today)
        awardBadges()
        noticeLevel()
    }

    /// Puts on the badge's item or takes it off.
    func toggleItem(of badge: Badge) {
        guard earnedBadges.contains(badge) else { return }
        wardrobe.toggle(badge)
        saveWardrobe()
    }

    func finishCelebration() {
        if !celebrations.isEmpty { celebrations.removeFirst() }
    }

    func skipCelebrations() { celebrations = [] }

    private func awardBadges() {
        do {
            let deserved = Badge.earned(days: days, runs: try runs.withoutRoutes(), calendar: calendar)
            let new = try badges.award(deserved, at: .now)
            earnedBadges = try badges.earned()
            guard !new.isEmpty else { return }
            new.forEach { wardrobe.award($0) }
            saveWardrobe()
            celebrations += new.map(Celebration.badge)
        } catch {
            // Nothing is lost: badges are worked out again at the next refresh.
        }
    }

    /// The level reached during setup is the starting point, not something to celebrate.
    private func noticeLevel() {
        let known = defaults.object(forKey: Key.celebratedLevel) as? Int
        guard level.number > known ?? 0 else { return }
        defaults.set(level.number, forKey: Key.celebratedLevel)
        if known != nil { celebrations.append(.level(level.number)) }
    }

    private func saveWardrobe() {
        defaults.set(try? JSONEncoder().encode(wardrobe), forKey: Key.wardrobe)
    }

    private func followLiveSteps(today: DayKey) {
        liveTask?.cancel()
        liveDay = today
        guard !motionDenied else { return }
        let updates = source.liveSteps(from: today.start(in: calendar))
        liveTask = Task { [weak self] in
            for await steps in updates {
                guard let self, !Task.isCancelled else { return }
                todaySteps = max(todaySteps, steps)
            }
        }
    }
}
