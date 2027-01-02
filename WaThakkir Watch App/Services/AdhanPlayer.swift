//
//  AdhanPlayer.swift
//  WaThakkir Watch App
//
//  Plays the adhan from the watch speaker, after he taps the prayer notification.
//  A watch app can't open by itself or use its own notification sound,
//  so that tap is the earliest moment the watch can play it.
//

import AVFoundation
import Foundation

final class AdhanPlayer {

    private var player: AVAudioPlayer?

    func play() {
        guard player?.isPlaying != true,
              let url = Bundle.main.url(forResource: "adhan-clip", withExtension: "caf") else { return }
        do {
            // The default policy uses the speaker. `.longFormAudio` would ask for headphones.
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, policy: .default, options: [])
            try session.setActive(true)
            let newPlayer = try AVAudioPlayer(contentsOf: url)
            newPlayer.play()
            player = newPlayer
        } catch {
            print("Adhan: \(error)")
        }
    }

    func stop() {
        guard let player else { return }
        player.stop()
        self.player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
