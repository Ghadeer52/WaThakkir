//
//  PrayerFlow.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//

//  The team's watch flow for one prayer, from before the adhan until it's done.
//  Pure logic: it returns what should happen, and PrayerViewModel does it.
//  That's why every rule can be tested without a real watch (PrayerFlowTests).
//
//  One rule everywhere: no answer by his reminder interval counts as "no".
//

import Foundation

// MARK: - Where the prayer is

enum PrayerPhase: Equatable {
    case upcoming

    /// No session. Next "did you pray?" at `nextAsk`.
    case due(nextAsk: Date, reason: AskReason)

    /// Session running. Asks "did you pray?" at `nextAsk`.
    case tracking(since: Date, nextAsk: Date)

    /// The model saw a prayer end. Wait a little in case he prays more.
    case grace(detectedEnd: Date, since: Date)

    case confirmingDetection(at: Date, since: Date)

    /// Asking during the session. No answer by `until` counts as "no".
    case askingInSession(since: Date, until: Date)

    /// Asking with no session. No answer by `until` counts as "no".
    case asking(AskReason, until: Date)

    /// The time is over but we still ask once: after a session cut by the end of the time,
    /// or when he taps a "not confirmed" prayer. "No" means "not confirmed".
    case askingAfterTime(AskReason)

    case completed(at: Date, source: CompletionSource)
    case notConfirmed
}

// MARK: - What happened

enum PrayerEvent: Equatable {
    case adhan(Date)
    case tappedStart(Date)
    case remindLater(Date)
    case liveEndDetected(Date)
    case graceElapsed(moreMotion: Bool, Date)

    /// The hour is over, or the system stopped the session.
    case sessionEnded(Date)

    /// The time in `nextAskTime` has come.
    case askTime(Date)

    case tappedInToday(Date)
    case answer(yes: Bool, Date)
    case windowEnded(Date)

    /// The next prayer's adhan (or a new day, after Isha). Nothing waits for this prayer anymore.
    case nextPrayerStarted(Date)

    case savedOnPhone(Date)
}

// MARK: - What should happen

enum PrayerEffect: Equatable {
    case notifyStart
    case scheduleAsk(Date, AskReason)
    case cancelAsk
    case startSession
    case stopSession
    case scheduleGrace(Date)
    case cancelGrace
    case ask(AskReason)
    case askDetected(Date)

    /// Saved on the watch, then synced to the iPhone.
    case save(PrayerStatus)
}

// MARK: - Timings

struct FlowSettings: Equatable {
    /// His choice in the iPhone settings: 5, 10, 15, 30 or 60 minutes.
    /// Used for every "did you pray?", in and out of a session.
    var reminderInterval: TimeInterval = 30 * 60

    /// Fixed for everyone: it depends on the prayer, not on his preference.
    var graceAfterEnd: TimeInterval = 5 * 60

    var sessionLength: TimeInterval = 60 * 60
    var lastReminderBeforeEnd: TimeInterval = 30 * 60
}

// MARK: - The flow

struct PrayerFlow {
    let prayer: Prayer

    /// When this prayer's time ends, as sent by the iPhone.
    let windowEnd: Date

    let settings: FlowSettings
    private(set) var phase: PrayerPhase = .upcoming

    init(prayer: Prayer, windowEnd: Date, settings: FlowSettings = FlowSettings()) {
        self.prayer = prayer
        self.windowEnd = windowEnd
        self.settings = settings
    }

    /// Puts back a ✓ that was saved earlier (after the app restarts).
    mutating func restoreCompleted(at date: Date, source: CompletionSource) {
        phase = .completed(at: date, source: source)
    }

    var isFinal: Bool {
        switch phase {
        case .completed, .notConfirmed: true
        default: false
        }
    }

    var inSession: Bool {
        switch phase {
        case .tracking, .grace, .confirmingDetection, .askingInSession: true
        default: false
        }
    }

    /// When PrayerViewModel should send `.askTime`, if anything is waiting.
    var nextAskTime: Date? {
        switch phase {
        case .due(let next, _) where next != .distantFuture: next
        case .tracking(_, let next): next
        case .askingInSession(_, let until), .asking(_, let until): until
        default: nil
        }
    }

