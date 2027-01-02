//
//  WidgetSnapshot.swift
//  WaThakkir
//
//  Created by WajenN on 24/07/1448 AH.
//  The data the iPhone app shares with the widget through the App Group.
//  Member of both targets: WaThakkir and WaThakkirWidgetExtension.
//  Uses Foundation and WidgetKit only, so it never depends on app code.
//

import Foundation
import WidgetKit

// MARK: - Data

/// One prayer as the widget sees it.
struct WidgetPrayer: Codable, Equatable {

    // 0 Fajr … 4 Isha, same order as the app's Prayer
    let index: Int

    // Adhan time
    let time: Date

    // Saved as prayed on the iPhone or the watch
    let confirmed: Bool
}

/// One day of prayers.
struct WidgetDay: Codable, Equatable {

    // Day key like "2027-1-2", in Riyadh time
    let day: String

    let prayers: [WidgetPrayer]
    
    // Official Hijri date from the prayer-times API, like "24 رجب 1448"
    var hijri: String? = nil
}

/// Everything the widget needs: the coming days and their prayers.
struct WidgetSnapshot: Codable, Equatable {

    let days: [WidgetDay]
    
    // Calendar chosen in the app's Settings: "hijri", "gregorian" or "system"
    var calendarType: String? = nil
}

// MARK: - Shared Storage

enum WidgetShared {

    static let appGroup = "group.Ghadeer.WaThakkir"

    // Must match `kind` in WaThakkirWidget.swift
    static let kind = "WaThakkirWidget"

    private static let key = "WaThakkir.widget.snapshot.v1"

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: appGroup)
    }

    // Riyadh calendar, same as the rest of the app
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh")
            ?? TimeZone(secondsFromGMT: 10800)!
        return calendar
    }

    // Same format as PhoneReminders.key, without the prayer part
    static func dayKey(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    // MARK: Read

    static func load() -> WidgetSnapshot? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    // MARK: Write

    /// Saves only when something changed, then refreshes the widget.
    /// Skipping equal data stops a loop, because PhoneSync reacts to every UserDefaults change.
    static func save(_ snapshot: WidgetSnapshot) {
        let encoder = JSONEncoder()

        // Same input always gives the same bytes, so the comparison below works
        encoder.outputFormatting = .sortedKeys

        guard let defaults,
              let data = try? encoder.encode(snapshot)
        else { return }

        if defaults.data(forKey: key) == data { return }

        defaults.set(data, forKey: key)
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
    }
}
