//
//  PrayerViewModel+Testing.swift
//  WaThakkir Watch App
//
//  Shortcuts for the test screen (TestView): send the events that normally need
//  waiting (the adhan, a reminder, the end of the time) right now.
//

import Foundation

extension PrayerViewModel {

    /// The adhan, now. Earlier prayers stop waiting, as in `tick()`.
    func testAdhan(_ prayer: Prayer) {
        send(.adhan(.now), to: prayer)
        for earlier in Prayer.allCases where earlier.rawValue < prayer.rawValue {
            send(.nextPrayerStarted(.now), to: earlier)
        }
    }

    /// The next "did you pray?" is due now.
    func testAskNow(_ prayer: Prayer) {
        send(.askTime(.now), to: prayer)
    }

    /// The model saw the prayer end, now (the session must be running).
    func testPrayerEnded(_ prayer: Prayer) {
        send(.liveEndDetected(.now), to: prayer)
    }

    /// Skips the 5-minute wait after the model saw a prayer end.
    func testSkipWait(_ prayer: Prayer) {
        send(.graceElapsed(moreMotion: false, .now), to: prayer)
    }

    /// He walked away after the model saw a prayer.
    func testWalking(_ prayer: Prayer) {
        send(.walkingDetected(.now), to: prayer)
    }

    /// This prayer's time is over, now.
    func testEndOfTime(_ prayer: Prayer) {
        send(.windowEnded(.now), to: prayer)
    }
}

extension PrayerPhase {

    /// A short English line for the test screen.
    var testText: String {
        switch self {
        case .upcoming:             "upcoming"
        case .due:                  "waiting for a reminder"
        case .tracking:             "session running"
        case .grace:                "model saw the end, waiting"
        case .confirmingDetection:  "asking: detected?"
        case .askingInSession:      "asking (in session)"
        case .asking:               "asking"
        case .askingAfterTime:      "asking (time over)"
        case .completed:            "prayed ✓"
        case .notConfirmed:         "not confirmed"
        }
    }
}
