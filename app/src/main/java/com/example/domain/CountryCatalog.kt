package com.example.domain

/**
 * Bundled bilingual country catalog covering UN member states and widely recognized names
 * in both English and Arabic (including common colloquial forms in the Arabic game).
 */
object CountryCatalog {

    private val rawEnglishCountries = listOf(
        "Afghanistan", "Albania", "Algeria", "Andorra", "Angola", "Antigua", "Antigua and Barbuda",
        "Argentina", "Armenia", "Australia", "Austria", "Azerbaijan", "Bahamas", "Bahrain",
        "Bangladesh", "Barbados", "Belarus", "Belgium", "Belize", "Benin", "Bhutan", "Bolivia",
        "Bosnia", "Bosnia and Herzegovina", "Botswana", "Brazil", "Britain", "Brunei", "Bulgaria",
        "Burkina Faso", "Burundi", "Cabo Verde", "Cambodia", "Cameroon", "Canada", "Cape Verde",
        "Central African Republic", "Chad", "Chile", "China", "Colombia", "Comoros", "Congo",
        "Costa Rica", "Croatia", "Cuba", "Cyprus", "Czechia", "Czech Republic", "Denmark",
        "Djibouti", "Dominica", "Dominican Republic", "DR Congo", "East Timor", "Ecuador",
        "Egypt", "El Salvador", "England", "Equatorial Guinea", "Eritrea", "Estonia", "Eswatini",
        "Ethiopia", "Fiji", "Finland", "France", "Gabon", "Gambia", "Georgia", "Germany", "Ghana",
        "Greece", "Grenada", "Guatemala", "Guinea", "Guinea-Bissau", "Guyana", "Haiti", "Holland",
        "Honduras", "Hungary", "Iceland", "India", "Indonesia", "Iran", "Iraq", "Ireland",
        "Italy", "Ivory Coast", "Jamaica", "Japan", "Jordan", "Kazakhstan", "Kenya", "Kiribati",
        "Kosovo", "Kuwait", "Kyrgyzstan", "Laos", "Latvia", "Lebanon", "Lesotho", "Liberia",
        "Libya", "Liechtenstein", "Lithuania", "Luxembourg", "Madagascar", "Malawi", "Malaysia",
        "Maldives", "Mali", "Malta", "Marshall Islands", "Mauritania", "Mauritius", "Mexico",
        "Micronesia", "Moldova", "Monaco", "Mongolia", "Montenegro", "Morocco", "Mozambique",
        "Myanmar", "Namibia", "Nauru", "Nepal", "Netherlands", "New Zealand", "Nicaragua", "Niger",
        "Nigeria", "North Korea", "North Macedonia", "Norway", "Oman", "Pakistan", "Palau",
        "Palestine", "Panama", "Papua New Guinea", "Paraguay", "Peru", "Philippines", "Poland",
        "Portugal", "Qatar", "Romania", "Russia", "Rwanda", "Saint Kitts", "Saint Lucia",
        "Samoa", "San Marino", "Saudi Arabia", "Scotland", "Senegal", "Serbia", "Seychelles",
        "Sierra Leone", "Singapore", "Slovakia", "Slovenia", "Solomon Islands", "Somalia",
        "South Africa", "South Korea", "South Sudan", "Spain", "Sri Lanka", "Sudan", "Suriname",
        "Sweden", "Switzerland", "Syria", "Taiwan", "Tajikistan", "Tanzania", "Thailand",
        "Timor-Leste", "Togo", "Tonga", "Trinidad and Tobago", "Tunisia", "Turkey", "Turkiye",
        "Turkmenistan", "Tuvalu", "Uganda", "Ukraine", "United Arab Emirates", "UAE",
        "United Kingdom", "UK", "United States", "United States of America", "USA", "Uruguay",
        "Uzbekistan", "Vanuatu", "Vatican", "Vatican City", "Venezuela", "Vietnam", "Wales",
        "Yemen", "Zambia", "Zimbabwe"
    )

