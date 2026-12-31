//
//  SyncStateTests.swift
//  WaThakkir Watch AppTests
//
//  The watch and the iPhone must end up the same, whatever the order,
//  the delay or the number of times the messages arrive.
//

import Foundation
import Testing
@testable import WaThakkir_Watch_App

private func at(_ minutes: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: minutes * 60)
}

private let day = DayKey.of(at(0))

private func done(_ prayer: Prayer, _ minutes: Double, _ source: CompletionSource = .confirmedByUser) -> SyncRecord {
    SyncRecord(day: day, prayer: prayer, status: .completed(at: at(minutes), source: source))
}

private func removed(_ prayer: Prayer) -> SyncRecord {
    SyncRecord(day: day, prayer: prayer, status: .pending)
}

struct SyncStateTests {

    @Test func yesOnTheWatchReachesThePhoneOnce() {
        var watch = SyncState(), phone = SyncState()
        watch.set(done(.asr, 5), at: at(5))
        #expect(phone.merge(watch).records == [done(.asr, 5)])
        #expect(phone.merge(watch).records.isEmpty)     // the same message again
        #expect(watch.merge(phone).records.isEmpty)     // and nothing bounces back
    }

    @Test func eachSideKeepsItsOwnAndTakesTheOther() {
        var watch = SyncState(), phone = SyncState()
        watch.set(done(.asr, 5), at: at(5))
        phone.set(done(.dhuhr, 6, .fromPhone), at: at(6))
        let sent = watch
        #expect(watch.merge(phone).records.map(\.prayer) == [.dhuhr])
        #expect(phone.merge(sent).records.map(\.prayer) == [.asr])
    }

    @Test func removingATickReachesTheOtherSide() {
        var watch = SyncState(), phone = SyncState()
        watch.set(done(.asr, 5), at: at(5))
        phone.merge(watch)
        phone.set(removed(.asr), at: at(8))
        #expect(watch.merge(phone).records == [removed(.asr)])
    }

    @Test func oldTickArrivingLateDoesNotUndoTheRemoval() {
        var watch = SyncState(), phone = SyncState()
        watch.set(done(.asr, 5), at: at(5))
        let old = watch
        phone.merge(old)
        phone.set(removed(.asr), at: at(8))
        #expect(phone.merge(old).records.isEmpty)
        #expect(phone.changes.first?.record == removed(.asr))
    }

    @Test func oldRemovalArrivingLateDoesNotUndoANewerTick() {
        var watch = SyncState(), phone = SyncState()
        watch.set(done(.asr, 5), at: at(5))
        phone.merge(watch)
        phone.set(removed(.asr), at: at(8))
        let removal = phone
        phone.set(done(.asr, 10, .fromPhone), at: at(10))

        watch.merge(phone)                                // the newer one came first
        #expect(watch.merge(removal).records.isEmpty)
        #expect(watch.changes.first?.record == done(.asr, 5))
    }

    @Test func handledIsReportedOnce() {
        var watch = SyncState(), phone = SyncState()
        let item = SyncHandled(day: day, prayer: .isha)
        watch.markHandled(item)
        #expect(phone.merge(watch).handled == [item])
        #expect(phone.merge(watch).handled.isEmpty)
    }

    @Test func keepsOnlyYesterdayAndToday() {
        var state = SyncState()
        state.set(done(.asr, 5), at: at(5))
        state.prune(now: at(24 * 60))
        #expect(state.changes.count == 1)
        state.prune(now: at(48 * 60))
        #expect(state.changes.isEmpty)
    }

    @Test func survivesSavingAndLoading() throws {
        let name = "SyncStateTests"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var state = SyncState()
        state.set(done(.asr, 5), at: at(5))
        state.save(to: defaults, now: at(6))
        #expect(SyncState.load(from: defaults) == state)
    }

    // 21:30 UTC is already the next day in Riyadh, and the year is never a Hijri one.
    @Test func dayIsTheGregorianDayInRiyadh() throws {
        let date = try #require(ISO8601DateFormatter().date(from: "2026-12-31T21:30:00Z"))
        #expect(DayKey.of(date) == "2027-01-01")
    }
}
