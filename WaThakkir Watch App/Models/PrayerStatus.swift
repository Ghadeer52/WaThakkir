//
//  PrayerStatus.swift
//  WaThakkir
//
//  Created by WajenN on 14/07/1448 AH.
//

//  The state of one prayer today: what gets saved on the watch and synced to the iPhone.
//  Shared with the iPhone target.
//

import Foundation

// MARK: - Status

/// Where one prayer stands today.
enum PrayerStatus: Equatable, Codable {
    /// Nothing recorded yet.
    case pending

    /// Marked ✓. Keeps the time and how it was confirmed.
    case completed(at: Date, source: CompletionSource)

    /// The prayer window ended without a "yes".
    /// This does NOT mean "did not pray": it only means we could not confirm it.
    /// Shown on both the watch and the iPhone.
    case notConfirmed
}

// MARK: - Source

/// How a prayer got its ✓.
/// Helps the team compare detections with real answers when testing the model.
enum CompletionSource: String, Codable {
    /// The session detected a prayer and he answered "yes" on the "we detected a prayer" screen.
    case detectedConfirmed

    /// He answered "yes" on the "did you pray?" screen on the watch.
    case confirmedByUser

    /// Saved on the iPhone, then synced to the watch.
    case fromPhone
}

