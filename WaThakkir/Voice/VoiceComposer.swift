//
//  VoiceComposer.swift
//  WaThakkir
//
//  Turns a sentence on screen into recorded clips: whole sentences first,
//  then words, numbers, times and dates.
//  The iPhone and watch targets each have a copy of this file.
//

import Foundation

enum VoiceComposer {
    /// The clips for a sentence, or an empty list if some part was never recorded.
    static func clips(_ text: String) -> [String] {
        if text == "Apple Watch" { return ["x_apple_watch"] }
        if letters(text) == letters("ذكّرني بعد ١٠ دقائق"), text.contains("١٠") {
            return ["x_remind_me10"]
        }

        // English names inside an Arabic sentence ("تطبيق Watch") are skipped.
        let words = split(text).filter { word in
            !letters(word).isEmpty || word.contains(where: { $0.isNumber })
        }
        var result: [String] = []
        var i = 0

        while i < words.count {
            // The longest recorded sentence that starts here.
            var matched = false
            for end in stride(from: words.count, to: i, by: -1) {
                let key = words[i..<end].map { letters($0) }.joined(separator: " ")
                if var clip = sentences[key], !words[i..<end].contains(where: { number($0) != nil }) {
                    // "صليت الفجر؟" is a question, not the confirmation.
                    if clip.hasPrefix("prayed_"), text.contains("؟") {
                        clip = "did_pray_" + clip.dropFirst("prayed_".count)
                    }
                    result.append(clip)
                    i = end
                    matched = true
                    break
                }
            }
            if matched { continue }

            let word = words[i]

            // A time such as ٥:١٥
            let parts = word.split(separator: ":").compactMap { number(String($0)) }
            if parts.count == 2, (1...12).contains(parts[0]), (0...59).contains(parts[1]) {
                result += ["word_hour", "hour_\(parts[0])"]
                if parts[1] > 0 { result.append("min_\(parts[1])") }
                i += 1
                continue
            }

            if let value = number(word) {
                let unit = i + 1 < words.count ? letters(words[i + 1]) : ""
                if ["دقيقة", "دقائق", "دقيقتين", "د"].contains(unit), (1...60).contains(value) {
                    result.append("min_\(value)")
                    i += 2
                    continue
                }
                if (1...31).contains(value) {
                    result.append("num_\(value)")
                } else if [1448, 1449, 2027, 2028].contains(value) {
                    result.append("year_\(value)")
                } else {
                    return []
                }
                i += 1
                continue
            }

            // "هـ" after a Hijri year is not spoken.
            if letters(word) == "هـ" || letters(word).isEmpty && word.allSatisfy({ !$0.isLetter }) {
                i += 1
                continue
            }
            return []
        }
        return result
    }

    private static func split(_ text: String) -> [String] {
        let separators = CharacterSet.whitespacesAndNewlines
            .union(CharacterSet(charactersIn: "،,.؟?!…·-–/\u{200F}\u{200E}"))
        return text.components(separatedBy: separators).filter { !$0.isEmpty }
    }

