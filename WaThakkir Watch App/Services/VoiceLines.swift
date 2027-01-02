//
//  VoiceLines.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//
//  Plays the recorded voice clips (Sounds/*.mp3).
//  A sentence is a list of clip names played one after another.
//

import AVFoundation
import SwiftUI
import WatchKit

@MainActor
enum VoiceLines {
    private static var player: AVAudioPlayer?
    private static var queue: Task<Void, Never>?
    private static let systemVoice = AVSpeechSynthesizer()

    /// Chosen on the iPhone and sent with the settings.
    static let enabledKey = "voiceOverEnabled"

    /// Plays the clips in order. A new call stops the one before it.
    static func play(_ names: [String]) {
        queue?.cancel()
        player?.stop()

        // VoiceOver already reads the screen; don't talk over it.
        systemVoice.stopSpeaking(at: .immediate)
        guard UserDefaults.standard.bool(forKey: enabledKey),
              !WKAccessibilityIsVoiceOverRunning() else { return }

        // .playback: the user asked for the voice, so it is heard in Silent Mode too.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)

        queue = Task {
            for name in names {
                if Task.isCancelled { return }
                guard let url = Bundle.main.url(forResource: name, withExtension: "mp3"),
                      let next = try? AVAudioPlayer(contentsOf: url) else {
                    // A sentence without a clip: use the system Arabic voice.
                    if !name.contains("_") {
                        let utterance = AVSpeechUtterance(string: name)
                        utterance.voice = AVSpeechSynthesisVoice(language: "ar-SA")
                        systemVoice.speak(utterance)
                    }
                    continue
                }
                player = next
                next.play()
                try? await Task.sleep(for: .seconds(next.duration))
            }
        }
    }

    // MARK: - Sentences with numbers

    /// "N دقيقة" (we have clips for 1 to 60).
    static func minutes(_ count: Int) -> [String] {
        (1...60).contains(count) ? ["min_\(count)"] : []
    }

    /// "الساعة ... و ... دقيقة صباحاً / مساءً"
    static func time(_ date: Date) -> [String] {
        let parts = Calendar(identifier: .gregorian).dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let hourOnClock = hour % 12 == 0 ? 12 : hour % 12

        return ["word_hour", "hour_\(hourOnClock)"]
            + minutes(parts.minute ?? 0)
            + [hour < 12 ? "word_am" : "word_pm"]
    }
}

extension Prayer {
    /// The prayer's part of a clip name, such as "time_fajr".
    var voiceKey: String {
        switch self {
        case .fajr: "fajr"
        case .dhuhr: "dhuhr"
        case .asr: "asr"
        case .maghrib: "maghrib"
        case .isha: "isha"
        }
    }
}

extension VoiceLines {
    /// Our clips for a sentence on screen, or the sentence itself.
    static func line(_ text: String) -> [String] {
        let clips = VoiceComposer.clips(text)
        return clips.isEmpty ? [text] : clips
    }
}

extension View {
    /// Tapping this view reads it. The view's own action still runs.
    func speaks(_ text: String) -> some View {
        simultaneousGesture(TapGesture().onEnded {
            VoiceLines.play(VoiceLines.line(text))
        })
    }

    /// Reads the screen as it opens (only if voice-over is on).
    func readsOnAppear(_ names: @escaping () -> [String]) -> some View {
        onAppear { VoiceLines.play(names()) }
    }
}
