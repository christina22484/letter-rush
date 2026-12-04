import 'package:flutter_test/flutter_test.dart';
import 'package:letter_rush/core/utils/profanity_filter.dart';
import 'package:letter_rush/core/utils/text_normalizer.dart';
import 'package:letter_rush/features/lobby/domain/room_models.dart';

void main() {
  group('TextNormalizer', () {
    test('normalizes Arabic alef variants, taa marbuta, alef maqsura, tashkeel, and tatweel', () {
      expect(TextNormalizer.normalizeArabic('  أَحْمَـــد  '), 'احمد');
      expect(TextNormalizer.normalizeArabic('إِسْلَام'), 'اسلام');
      expect(TextNormalizer.normalizeArabic('آسْيَا'), 'اسيا');
      expect(TextNormalizer.normalizeArabic('ٱلْقَاهِرَة'), 'القاهره');
      expect(TextNormalizer.normalizeArabic('مُصْطَفَى'), 'مصطفي');
    });

    test('normalizes English case, accents, and extra whitespace', () {
      expect(TextNormalizer.normalizeEnglish('  Côte   d\'Ivoire '), "cote d'ivoire");
      expect(TextNormalizer.normalizeEnglish('RÉSUMÉ'), 'resume');
    });

    test('compares starting letter after normalization in both languages', () {
      expect(TextNormalizer.startsWithLetter('أرنب', 'ا', GameLanguage.ar), isTrue);
      expect(TextNormalizer.startsWithLetter('إبريق', 'ا', GameLanguage.ar), isTrue);
      expect(TextNormalizer.startsWithLetter('Éclair', 'E', GameLanguage.en), isTrue);
      expect(TextNormalizer.startsWithLetter('France', 'E', GameLanguage.en), isFalse);
    });

    test('sanitizes control characters and angle brackets', () {
      expect(TextNormalizer.sanitize(' <Alice>\n '), 'Alice');
      expect(TextNormalizer.isValidNicknameFormat('Player_1'), isTrue);
      expect(TextNormalizer.isValidNicknameFormat('X'), isFalse);
    });
  });

  group('ProfanityFilter', () {
    test('detects English and Arabic profanity including leetspeak and diacritics', () {
      expect(ProfanityFilter.containsProfanity('sh1t'), isTrue);
      expect(ProfanityFilter.containsProfanity('شَرْمُوطَة'), isTrue);
      expect(ProfanityFilter.containsProfanity('Giraffe'), isFalse);
      expect(ProfanityFilter.containsProfanity('زرافة'), isFalse);
    });
  });
}