    var lastReminderTime: Date {
        windowEnd.addingTimeInterval(-settings.lastReminderBeforeEnd)
    }

    @discardableResult
    mutating func handle(_ event: PrayerEvent) -> [PrayerEffect] {

        // Saved on the iPhone: counts at any time, even after "not confirmed".
        // If it's already ✓, the first one stays.
        if case .savedOnPhone(let date) = event {
            if case .completed = phase { return [] }
            return complete(at: date, .fromPhone, save: false)
        }

        // Tapping a "not confirmed" prayer on the home screen asks again,
        // in case he remembers later that he prayed. "No" leaves it as it was.
        if case .tappedInToday = event, case .notConfirmed = phase {
            phase = .askingAfterTime(.tappedInToday)
            return [.ask(.tappedInToday)]
        }

        // The next prayer doesn't wait: anything still open becomes "not confirmed".
        if case .nextPrayerStarted = event {
            guard !isFinal else { return [] }
            // A question after the time ended waits for his answer. The end of a prayer's
            // time is usually the next adhan, so without this the question is never seen.
            if case .askingAfterTime = phase { return [] }
            return notConfirmed()
        }

        if case .windowEnded = event {
            guard !isFinal else { return [] }

            // In a session: stop it and ask once more.
            if inSession {
                phase = .askingAfterTime(.sessionEnded)
                return [.stopSession, .cancelGrace, .cancelAsk, .ask(.sessionEnded)]
            }
            // Already asking after the time: wait for his answer.
            if case .askingAfterTime = phase { return [] }

            return notConfirmed()
        }

        guard !isFinal else { return [] }

        // "Yes, I prayed" always counts, even from an older notification he taps late.
        // Without this, a "yes" that arrives while the flow isn't asking is lost.
        // Not before the adhan: a notification left over from yesterday would count for today.
        if case .answer(yes: true, let date) = event, phase != .upcoming {
            if case .confirmingDetection(let at, _) = phase {
                return complete(at: at, .detectedConfirmed)
            }
            return complete(at: date, .confirmedByUser)
        }

        switch (phase, event) {

        // MARK: Adhan

        // Ignoring it counts as "remind me later".
        case (.upcoming, .adhan(let date)):
            return [.notifyStart] + waitForNextReminder(from: date)

        // MARK: Session

        // "I'm praying": from the adhan alert, a reminder, or the home screen.
        case (.due, .tappedStart(let date)), (.asking, .tappedStart(let date)):
            phase = .tracking(since: date, nextAsk: afterInterval(date))
            return [.cancelAsk, .startSession]

        // Asks every interval until a prayer is detected or he says yes.
        case (.tracking(let since, _), .askTime(let date)),
             (.askingInSession(let since, _), .askTime(let date)):
            phase = .askingInSession(since: since, until: afterInterval(date))
            return [.ask(.duringSession)]

        case (.askingInSession(let since, _), .answer(let yes, let date)):
            if yes { return complete(at: date, .confirmedByUser) }
            phase = .tracking(since: since, nextAsk: afterInterval(date))
            return []

        // Detected → wait 5 min → ask.
        case (.tracking(let since, _), .liveEndDetected(let date)),
             (.askingInSession(let since, _), .liveEndDetected(let date)),
             (.grace(_, let since), .liveEndDetected(let date)):
            phase = .grace(detectedEnd: date, since: since)
            return [.scheduleGrace(date.addingTimeInterval(settings.graceAfterEnd))]

        case (.grace(let end, let since), .graceElapsed(let moreMotion, let date)):
            // Still praying (a long prayer, or sunnah after the fard): wait again,
            // so he's never buzzed in the middle of a prayer.
            if moreMotion {
                phase = .grace(detectedEnd: date, since: since)
                return [.scheduleGrace(date.addingTimeInterval(settings.graceAfterEnd))]
            }
            phase = .confirmingDetection(at: end, since: since)
            return [.askDetected(end)]

        // ✓ keeps the time the model saw the prayer end.
        case (.confirmingDetection(let at, let since), .answer(let yes, let date)):
            if yes { return complete(at: at, .detectedConfirmed) }
            phase = .tracking(since: since, nextAsk: afterInterval(date))
            return []

        // The hour is over, nothing saved.
        case (.tracking, .sessionEnded(let date)), (.askingInSession, .sessionEnded(let date)),
             (.grace, .sessionEnded(let date)), (.confirmingDetection, .sessionEnded(let date)):
            phase = .asking(.sessionEnded, until: afterInterval(date))
            return [.stopSession, .cancelGrace, .ask(.sessionEnded)]

        // MARK: Reminders (no session)

        case (.due, .remindLater(let date)):
            return waitForNextReminder(from: date)

        case (.due(_, let reason), .askTime(let date)):
            phase = .asking(reason, until: afterInterval(date))
            return [.ask(reason)]

        case (.due, .tappedInToday(let date)):
            phase = .asking(.tappedInToday, until: afterInterval(date))
            return [.cancelAsk, .ask(.tappedInToday)]

        case (.asking(let reason, _), .answer(let yes, let date)):
            if yes { return complete(at: date, .confirmedByUser) }
            return saidNo(to: reason, at: date)

        // No answer counts as "no", counted from when we asked,
        // so an ignored reminder still comes back every interval.
        case (.asking(let reason, let until), .askTime):
            return saidNo(to: reason, at: until.addingTimeInterval(-settings.reminderInterval))

        // MARK: After the time ended

        case (.askingAfterTime, .answer(let yes, let date)):
            if yes { return complete(at: date, .confirmedByUser) }
            return notConfirmed()

        default:
            return []
        }
    }

