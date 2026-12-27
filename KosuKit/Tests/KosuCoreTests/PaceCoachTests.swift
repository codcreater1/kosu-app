import Foundation
import KosuCore
import Testing

/// Feeds a run to the coach in 7 m steps, so no location falls exactly on a mark.
/// Each leg is run at one pace, in seconds per kilometer.
private func messages(every interval: CoachInterval, _ legs: [(meters: Double, pace: Double)]) -> [CoachMessage] {
    var coach = PaceCoach(interval: interval)
    var messages: [CoachMessage] = []
    var start = (meters: 0.0, seconds: 0.0)
    for leg in legs {
        for step in stride(from: 7.0, through: leg.meters, by: 7) + [leg.meters] {
            if let message = coach.update(meters: start.meters + step, activeSeconds: start.seconds + step * leg.pace / 1_000) {
                messages.append(message)
            }
        }
        start = (start.meters + leg.meters, start.seconds + leg.meters * leg.pace / 1_000)
    }
    return messages
}

@Test func speaksOnceEachKilometer() {
    let spoken = messages(every: .kilometer, [(3_400, 330)])
    #expect(spoken.map(\.meters) == [1_000, 2_000, 3_000])
    #expect(spoken.allSatisfy { abs($0.lastPace - 330) < 0.01 && abs($0.averagePace - 330) < 0.01 })
}

@Test func speaksOnceEachHalfKilometer() {
    #expect(messages(every: .halfKilometer, [(1_700, 330)]).map(\.meters) == [500, 1_000, 1_500])
}

@Test func silentBeforeTheFirstMark() {
    #expect(messages(every: .halfKilometer, [(499, 330)]).isEmpty)
}

@Test func kilometerTexts() {
    let texts = messages(every: .kilometer, [(1_000, 360), (1_100, 340)]).map(\.text)
    #expect(texts == [
        "1 kilometre. Son kilometre 6 dakika.",
        "2 kilometre. Son kilometre 5 dakika 40 saniye. Ortalama tempon 5 dakika 50 saniye.",
    ])
}

@Test func halfKilometerTexts() {
    // Pace is always per kilometer, also for the last 500 m.
    let texts = messages(every: .halfKilometer, [(500, 360), (500, 330), (600, 300)]).map(\.text)
    #expect(texts == [
        "500 metre. Son 500 metrede tempon 6 dakika.",
        "1 kilometre. Son 500 metrede tempon 5 dakika 30 saniye. Ortalama tempon 5 dakika 45 saniye.",
        "1 buçuk kilometre. Son 500 metrede tempon 5 dakika. Ortalama tempon 5 dakika 30 saniye.",
    ])
}

@Test func roundingNeverSaysSixtySeconds() {
    #expect(messages(every: .kilometer, [(1_100, 359.7)]).first?.text == "1 kilometre. Son kilometre 6 dakika.")
}

@Test func onlyTheLastMarkIsSpokenAfterAJump() throws {
    var coach = PaceCoach(interval: .halfKilometer)
    let first = coach.update(meters: 400, activeSeconds: 120)
    #expect(first == nil)
    // No signal until 1,600 m, all at 5 minutes per kilometer.
    let afterJump = coach.update(meters: 1_600, activeSeconds: 480)
    let message = try #require(afterJump)
    #expect(message.meters == 1_500)
    #expect(abs(message.lastPace - 300) < 0.01)
    let tooEarly = coach.update(meters: 1_900, activeSeconds: 570)
    let next = coach.update(meters: 2_010, activeSeconds: 603)
    #expect(tooEarly == nil)
    #expect(next?.meters == 2_000)
}

@Test func standingStillSaysNothingAgain() {
    var coach = PaceCoach(interval: .kilometer)
    let first = coach.update(meters: 1_005, activeSeconds: 300)
    let again = coach.update(meters: 1_005, activeSeconds: 400)
    #expect(first != nil)
    #expect(again == nil)
}

/// The coach with the real tracker, with a long pause in the middle.
@Test func pausesDoNotSlowThePace() throws {
    let start = Date(timeIntervalSince1970: 1_798_000_000)
    let metersPerDegree = 6_371_000 * Double.pi / 180
    var tracker = RunTracker(startedAt: start)
    var coach = PaceCoach(interval: .kilometer)
    var spoken: [CoachMessage] = []
    var clock = 0.0
    var north = 0.0
    func run(_ meters: Double) {
        for _ in 0..<Int(meters / 9) {
            north += 9
            clock += 3 // 5:33 per kilometer
            let now = start.addingTimeInterval(clock)
            tracker.add(latitude: 41 + north / metersPerDegree, longitude: 29, altitude: 40, accuracy: 5, at: now)
            if let message = coach.update(meters: tracker.distanceMeters, activeSeconds: tracker.activeDuration(at: now)) {
                spoken.append(message)
            }
        }
    }
    run(600)
    tracker.pause(at: start.addingTimeInterval(clock))
    clock += 900
    tracker.resume(at: start.addingTimeInterval(clock))
    run(600)
    #expect(spoken.count == 1)
    // The first location after each start adds time but no distance.
    #expect(abs(try #require(spoken.first).lastPace - 333.3) < 8)
}
