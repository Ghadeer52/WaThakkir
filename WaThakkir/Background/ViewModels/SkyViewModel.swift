import SwiftUI

struct SkyViewModel {
    // أوقات الصلاة بالدقائق من نص الليل (مثال: الرياض)
    let times: [(minute: Double, palette: SkyPalette)] = [
        (315,  .fajr),     // 5:15
        (716,  .dhuhr),    // 11:56
        (900,  .asr),      // 3:00
        (1037, .maghrib),  // 5:17
        (1127, .isha)      // 6:47
    ]

    let blendPortion: Double = 0.6   // آخر ٦٠٪ من الفترة يتحول فيها اللون

    let sunrise: Double = 396    // 6:36 الشروق
    let sunset:  Double = 1037   // 5:17 المغرب

    // MARK: - لون السماء
    func palette(atMinute minute: Double) -> SkyPalette {
        for i in times.indices {
            let current = times[i]
            let next = times[(i + 1) % times.count]

            let start = current.minute
            var end = next.minute
            if end <= start { end += 1440 }   // من العشاء لفجر بكرة

            var m = minute
            if m < start { m += 1440 }

            if m >= start && m < end {
                let length = end - start
                let blendStart = end - length * blendPortion
                if m < blendStart { return current.palette }   // ثابت

                let raw = (m - blendStart) / (end - blendStart) // 0 ← 1
                let t = raw * raw * (3 - 2 * raw)               // smoothstep
                return current.palette.mixed(with: next.palette, by: t)
            }
        }
        return times[0].palette
    }

    // MARK: - مكان الشمس
    // 0 = شروق (يسار) ← 1 = غروب (يمين)، nil = ليل
    func sunProgress(atMinute minute: Double) -> Double? {
        guard minute >= sunrise, minute <= sunset else { return nil }
        return (minute - sunrise) / (sunset - sunrise)
    }
}
