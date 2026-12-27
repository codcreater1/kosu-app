import Foundation

/// How often the coach speaks, in meters.
public enum CoachInterval: Int, CaseIterable, Sendable {
    case halfKilometer = 500
    case kilometer = 1_000
}

/// What the coach says when a stretch is done.
public struct CoachMessage: Equatable, Sendable {
    public let interval: CoachInterval
    /// Total distance so far, a whole number of intervals.
    public let meters: Int
    /// Pace of the last interval, in seconds per kilometer.
    public let lastPace: Double
    /// Pace of the whole run, in seconds per kilometer.
    public let averagePace: Double

    /// The Turkish sentence to read out.
    public var text: String {
        var sentences = [Self.spoken(meters: meters)]
        switch interval {
        case .kilometer: sentences.append("Son kilometre \(Self.spoken(pace: lastPace))")
        case .halfKilometer: sentences.append("Son 500 metrede tempon \(Self.spoken(pace: lastPace))")
        }
        // After the first interval both paces are the same.
        if meters > interval.rawValue {
            sentences.append("Ortalama tempon \(Self.spoken(pace: averagePace))")
        }
        return sentences.map { $0 + "." }.joined(separator: " ")
    }

    /// "buçuk" instead of a decimal comma, which a voice would read out.
    private static func spoken(meters: Int) -> String {
        let (kilometers, rest) = meters.quotientAndRemainder(dividingBy: 1_000)
        if kilometers == 0 { return "\(rest) metre" }
        return rest == 0 ? "\(kilometers) kilometre" : "\(kilometers) buçuk kilometre"
    }

    private static func spoken(pace: Double) -> String {
        let (minutes, seconds) = Int(pace.rounded()).quotientAndRemainder(dividingBy: 60)
        return seconds == 0 ? "\(minutes) dakika" : "\(minutes) dakika \(seconds) saniye"
    }
}

/// Decides when to speak during a run.
public struct PaceCoach: Sendable {
    public let interval: CoachInterval

    private var latest = (meters: 0.0, seconds: 0.0)
    private var completed = 0
    /// Running time when the last completed interval ended.
    private var completedAt = 0.0

    public init(interval: CoachInterval) {
        self.interval = interval
    }

    /// Call with the distance and the running time, without pauses, after every new location.
    /// Returns a message when an interval was completed. If several were completed at
    /// once, for example after a tunnel, only the last one is announced.
    public mutating func update(meters: Double, activeSeconds: TimeInterval) -> CoachMessage? {
        let previous = latest
        guard meters > previous.meters else { return nil }
        latest = (meters, activeSeconds)

        let length = Double(interval.rawValue)
        let reached = Int(meters / length)
        guard reached > completed else { return nil }

        // Locations rarely fall exactly on a mark, so the time there is worked out from both sides.
        func seconds(at mark: Int) -> Double {
            let share = (Double(mark) * length - previous.meters) / (meters - previous.meters)
            return previous.seconds + share * (activeSeconds - previous.seconds)
        }
        let start = reached - 1 == completed ? completedAt : seconds(at: reached - 1)
        let end = seconds(at: reached)
        completed = reached
        completedAt = end

        let total = Double(reached) * length
        return CoachMessage(
            interval: interval, meters: reached * interval.rawValue,
            lastPace: (end - start) / length * 1_000, averagePace: end / total * 1_000
        )
    }
}
