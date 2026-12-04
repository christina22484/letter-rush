import { GameLanguage, normalizeArabic, normalizeEnglish } from "./textNormalization.js";

/**
 * Comprehensive bundled country catalog in English and Arabic (195+ UN/ISO
 * sovereign states plus widely used short names and Arabic/English aliases).
 */
const ENGLISH_COUNTRIES_RAW: readonly string[] = [
  "Afghanistan", "Albania", "Algeria", "Andorra", "Angola", "Antigua and Barbuda",
  "Argentina", "Armenia", "Australia", "Austria", "Azerbaijan", "Bahamas", "Bahrain",
  "Bangladesh", "Barbados", "Belarus", "Belgium", "Belize", "Benin", "Bhutan",
  "Bolivia", "Bosnia and Herzegovina", "Botswana", "Brazil", "Brunei", "Bulgaria",
  "Burkina Faso", "Burundi", "Cabo Verde", "Cape Verde", "Cambodia", "Cameroon",
  "Canada", "Central African Republic", "Chad", "Chile", "China", "Colombia",
  "Comoros", "Congo", "Republic of the Congo", "Democratic Republic of the Congo",
  "Costa Rica", "Cote d'Ivoire", "Ivory Coast", "Croatia", "Cuba", "Cyprus",
  "Czechia", "Czech Republic", "Denmark", "Djibouti", "Dominica",
  "Dominican Republic", "Ecuador", "Egypt", "El Salvador", "Equatorial Guinea",
  "Eritrea", "Estonia", "Eswatini", "Swaziland", "Ethiopia", "Fiji", "Finland",
  "France", "Gabon", "Gambia", "Georgia", "Germany", "Ghana", "Greece", "Grenada",
  "Guatemala", "Guinea", "Guinea-Bissau", "Guyana", "Haiti", "Honduras", "Hungary",
  "Iceland", "India", "Indonesia", "Iran", "Iraq", "Ireland", "Israel", "Italy",
  "Jamaica", "Japan", "Jordan", "Kazakhstan", "Kenya", "Kiribati", "Kuwait",
  "Kyrgyzstan", "Laos", "Latvia", "Lebanon", "Lesotho", "Liberia", "Libya",
  "Liechtenstein", "Lithuania", "Luxembourg", "Madagascar", "Malawi", "Malaysia",
  "Maldives", "Mali", "Malta", "Marshall Islands", "Mauritania", "Mauritius",
  "Mexico", "Micronesia", "Moldova", "Monaco", "Mongolia", "Montenegro", "Morocco",
  "Mozambique", "Myanmar", "Burma", "Namibia", "Nauru", "Nepal", "Netherlands",
  "Holland", "New Zealand", "Nicaragua", "Niger", "Nigeria", "North Korea",
  "North Macedonia", "Norway", "Oman", "Pakistan", "Palau", "Palestine", "Panama",
  "Papua New Guinea", "Paraguay", "Peru", "Philippines", "Poland", "Portugal",
  "Qatar", "Romania", "Russia", "Rwanda", "Saint Kitts and Nevis", "Saint Lucia",
  "Saint Vincent and the Grenadines", "Samoa", "San Marino", "Sao Tome and Principe",
  "Saudi Arabia", "Senegal", "Serbia", "Seychelles", "Sierra Leone", "Singapore",
  "Slovakia", "Slovenia", "Solomon Islands", "Somalia", "South Africa",
  "South Korea", "South Sudan", "Spain", "Sri Lanka", "Sudan", "Suriname",
  "Sweden", "Switzerland", "Syria", "Taiwan", "Tajikistan", "Tanzania", "Thailand",
  "Timor-Leste", "East Timor", "Togo", "Tonga", "Trinidad and Tobago", "Tunisia",
  "Turkey", "Turkiye", "Turkmenistan", "Tuvalu", "Uganda", "Ukraine",
  "United Arab Emirates", "UAE", "United Kingdom", "UK", "Britain", "England",
  "Scotland", "Wales", "United States", "United States of America", "USA",
  "America", "Uruguay", "Uzbekistan", "Vanuatu", "Vatican City", "Venezuela",
  "Vietnam", "Yemen", "Zambia", "Zimbabwe",
];

