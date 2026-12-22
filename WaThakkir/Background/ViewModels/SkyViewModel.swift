import SwiftUI

struct SkyViewModel {
    let times: [(minute: Double, palette: SkyPalette)]
    let sunrise: Double
    let sunset: Double
    let blendPortion: Double = 0.6
    
    init(fajr: Double, sunrise: Double, dhuhr: Double,
         asr: Double, maghrib: Double, isha: Double) {
        self.times = [
            (fajr, .fajr), (dhuhr, .dhuhr), (asr, .asr),
            (maghrib, .maghrib), (isha, .isha)
        ]
        self.sunrise = sunrise
        self.sunset = maghrib
    }
    
    static let sample = SkyViewModel(fajr: 315, sunrise: 396, dhuhr: 716,
                                     asr: 900, maghrib: 1037, isha: 1127)

    
    static func minute(of date: Date) -> Double {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Double(c.hour! * 60 + c.minute!)
    }

    // MARK: لون السماء
    func palette(atMinute minute: Double) -> SkyPalette {
        for i in times.indices {
            let current = times[i]
            let next = times[(i + 1) % times.count]

            let start = current.minute
            var end = next.minute
            if end <= start { end += 1440 }

            var m = minute
            if m < start { m += 1440 }

            if m >= start && m < end {
                let length = end - start
                let blendStart = end - length * blendPortion
                if m < blendStart { return current.palette }

                let raw = (m - blendStart) / (end - blendStart)
                let t = raw * raw * (3 - 2 * raw)
                return current.palette.mixed(with: next.palette, by: t)
            }
        }
        return times[0].palette
    }

    // MARK: مكان الشمس
    func sunProgress(atMinute minute: Double) -> Double? {
        guard minute >= sunrise, minute <= sunset else { return nil }
        return (minute - sunrise) / (sunset - sunrise)
    }
}
