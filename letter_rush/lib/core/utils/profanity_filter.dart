import 'text_normalizer.dart';

/// Client-side bilingual profanity screener matching server enforcement.
abstract final class ProfanityFilter {
  static const List<String> _englishTerms = [
    'fuck', 'shit', 'bitch', 'asshole', 'bastard', 'dick', 'pussy', 'cunt',
    'whore', 'slut', 'faggot', 'nigger', 'nigga', 'retard', 'rape', 'porn',
    'cock', 'motherfucker', 'bullshit',
  ];

  static const List<String> _arabicTerms = [
    'كس', 'كسمك', 'زب', 'زبي', 'طيز', 'شرموط', 'شرموطه', 'قحب', 'قحبه',
    'منيك', 'متناك', 'نيك', 'عاهره', 'عاهر', 'كلب بن كلب', 'ابن الكلب',
    'خول', 'عرص', 'لبوه', 'مخنث',
  ];

  static final RegExp _tokenSplit = RegExp(r"[\s.,!?;:'\x22()\-_/\\]+");

  static String _foldLeetspeak(String input) {
    return TextNormalizer.normalizeEnglish(input)
        .replaceAll('0', 'o')
        .replaceAll('1', 'i')
        .replaceAll('3', 'e')
        .replaceAll('4', 'a')
        .replaceAll('5', 's')
        .replaceAll('7', 't')
        .replaceAll('@', 'a')
        .replaceAll(r'$', 's');
  }

  static bool containsProfanity(String rawText) {
    final enFolded = _foldLeetspeak(rawText);
    final enTokens = enFolded
        .split(_tokenSplit)
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();

    for (final term in _englishTerms) {
      if (enTokens.contains(term)) {
        return true;
      }
      if (term.length >= 5 && enFolded.replaceAll(' ', '').contains(term)) {
        return true;
      }
    }

    final arNorm = TextNormalizer.normalizeArabic(rawText);
    final arTokens = arNorm
        .split(_tokenSplit)
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();

    for (final rawTerm in _arabicTerms) {
      final term = TextNormalizer.normalizeArabic(rawTerm);
      if (term.contains(' ')) {
        if (arNorm.contains(term)) {
          return true;
        }
      } else if (arTokens.contains(term)) {
        return true;
      }
    }

    return false;
  }
}
