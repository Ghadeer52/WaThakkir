//
//  ScreenModels.swift
//  WaThakkir Watch App
//
//  What the logic tells the screens. The logic decides, the UI draws.
//

import Foundation

// MARK: - Which screen

enum WatchScreen: Equatable {
    case setupOnPhone
    case prayerTime(Prayer)
    case reminderSet(Prayer, minutes: Int)
    case inSession(Prayer)

    /// He confirms so we never save the model's guess on its own.
    case confirmDetected(Prayer, at: Date)

    case confirm(Prayer, AskReason)
    case sessionFinished(Prayer)

    // Home screen
    case prayed(Prayer, at: Date, next: Prayer?)
    case next(Prayer)
    case today
}

// MARK: - Why we ask "did you pray?"

/// Same screen, different line of text.
enum AskReason: Equatable {
    /// Inside the session window: "حان وقت" again, with "بصلي" and "ذكرني لاحقًا".
    case prayerTime

    /// After the session window: "did you pray?" with yes and no.
    case reminder

    /// During the session, every reminder interval.
    case duringSession

    case sessionEnded

    /// 30 min before the end time sent by the iPhone. No reminders after it.
    case last

    case tappedInToday
}

// MARK: - Home screen rows

enum TodayMark: Equatable {
    case done(at: Date)

    /// Not "didn't pray": we just couldn't confirm it.
    case notConfirmed

    case now
    case next(at: Date)
    case later
}

struct TodayItem: Equatable, Identifiable {
    let prayer: Prayer
    let mark: TodayMark
    var id: Int { prayer.rawValue }
}

// MARK: - "Did I pray?" (watch-face button)

enum DidIPrayAnswer: Equatable {
    case prayed(Prayer, at: Date)
    case notYet(Prayer)

    /// Nothing special to show: the UI opens the home screen, where it's marked.
    case notConfirmed(Prayer)

    case noPrayerYet
}

// MARK: - "I'll remind you in X minutes"

struct ReminderNotice: Equatable {
    let prayer: Prayer
    let minutes: Int
}
