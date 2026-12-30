//
//  WatchScreenResolver.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//

//
//  WatchScreenResolver.swift
//  WaThakkir Watch App
//
//  Decides which screen the watch shows right now.
//  Same input always gives the same screen, so it's easy to test.
//

import Foundation

enum WatchScreenResolver {

    /// Rules in order; the first one that matches wins:
    /// setup → just finished → reminder notice → "بصلي / ذكرني" or a question → a session → the current prayer → home.
    static func resolve(isSetUp: Bool,
                        times: DayPrayerTimes,
                        flows: [Prayer: PrayerFlow],
                        justFinished: Prayer?,
                        reminderNotice: ReminderNotice? = nil,
                        now: Date) -> WatchScreen {

        guard isSetUp else { return .setupOnPhone }

        let next = times.nextPrayer(after: now)
        let home: WatchScreen = next.map { .next($0) } ?? .today

        if let prayer = justFinished { return .sessionFinished(prayer) }
        if let notice = reminderNotice { return .reminderSet(notice.prayer, minutes: notice.minutes) }

        // A question comes before anything else. Earlier prayers first, so a
        // question about Asr shows before Maghrib's adhan alert.
        for prayer in Prayer.allCases {
            switch flows[prayer]?.phase {
            case .confirmingDetection(let at, _):
                return .confirmDetected(prayer, at: at)
            case .askingInSession:
                return .confirm(prayer, .duringSession)
            // Only when it's time again, never right after "remind me later" (that's `.due`).
            case .asking(.prayerTime, _):
                return .prayerTime(prayer)
            case .asking(let reason, _), .askingAfterTime(let reason):
                return .confirm(prayer, reason)
            default:
                continue
            }
        }

        // Then a running session.
        for prayer in Prayer.allCases {
            switch flows[prayer]?.phase {
            case .tracking, .grace:
                return .inSession(prayer)
            default:
                continue
            }
        }

        // Then the prayer whose time is running now.
        guard let current = times.currentPrayer(at: now), let flow = flows[current] else { return home }

        switch flow.phase {
        case .completed(let at, _):
            return .prayed(current, at: at, next: next)
        default:
            return home
        }
    }
}