    // MARK: - Reminders planned ahead

    /// Every reminder still to come if he never answers: `first`, then the same rule as
    /// `waitForNextReminder`. They are all scheduled at once, so they still come while
    /// watchOS keeps the app asleep (background refresh is rationed and can be late).
    func reminderPlan(first: Date, reason: AskReason, limit: Int = 12) -> [(date: Date, reason: AskReason)] {
        var plan: [(date: Date, reason: AskReason)] = [(first, reason)]
        guard reason == .reminder, settings.reminderInterval > 0 else { return plan }

        let last = lastReminderTime
        var date = first
        while plan.count < limit {
            let next = afterInterval(date)
            if last.timeIntervalSince(next) >= settings.reminderInterval {
                plan.append((next, .reminder))
                date = next
            } else {
                if date < last { plan.append((last, .last)) }
                return plan
            }
        }
        // Too many to schedule (watchOS keeps 64 at most): always keep the last one.
        if plan.last?.reason != .last, date < last { plan.append((last, .last)) }
        return plan
    }

    // MARK: - Helpers

    private func afterInterval(_ date: Date) -> Date {
        date.addingTimeInterval(settings.reminderInterval)
    }

    /// "No" on the last reminder means no more reminders until the time ends.
    private mutating func saidNo(to reason: AskReason, at date: Date) -> [PrayerEffect] {
        if reason == .last {
            phase = .due(nextAsk: .distantFuture, reason: .last)
            return []
        }
        return waitForNextReminder(from: date)
    }

    /// Next reminder after his interval. If it would come too close to the last
    /// reminder (less than one interval before it), skip straight to the last one,
    /// so he never gets two questions minutes apart.
    private mutating func waitForNextReminder(from date: Date) -> [PrayerEffect] {
        let next = afterInterval(date)
        let last = lastReminderTime

        if last.timeIntervalSince(next) >= settings.reminderInterval {
            phase = .due(nextAsk: next, reason: .reminder)
            return [.scheduleAsk(next, .reminder)]
        }
        if date < last {
            phase = .due(nextAsk: last, reason: .last)
            return [.scheduleAsk(last, .last)]
        }
        phase = .due(nextAsk: .distantFuture, reason: .reminder)
        return [.cancelAsk]
    }

    private mutating func complete(at date: Date, _ source: CompletionSource, save: Bool = true) -> [PrayerEffect] {
        let stop: [PrayerEffect] = inSession ? [.stopSession, .cancelGrace] : []
        phase = .completed(at: date, source: source)
        return stop + [.cancelAsk] + (save ? [.save(.completed(at: date, source: source))] : [])
    }

    private mutating func notConfirmed() -> [PrayerEffect] {
        let stop: [PrayerEffect] = inSession ? [.stopSession, .cancelGrace] : []
        phase = .notConfirmed
        return stop + [.cancelAsk, .save(.notConfirmed)]
    }
}
