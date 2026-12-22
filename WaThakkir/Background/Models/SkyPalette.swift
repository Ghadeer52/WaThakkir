import SwiftUI

struct SkyPalette {
    let top: Color
    let mid: Color
    
    static let fajr    = SkyPalette(top: Color(.fajrTop),    mid: Color(.fajrMid))
    static let dhuhr   = SkyPalette(top: Color(.dhuhrTop),   mid: Color(.dhuhrMid))
    static let asr     = SkyPalette(top: Color(.asrTop),     mid: Color(.asrMid))
    static let maghrib = SkyPalette(top: Color(.maghribTop), mid: Color(.maghribMid))
    static let isha    = SkyPalette(top: Color(.ishaTop),    mid: Color(.ishaMid))
}
