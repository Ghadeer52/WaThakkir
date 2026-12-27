import SwiftUI

/// Drives the watch user flow: which screen is shown and what each action does.
@Observable
final class PrayerFlowViewModel {
    enum AskReason {
        case detected
        case halfHour
        case hourEnded
        case reminder
        case lastReminder
    }

    enum Step {
        case main
        case alarm
        case session
        case ask(AskReason)
        case saved
        case reminderSet
        case didIPray
    }

    var step: Step = .main
    let list = PrayerListViewModel()

    static let sessionDuration: TimeInterval = 60 * 60

    // Testing only: in Debug builds the one-hour session runs in one minute.
    #if DEBUG
    static let timeScale: Double = 60
    #else
    static let timeScale: Double = 1
    #endif

    private var sessionStart = Date.now
    private var progressAtSave: Double = 0
    private(set) var passedHalfHour = false
    private(set) var lastPrayedName: String?
    private(set) var lastPrayedTime = ""

    var currentPrayer: Prayer? {
        list.prayers.first { $0.status == .now }
    }

    var nextPrayerName: String {
        guard let index = list.prayers.firstIndex(where: { $0.status == .now }),
              index + 1 < list.prayers.count else { return "الصلاة التالية" }
        return list.prayers[index + 1].name
    }

    var prayerName: String {
        currentPrayer?.name ?? lastPrayedName ?? "العصر"
    }

    func showAlarm() { step = .alarm }
    func startSession() {
        sessionStart = .now
        passedHalfHour = false
        step = .session
    }

    func elapsed(at date: Date) -> TimeInterval {
        let seconds = date.timeIntervalSince(sessionStart) * Self.timeScale
        return min(max(seconds, 0), Self.sessionDuration)
    }

    func progress(at date: Date) -> Double {
        elapsed(at: date) / Self.sessionDuration
    }

    func checkSessionTime() {
        let elapsed = elapsed(at: .now)
        if elapsed >= Self.sessionDuration {
            ask(.hourEnded)
        } else if elapsed >= Self.sessionDuration / 2 && !passedHalfHour {
            passedHalfHour = true
            ask(.halfHour)
        }
    }

    var savedStartProgress: Double { progressAtSave }

    func askDidIPray() { step = .didIPray }

    func nextPrayerBegins() {
        list.beginNextPrayer()
        step = .alarm
    }
    func remindLater() { step = .reminderSet }
    func ask(_ reason: AskReason) { step = .ask(reason) }
    func backToMain() { step = .main }

    func answerYes() {
        if case .ask(let reason) = step, reason == .reminder || reason == .lastReminder {
            progressAtSave = 0
        } else {
            progressAtSave = progress(at: .now)
        }
        lastPrayedName = prayerName
        let style = Date.FormatStyle(date: .omitted, time: .shortened, locale: Locale(identifier: "ar_SA"))
        lastPrayedTime = Date.now.formatted(style)
        list.markCurrentPrayed()
        step = .saved
    }

    func answerNo(_ reason: AskReason) {
        switch reason {
        case .detected, .halfHour: step = .session
        case .hourEnded, .reminder: step = .reminderSet
        case .lastReminder: nextPrayerBegins()
        }
    }
}