    /// Only the Arabic letters, so tashkeel doesn't matter.
    private static func letters(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter {
            (0x0621...0x064A).contains($0.value)
        }))
    }

    /// Reads Arabic-Indic and Western digits.
    private static func number(_ text: String) -> Int? {
        var value = 0
        guard !text.isEmpty, text.count <= 4 else { return nil }
        for character in text {
            guard let digit = character.wholeNumberValue, digit < 10 else { return nil }
            value = value * 10 + digit
        }
        return value
    }

    private static let sentences: [String: String] = [
        "آخر اتصال ناجح": "set_last_success",
        "أبريل": "gm_4",
        "أحسنت كذا تسجل صلاتك": "tut_done_confirm",
        "أغسطس": "gm_8",
        "أكتوبر": "gm_10",
        "إذا ظهرت هذه العلامة اضغط هنا للتحقق من ساعتك": "tut_watchIndicator",
        "إذا فعلتها اضغط على أي شيء وبنقرأه لك": "voice_hint",
        "إعادة التحقق": "set_recheck",
        "إعادة المحاولة": "x_retry",
        "إعادة عرض شرح التطبيق": "set_replay_tutorial",
        "إغلاق": "set_close",
        "إلغاء التسجيل": "ios_cancel_log",
        "إلغاء تذكير الساعة": "x_cancel_reminder",
        "إلغاء تسجيل الصلاة": "x_remove_title",
        "إنهاء": "x_finish",
        "إنهاء الشرح": "tut_finish",
        "ابحث داخل المنطقة": "x_search_region",
        "ابحث عن مدينة أو قرية أو منطقة": "x_search_prompt",
        "ابدأ": "ob_start",
        "ابدأ الشرح": "tut_begin",
        "اختر التاريخ الهجري أو الميلادي أو حسب إعدادات جهازك": "tut_calendarType",
        "اختر المدينة": "x_choose_city",
        "اختر مدينة": "x_choose_city",
        "اختر طريقة صلاتك واقف أو جالس": "tut_prayerPosture",
        "اختر مدينتك عشان نعرض لك مواقيت الصلاة": "ob_choose_city",
        "اختر مدينتك يدويا": "x_choose_manual",
        "اختيار المدينة": "x_pick_city",
        "اختيار مدينة يدويا": "ios_choose_manual",
        "اربط ساعتك": "ob_link_watch",
        "اربط ساعتك بجهازك من تطبيق": "x_link",
        "استخدام موقعي": "ios_use_location",
        "استكشاف الإعدادات": "tut_explore_settings",
        "اسحب لليسار للعودة لليوم": "tut_swipe_back",
        "اسحب لليمين لعرض صلوات أمس": "tut_yesterday",
        "اضغط هنا لاختيار مدينتك": "tut_manualLocation",
        "اضغط هنا لاستكشاف الإعدادات": "tut_settings",
        "اضغط هنا لحفظ تغييراتك": "tut_saveSettings",
        "افتح التطبيق في جوالك": "open_on_phone",
        "افتح تطبيق وذكر على ساعتك للتحقق من الاتصال": "x_open_check",
        "افتح تطبيق وذكر على ساعتك وبعدها اضغط تحقق": "ob_open_then_check",
        "الآن": "status_now",
        "الأحد": "wd_1",
        "الأربعاء": "wd_4",
        "الإثنين": "wd_2",
        "الإعدادات": "set_title",
        "الاثنين": "wd_2",
        "التالي": "x_next",
        "التطبيق غير مثبت": "set_not_installed",
        "التنبيهات": "ob_notifications",
        "التنبيهات غير مفعلة": "x_notif_disabled",
        "التنبيهات مفعلة": "ob_notif_on",
        "التنبيهات مقفلة": "ob_notif_off",
        "التنبيهات والتذكيرات": "set_notif_title",
        "الثلاثاء": "wd_3",
        "الجمعة": "wd_6",
        "الخطوة": "word_step",
        "الخميس": "wd_5",
        "الدمام": "city_dammam",
        "الرياض": "city_riyadh",
        "السابق": "x_prev",
        "الساعة": "set_watch",
        "الساعة ما ردت": "ob_watch_no_reply",
        "الساعة مربوطة": "ob_watch_linked",
        "السبت": "wd_7",
        "السماح بالتنبيهات": "ob_allow_notif",
        "السماح بالوصول إلى الموقع غير مفعل": "x_loc_off",
        "الصلاة": "set_prayer",
        "الظهر": "name_dhuhr",
        "العشاء": "name_isha",
        "العصر": "name_asr",
        "العودة إلى اليوم": "x_back_today",
        "الفجر": "name_fajr",
        "القادمة": "status_next",
        "القراءة الصوتية": "voice_title",
        "المدن والقرى": "x_villages",
        "المدينة": "set_city",
        "المدينة المنورة": "city_madinah",
        "المغرب": "name_maghrib",
        "المنطقة الشرقية": "region_5",
        "الموقع": "set_location",
        "الوقت غير متاح": "x_time_unavailable",
        "انتقلت لمدينة ثانية حدث موقعك من هنا": "tut_refreshLocation",
        "باقي": "word_remaining",
        "باقي على الأذان": "ios_until_adhan",
        "بانتظار التحقق": "set_waiting",
        "بصلي": "will_pray",
        "بصلي الآن": "will_pray_now",
        "بعد": "word_after",
        "بنذكرك بصلاة الظهر": "remind_dhuhr",
        "بنذكرك بصلاة العشاء": "remind_isha",
        "بنذكرك بصلاة العصر": "remind_asr",
        "بنذكرك بصلاة الفجر": "remind_fajr",
        "بنذكرك بصلاة المغرب": "remind_maghrib",
        "تأكد أن ساعتك قريبة وافتح تطبيق وذكر عليها": "x_keep_near",
        "تأكد من اتصال ساعتك وافتح تطبيق وذكر عليها": "x_check_watch",
        "تبي التطبيق يقرأ لك بصوت": "voice_question",
        "تجاهل التغييرات": "set_discard",
        "تجربة فقط لن يتم الحفظ": "tut_trial",
        "تحديث موقعي الحالي": "set_refresh",
        "تحديد المدينة": "ios_set_city",
        "تحديد الموقع تلقائيا": "set_auto",
        "تحقق من الاتصال": "ob_check",
        "تحقق وزامن": "set_sync",
        "تخطي": "tut_skip",
        "تخطي الشرح": "x_skip_tutorial",
        "تذكير بالساعة": "x_watch_reminder",
        "تذكير في وقته ومتابعة بكل يسر": "ob_tagline",
        "تراجع": "ios_undo",
        "تصفح حسب المنطقة": "x_browse_region",
        "تعذر الاتصال": "set_failed",
        "تعذر تحديد المدينة بدقة اخترها من القائمة": "x_city_list",
        "تعذر تحديد مدينتك اخترها يدويا": "x_city_fail",
        "تعذر تحديد مدينتك حاول مرة أخرى": "x_city_retry",
        "تعذر تحديد موقعك حاول مرة أخرى": "x_loc_fail",
        "تعذر تحميل مواقيت اليوم": "x_today_fail",
        "تعذر تفعيل التنبيهات": "x_notif_fail",
        "تعذر حفظ التذكير": "x_save_rem_fail",
        "تعرض مواقيت الصلاة حسب المدينة المختارة": "set_times_by_city",
        "تعرف على وذكر": "tut_meet",
        "تفعيل التنبيهات": "set_enable_notif",
        "تم الاتصال بالساعة": "x_connected",
        "تم التراجع عن التسجيل": "tut_done_removal",
        "تم تسجيلها": "ios_logged",
        "تم حفظ وقت التذكير فعل التنبيهات من إعدادات الجهاز لتصلك تنبيهات الصلاة والتذكيرات": "x_reminder_saved",
        "تم ضبط تذكير للتحقق من اتصال الساعة": "x_reminder_set",
        "تمت": "status_done",
        "ثبت تطبيق وذكر على ساعتك من تطبيق": "x_install",
        "ثبت تطبيق وذكر على ساعتك من تطبيق في الجوال": "ob_install",
        "جار التحقق": "set_checking",
        "جار التحقق من الاتصال": "x_checking",
        "جار تحميل المواقيت": "x_loading",
        "جالس": "set_sitting",
        "جدة": "city_jeddah",
        "جرب البحث باسم آخر": "x_try_other",
        "جرب البحث باسم مدينة أخرى": "x_try_other",
        "جمادى الآخرة": "hm_6",
        "جمادى الأولى": "hm_5",
        "جمادى الثانية": "hm_6",
        "حان الآن وقت الصلاة": "ios_now",
        "حان وقت الظهر": "time_dhuhr",
        "حان وقت العشاء": "time_isha",
        "حان وقت العصر": "time_asr",
        "حان وقت الفجر": "time_fajr",
        "حان وقت المغرب": "time_maghrib",
        "حان وقت صلاة الظهر": "time_dhuhr",
        "حان وقت صلاة العشاء": "time_isha",
        "حان وقت صلاة العصر": "time_asr",
        "حان وقت صلاة الفجر": "time_fajr",
        "حان وقت صلاة المغرب": "time_maghrib",
        "حدد متى نذكرك بعد الأذان": "tut_reminders",
        "حسب إعدادات الجهاز": "set_device_date",
        "حفظ التغييرات": "set_save",
        "خلنا نتعرف على التطبيق بخطوات بسيطة": "tut_intro",
        "ديسمبر": "gm_12",
        "ذكرني بعد": "set_remind_after",
        "ذكرني بعد دقائق": "x_remind_me10",
        "ذكرني لاحقا": "remind_later",
        "ذو الحجة": "hm_12",
        "ذو القعدة": "hm_11",
        "ذي الحجة": "hm_12",
        "ذي القعدة": "hm_11",
        "ربيع الآخر": "hm_4",
        "ربيع الأول": "hm_3",
        "ربيع الثاني": "hm_4",
        "رجب": "hm_7",
        "رجوع": "back",
        "رمضان": "hm_9",
        "سبتمبر": "gm_9",
        "سجلت بالغلط اضغط هنا للتراجع": "tut_prayerRemoval",
        "سنذكرك بعد عشر دقائق": "x_remind10",
        "شعبان": "hm_8",
        "شوال": "hm_10",
        "ص": "word_am",
        "صامتة": "x_silent",
        "صباحا": "word_am",
        "صفر": "hm_2",
        "صلاة": "word_prayer",
        "صلاة الظهر": "name_dhuhr",
        "صلاة العشاء": "name_isha",
        "صلاة العصر": "name_asr",
        "صلاة الفجر": "name_fajr",
        "صلاة المغرب": "name_maghrib",
        "صلواتي أمس": "ios_yesterday",
        "صلواتي اليوم": "ios_today",
        "صليت اضغط هنا لتسجيل صلاتك": "tut_prayerConfirmation",
        "صليت الظهر": "prayed_dhuhr",
        "صليت العشاء": "prayed_isha",
        "صليت العصر": "prayed_asr",
        "صليت الفجر": "prayed_fajr",
        "صليت المغرب": "prayed_maghrib",
        "طريقة الصلاة": "set_posture",
        "غير مؤكدة": "status_unconfirmed",
        "غير متاحة": "x_unavailable",
        "غير مفعلة": "x_disabled",
        "غير مقترنة": "set_unpaired",
        "فبراير": "gm_2",
        "فتح إعدادات التنبيهات": "set_open_notif",
        "فتح إعدادات الجهاز": "set_device_settings",
        "فتح الإعدادات": "ios_open_settings",
        "فتح تطبيق": "ob_open_watch",
        "فعل التنبيهات لتصلك مواقيت الصلاة والتذكيرات": "set_notif_off_desc",
        "فعل التنبيهات من إعدادات الجهاز": "x_enable_in_settings",
        "فعل هذا الخيار لتحديد مدينتك تلقائيا": "tut_auto_on",
        "كل شي جاهز بنذكرك بالصلاة على ساعتك": "ob_all_ready",
        "لا": "no",
        "لا بدون صوت": "voice_no",
        "لا توجد نتائج": "x_no_results",
        "لا ليس بعد": "ios_not_yet",
        "لاحظنا أنك صليت": "noticed_prayed",
        "لاحقا": "ob_later",
        "لاختيار مدينتك يدويا أوقف هذا الخيار": "tut_manual_off",
        "لديك تغييرات لم يتم حفظها هل تود حفظها قبل الخروج": "set_unsaved",
        "لعرض مواقيت الصلاة حسب مدينتك يمكنك استخدام موقعك الحالي أو اختيار مدينتك يدويا": "ios_location_prompt",
        "لم تسجل بعد": "ios_not_logged",
        "لم تفعل بعد": "x_not_yet_enabled",
        "لم نتمكن من الاتصال بالساعة": "x_no_connect",
        "لم يحن وقتها": "status_not_yet",
        "م": "word_pm",
        "ما حان وقت صلاة بعد": "no_prayer_yet",
        "ما فيه ساعة مربوطة بجوالك اربطها من تطبيق وارجع هنا": "ob_no_watch",
        "ما قدرنا نأكد صلاة الظهر": "unsure_dhuhr",
        "ما قدرنا نأكد صلاة العشاء": "unsure_isha",
        "ما قدرنا نأكد صلاة العصر": "unsure_asr",
        "ما قدرنا نأكد صلاة الفجر": "unsure_fajr",
        "ما قدرنا نأكد صلاة المغرب": "unsure_maghrib",
        "ما لاحظنا صلاة الظهر": "not_seen_dhuhr",
        "ما لاحظنا صلاة العشاء": "not_seen_isha",
        "ما لاحظنا صلاة العصر": "not_seen_asr",
        "ما لاحظنا صلاة الفجر": "not_seen_fajr",
        "ما لاحظنا صلاة المغرب": "not_seen_maghrib",
        "ما لاحظنا صلاة للحين": "not_noticed_yet",
        "مارس": "gm_3",
        "مايو": "gm_5",
        "متابعة التعديل": "set_keep_editing",
        "متصلة": "set_connected",
        "محرم": "hm_1",
        "مدن رئيسية": "x_main_cities",
        "مساء": "word_pm",
        "معك في كل صلاة": "ob_with_you",
        "مفعلة": "x_enabled",
        "مكة المكرمة": "city_makkah",
        "ممتاز رجعت لصلوات اليوم": "tut_done_yesterday",
        "من": "word_of",
        "من هنا تقدر تتحقق من اتصال ساعتك": "tut_watchConnection",
        "من هنا تقدر تفعل تحديد موقعك تلقائيا": "tut_automaticLocation",
        "منطقة الباحة": "region_12",
        "منطقة الجوف": "region_13",
        "منطقة الحدود الشمالية": "region_9",
        "منطقة الرياض": "region_1",
        "منطقة القصيم": "region_4",
        "منطقة المدينة المنورة": "region_3",
        "منطقة تبوك": "region_7",
        "منطقة جازان": "region_10",
        "منطقة حائل": "region_8",
        "منطقة عسير": "region_6",
        "منطقة مكة المكرمة": "region_2",
        "منطقة نجران": "region_11",
        "مواقيت أمس غير متاحة": "x_yesterday_unavailable",
        "مواقيت الصلاة غير متوفرة حاليا": "x_times_unavailable",
        "مواقيت الصلاة متاحة حاليا داخل المملكة العربية السعودية فقط": "x_saudi_times",
        "ميلادي": "set_gregorian",
        "نتائج البحث": "x_results",
        "نتابع صلاة الظهر": "follow_dhuhr",
        "نتابع صلاة العشاء": "follow_isha",
        "نتابع صلاة العصر": "follow_asr",
        "نتابع صلاة الفجر": "follow_fajr",
        "نتابع صلاة المغرب": "follow_maghrib",
        "نجهز مدينتك وأوقات الصلاة": "preparing_times",
        "نحتفظ بآخر مدينة تم تحديدها يمكنك تحديث موقعك عند الانتقال إلى مدينة أخرى": "set_keep_city",
        "ندعم مدن المملكة العربية السعودية حاليا": "x_saudi_only",
        "نرسل لك تنبيه أول ما يدخل وقت الصلاة": "ob_notif_desc",
        "نعم": "yes",
        "نعم صليتها": "ios_yes_prayed",
        "نعم فعل القراءة الصوتية": "voice_yes",
        "نوع التاريخ": "set_date_type",
        "نوفمبر": "gm_11",
        "هجري": "set_hijri",
        "هل تريد إلغاء تسجيل صلاة الظهر": "unlog_dhuhr",
        "هل تريد إلغاء تسجيل صلاة العشاء": "unlog_isha",
        "هل تريد إلغاء تسجيل صلاة العصر": "unlog_asr",
        "هل تريد إلغاء تسجيل صلاة الفجر": "unlog_fajr",
        "هل تريد إلغاء تسجيل صلاة المغرب": "unlog_maghrib",
        "هنا تشوف كم باقي على الصلاة القادمة": "tut_prayerCountdown",
        "واقف": "set_standing",
        "وذكر": "app_name",
        "وين مدينتك": "ob_where_city",
        "يصلك تنبيه عند دخول وقت الصلاة ثم تذكير حسب المدة التي تختارها": "set_notif_on_desc",
        "يناير": "gm_1",
        "يوليو": "gm_7",
        "يونيو": "gm_6",
    ]
}
