//
//  PhoneVoice.swift
//  WaThakkir
//
//  Plays the recorded voice clips (Voice/Sounds/*.mp3) on the iPhone.
//

import AVFoundation
import SwiftUI
import UIKit

@MainActor
enum PhoneVoice {
    private static var player: AVAudioPlayer?
    private static var queue: Task<Void, Never>?
    private static let systemVoice = AVSpeechSynthesizer()

    /// The user's choice, made in onboarding or Settings.
    static let enabledKey = "voiceOverEnabled"

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    /// Plays the clips in order. A new call stops the one before it.
    static func play(_ names: [String], force: Bool = false) {
        stop()

        // The clips are Arabic only. VoiceOver already reads the screen.
        guard force || isEnabled,
              DemoLanguage.shared.isArabic,
              !UIAccessibility.isVoiceOverRunning else { return }

        // .playback: the user asked for the voice, so it is heard in Silent Mode too.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)

        queue = Task {
            for name in names {
                if Task.isCancelled { return }
                guard let url = Bundle.main.url(forResource: name, withExtension: "mp3"),
                      let next = try? AVAudioPlayer(contentsOf: url) else {
                    // No clip: names like "min_5" are skipped, sentences are spoken.
                    if !name.contains("_") {
                        let utterance = AVSpeechUtterance(string: name)
                        utterance.voice = AVSpeechSynthesisVoice(language: "ar-SA")
                        systemVoice.speak(utterance)
                        while systemVoice.isSpeaking && !Task.isCancelled {
                            try? await Task.sleep(for: .milliseconds(100))
                        }
                    }
                    continue
                }
                player = next
                next.play()
                try? await Task.sleep(for: .seconds(next.duration))
            }
        }
    }

    static func stop() {
        queue?.cancel()
        player?.stop()
        systemVoice.stopSpeaking(at: .immediate)
    }

    // MARK: - Clip names

    static func key(_ prayer: Prayer) -> String {
        switch prayer {
        case .fajr: "fajr"
        case .dhuhr: "dhuhr"
        case .asr: "asr"
        case .maghrib: "maghrib"
        case .isha: "isha"
        }
    }

    /// The clips that say a sentence shown on screen.
    static func clips(forText text: String) -> [String] {
        VoiceComposer.clips(text)
    }
}

extension PrayerViewModel {
    /// One prayer card: name, time, then its status.
    func voiceLines(_ entry: PrayerEntry) -> [String] {
        let hour = schedule.calendar.component(.hour, from: entry.time)
        let minute = schedule.calendar.component(.minute, from: entry.time)

        var lines = ["name_\(PhoneVoice.key(entry.prayer))",
                     "word_hour", "hour_\(hour % 12 == 0 ? 12 : hour % 12)"]
        if minute > 0 { lines.append("min_\(minute)") }
        lines.append(hour < 12 ? "word_am" : "word_pm")

        switch state(entry) {
        case .future:
            lines.append("status_not_yet")
        case .upcoming:
            let left = max(1, Int((entry.time.timeIntervalSince(now) / 60).rounded(.up)))
            lines.append("ios_until_adhan")
            if (1...12).contains(left / 60) { lines.append("dur_h\(left / 60)") }
            if left % 60 > 0 { lines.append("min_\(left % 60)") }
        case .unconfirmed:
            lines.append("ios_not_logged")
        case .confirmed:
            lines.append("ios_logged")
        }
        return lines
    }
}

extension PhoneVoice {
    /// Speaks a sentence shown on screen: our clip if we have one,
    /// otherwise the system Arabic voice (city names, dates, errors).
    static func line(_ text: String) -> [String] {
        let clip = clips(forText: text)
        return clip.isEmpty ? [text] : clip
    }
}

extension View {
    /// Tapping this view reads it. The view's own action still runs.
    func speaks(_ text: String) -> some View {
        simultaneousGesture(TapGesture().onEnded {
            PhoneVoice.play(PhoneVoice.line(text))
        })
    }
}
