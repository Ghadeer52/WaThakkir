import SwiftUI

struct SkyPalette {
    let top: Color
    let mid: Color
    let darkness: Double
    
    static let fajr    = SkyPalette(top: Color(.fajrTop),    mid: Color(.fajrMid),    darkness: 0.3)
    static let dhuhr   = SkyPalette(top: Color(.dhuhrTop),   mid: Color(.dhuhrMid),   darkness: 0.4)
    static let asr     = SkyPalette(top: Color(.asrTop),     mid: Color(.asrMid),     darkness: 0.5)
    static let maghrib = SkyPalette(top: Color(.maghribTop), mid: Color(.maghribMid), darkness: 0.5)
    static let isha    = SkyPalette(top: Color(.ishaTop),    mid: Color(.ishaMid),    darkness: 0.3)
}

extension SkyPalette {
    func mixed(with other: SkyPalette, by t: Double) -> SkyPalette {
        SkyPalette(
            top: top.mix(with: other.top, by: t),
            mid: mid.mix(with: other.mid, by: t),
            darkness: darkness + (other.darkness - darkness) * t
        )
    }
}
