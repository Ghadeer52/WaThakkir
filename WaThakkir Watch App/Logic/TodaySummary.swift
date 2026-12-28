//
//  TodaySummary.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//

import Foundation

enum TodaySummary {

    // MARK: - Home screen rows

    /// One row per prayer. The current prayer is highlighted while it's open;
    /// otherwise the next prayer is highlighted with its adhan time.
    static func items(times: DayPrayerTimes, flows: [Prayer: PrayerFlow], now: Date) -> [TodayItem] {
        let current = times.currentPrayer(at: now)
        let currentIsOpen = current.map { !(flows[$0]?.isFinal ?? false) } ?? false
        let next = times.nextPrayer(after: now)

        return Prayer.allCases.map { prayer in
            switch flows[prayer]?.phase {
            case .completed(let at, _):
                return TodayItem(prayer: prayer, mark: .done(at: at))

            // Still waiting for his answer after the time ended: the mark only
            // changes if he says yes.
            case .notConfirmed, .askingAfterTime:
                return TodayItem(prayer: prayer, mark: .notConfirmed)

            default:
                break
            }
            if prayer == current, currentIsOpen {
                return TodayItem(prayer: prayer, mark: .now)
            }
            if prayer == next, !currentIsOpen, let at = times.windowStart(prayer) {
                return TodayItem(prayer: prayer, mark: .next(at: at))
            }
            return TodayItem(prayer: prayer, mark: .later)
        }
    }

    /// For "my prayers: 2 of 5".
    static func prayedCount(_ flows: [Prayer: PrayerFlow]) -> Int {
        flows.values.filter { flow in
            if case .completed = flow.phase { true } else { false }
        }.count
    }

    // MARK: - Watch-face button

    /// About the current prayer, or the last one whose time started
    /// (so between sunrise and Dhuhr it answers about Fajr).
    static func didIPray(times: DayPrayerTimes, flows: [Prayer: PrayerFlow], now: Date) -> DidIPrayAnswer {
        let lastStarted = Prayer.allCases.last { (times.windowStart($0) ?? .distantFuture) <= now }
        guard let prayer = times.currentPrayer(at: now) ?? lastStarted else {
            return .noPrayerYet
        }

        switch flows[prayer]?.phase {
        case .completed(let at, _):
            return .prayed(prayer, at: at)
        case .notConfirmed, .askingAfterTime:
            return .notConfirmed(prayer)
        default:
            return .notYet(prayer)
        }
    }
}