    private val rawArabicCountries = listOf(
        "أفغانستان", "ألبانيا", "الجزائر", "جزائر", "أندورا", "أنغولا", "أنتيغوا", "الأرجنتين",
        "أرجنتين", "أرمينيا", "أستراليا", "النمسا", "نمسا", "أذربيجان", "الباهاماس", "البحرين",
        "بحرين", "بنغلاديش", "باربادوس", "بيلاروسيا", "بلجيكا", "بليز", "بنين", "بوتان",
        "بوليفيا", "البوسنة", "بوسنة", "بوتسوانا", "البرازيل", "برازيل", "بريطانيا", "بروناي",
        "بلغاريا", "بوركينا فاسو", "بوروندي", "كمبوديا", "الكاميرون", "كاميرون", "كندا",
        "تشاد", "تشيلي", "الصين", "صين", "كولومبيا", "جزر القمر", "الكونغو", "كوستاريكا",
        "كرواتيا", "كوبا", "قبرص", "التشيك", "تشيك", "الدنمارك", "دنمارك", "جيبوتي", "دومينيكا",
        "الإكوادور", "إكوادور", "مصر", "السلفادور", "إنجلترا", "إريتريا", "إستونيا", "إسواتيني",
        "إثيوبيا", "فيجي", "فنلندا", "فرنسا", "الغابون", "غامبيا", "جورجيا", "ألمانيا", "غانا",
        "اليونان", "يونان", "غرينادا", "غواتيمالا", "غينيا", "غيانا", "هايتي", "هولندا",
        "هندوراس", "المجر", "هنغاريا", "أيسلندا", "الهند", "هند", "إندونيسيا", "إيران",
        "العراق", "عراق", "أيرلندا", "إيطاليا", "ساحل العاج", "جامايكا", "اليابان", "يابان",
        "الأردن", "أردن", "كازاخستان", "كينيا", "كوسوفو", "الكويت", "كويت", "قرغيزستان",
        "لاوس", "لاتفيا", "لبنان", "ليسوتو", "ليبيريا", "ليبيا", "ليختنشتاين", "ليتوانيا",
        "لوكسمبورغ", "مدغشقر", "مالاوي", "ماليزيا", "المالديف", "مالي", "مالطا", "موريتانيا",
        "موريشيوس", "المكسيك", "مكسيك", "مولدوفا", "موناكو", "منغوليا", "الجبل الأسود",
        "المغرب", "مغرب", "موزمبيق", "ميانمار", "ناميبيا", "ناورو", "نيبال", "نيوزيلندا",
        "نيكاراغوا", "النيجر", "نيجيريا", "كوريا الشمالية", "النرويج", "نرويج", "عمان", "عُمان",
        "باكستان", "بالاو", "فلسطين", "بنما", "باراغواي", "بيرو", "الفلبين", "فلبين", "بولندا",
        "البرتغال", "برتغال", "قطر", "رومانيا", "روسيا", "رواندا", "ساموا", "سان مارينو",
        "السعودية", "المملكة العربية السعودية", "سعودية", "اسكتلندا", "السنغال", "سنغال", "صربيا",
        "سيشل", "سيراليون", "سنغافورة", "سلوفاكيا", "سلوفينيا", "الصومال", "صومال",
        "جنوب أفريقيا", "كوريا الجنوبية", "كوريا", "جنوب السودان", "إسبانيا", "سريلانكا",
        "السودان", "سودان", "سورينام", "السويد", "سويد", "سويسرا", "سوريا", "تايوان",
        "طاجيكستان", "تنزانيا", "تايلاند", "تيمور الشرقية", "توغو", "تونغا", "تونس", "تركيا",
        "تركمانستان", "توفالو", "أوغندا", "أوكرانيا", "الإمارات", "إمارات", "أوروغواي",
        "أوزبكستان", "فانواتو", "الفاتيكان", "فنزويلا", "فيتنام", "اليمن", "يمن", "زامبيا",
        "زيمبابوي", "أمريكا", "الولايات المتحدة", "ظفار", "ضباء", "غانا", "ثيساليا"
    )

    private val normalizedEnglishSet: Set<String> by lazy {
        rawEnglishCountries.map { TextNormalizer.normalizeEnglish(it) }.toSet()
    }

    private val normalizedArabicSet: Set<String> by lazy {
        rawArabicCountries.map { TextNormalizer.normalizeArabic(it) }.toSet()
    }

    fun isValidCountry(input: String, language: GameLanguage): Boolean {
        return when (language) {
            GameLanguage.EN -> TextNormalizer.normalizeEnglish(input) in normalizedEnglishSet
            GameLanguage.AR -> TextNormalizer.normalizeArabic(input) in normalizedArabicSet
        }
    }
}