const ARABIC_COUNTRIES_RAW: readonly string[] = [
  "افغانستان", "البانيا", "الجزائر", "جزائر", "اندورا", "انغولا", "انتيغوا وباربودا",
  "الارجنتين", "ارجنتين", "ارمينيا", "استراليا", "النمسا", "نمسا", "اذربيجان",
  "البهاماس", "بهاماس", "البحرين", "بحرين", "بنغلاديش", "بربادوس", "بيلاروسيا",
  "بلجيكا", "بليز", "بنين", "بوتان", "بوليفيا", "البوسنة والهرسك", "بوسنة",
  "بوتسوانا", "البرازيل", "برازيل", "بروناي", "بلغاريا", "بوركينا فاسو", "بوروندي",
  "الرأس الأخضر", "كمبوديا", "الكاميرون", "كاميرون", "كندا", "جمهورية افريقيا الوسطى",
  "تشاد", "تشيلي", "الصين", "صين", "كولومبيا", "جزر القمر", "الكونغو", "كونغو",
  "كوستاريكا", "ساحل العاج", "كرواتيا", "كوبا", "قبرص", "التشيك", "تشيك",
  "الدنمارك", "دنمارك", "جيبوتي", "دومينيكا", "جمهورية الدومينيكان", "الاكوادور",
  "اكوادور", "مصر", "السلفادور", "سلفادور", "غينيا الاستوائية", "اريتريا",
  "استونيا", "اسواتيني", "اثيوبيا", "فيجي", "فنلندا", "فرنسا", "الغابون", "غابون",
  "غامبيا", "جورجيا", "المانيا", "غانا", "اليونان", "يونان", "غرينادا", "غواتيمالا",
  "غينيا", "غينيا بيساو", "غيانا", "هايتي", "هندوراس", "المجر", "هنغاريا",
  "ايسلندا", "الهند", "هند", "اندونيسيا", "ايران", "العراق", "عراق", "ايرلندا",
  "اسرائيل", "ايطاليا", "جامايكا", "اليابان", "يابان", "الاردن", "اردن",
  "كازاخستان", "كينيا", "كيريباتي", "الكويت", "كويت", "قرغيزستان", "لاوس",
  "لاتفيا", "لبنان", "ليسوتو", "ليبيريا", "ليبيا", "ليختنشتاين", "ليتوانيا",
  "لوكسمبورغ", "مدغشقر", "مالاوي", "ماليزيا", "المالديف", "مالديف", "مالي",
  "مالطا", "جزر مارشال", "موريتانيا", "موريشيوس", "المكسيك", "مكسيك",
  "ميكرونيزيا", "مولدوفا", "موناكو", "منغوليا", "الجبل الاسود", "المغرب", "مغرب",
  "موزمبيق", "ميانمار", "ناميبيا", "ناورو", "نيبال", "هولندا", "نيوزيلندا",
  "نيكاراغوا", "النيجر", "نيجر", "نيجيريا", "كوريا الشمالية", "مقدونيا الشمالية",
  "النرويج", "نرويج", "عمان", "سلطنة عمان", "باكستان", "بالاو", "فلسطين", "بنما",
  "بابوا غينيا الجديدة", "باراغواي", "بيرو", "الفلبين", "فلبين", "بولندا",
  "البرتغال", "برتغال", "قطر", "رومانيا", "روسيا", "رواندا", "سانت كيتس ونيفيس",
  "سانت لوسيا", "ساموا", "سان مارينو", "ساو تومي وبرينسيب", "السعودية",
  "المملكة العربية السعودية", "السنغال", "سنغال", "صربيا", "سيشل", "سيراليون",
  "سنغافورة", "سلوفاكيا", "سلوفينيا", "جزر سليمان", "الصومال", "صومال",
  "جنوب افريقيا", "كوريا الجنوبية", "جنوب السودان", "اسبانيا", "سريلانكا",
  "السودان", "سودان", "سورينام", "السويد", "سويد", "سويسرا", "سوريا", "تايوان",
  "طاجيكستان", "تنزانيا", "تايلاند", "تيمور الشرقية", "توغو", "تونغا",
  "ترينيداد وتوباغو", "تونس", "تركيا", "تركمانستان", "توفالو", "اوغندا",
  "اوكرانيا", "الامارات", "الامارات العربية المتحدة", "امارات", "المملكة المتحدة",
  "بريطانيا", "انجلترا", "اسكتلندا", "ويلز", "الولايات المتحدة",
  "الولايات المتحدة الامريكية", "امريكا", "اوروغواي", "اوزبكستان", "فانواتو",
  "الفاتيكان", "فاتيكان", "فنزويلا", "فيتنام", "اليمن", "يمن", "زامبيا", "زيمبابوي",
];

const NORMALIZED_EN_COUNTRIES = new Set<string>(
  ENGLISH_COUNTRIES_RAW.map((c) => normalizeEnglish(c))
);

const NORMALIZED_AR_COUNTRIES = new Set<string>(
  ARABIC_COUNTRIES_RAW.map((c) => normalizeArabic(c))
);

/**
 * Checks whether [answer] matches a valid country in the bundled catalog
 * for the selected [language].
 */
export function isValidCountry(answer: string, language: GameLanguage): boolean {
  if (language === "ar") {
    const normalized = normalizeArabic(answer);
    return NORMALIZED_AR_COUNTRIES.has(normalized);
  }
  const normalized = normalizeEnglish(answer);
  return NORMALIZED_EN_COUNTRIES.has(normalized);
}
