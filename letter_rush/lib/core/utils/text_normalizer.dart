import '../../features/lobby/domain/room_models.dart';

/// Client-side bilingual text normalization mirroring the authoritative server.
abstract final class TextNormalizer {
  static final RegExp _arabicDiacritics =
      RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED]');
  static final RegExp _arabicTatweel = RegExp(r'\u0640');
  static final RegExp _controlChars = RegExp(r'[\u0000-\u001F\u007F<>]');
  static final RegExp _multiSpace = RegExp(r'\s+');
  static final RegExp _safeNicknameChars = RegExp(
    r'^[\p{L}\p{N}_\s]{2,20}$',
    unicode: true,
  );

  // Common Latin diacritics mapped cleanly without external dependencies.
  static const Map<String, String> _latinAccentMap = {
    'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a',
    'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
    'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
    'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
    'ñ': 'n', 'ç': 'c', 'ý': 'y', 'ÿ': 'y',
  };

  /// Strips control characters, HTML angle brackets, and normalizes spacing.
  static String sanitize(String raw) {
    return raw
        .replaceAll(_controlChars, '')
        .replaceAll(_multiSpace, ' ')
        .trim();
  }

  /// Validates allowed nickname characters (letters, digits, spaces, underscore).
  static bool isValidNicknameFormat(String raw) {
    final cleaned = sanitize(raw);
    return _safeNicknameChars.hasMatch(cleaned);
  }

  /// Normalizes Arabic text:
  /// - أ إ آ ٱ -> ا
  /// - ة -> ه
  /// - ى -> ي
  /// - Strips tashkeel (diacritics) and tatweel (ـ)
  /// - Trims whitespace
  static String normalizeArabic(String input) {
    return sanitize(input)
        .replaceAll(_arabicDiacritics, '')
        .replaceAll(_arabicTatweel, '')
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .trim();
  }

  /// Normalizes English text: strips accents, lowercases, and trims whitespace.
  static String normalizeEnglish(String input) {
    final lower = sanitize(input).toLowerCase();
    final buffer = StringBuffer();
    for (final rune in lower.runes) {
      final ch = String.fromCharCode(rune);
      buffer.write(_latinAccentMap[ch] ?? ch);
    }
    return buffer.toString().trim();
  }

  static String normalizeByLanguage(String input, GameLanguage language) {
    return language == GameLanguage.ar
        ? normalizeArabic(input)
        : normalizeEnglish(input);
  }

  static bool startsWithLetter(
    String answer,
    String roundLetter,
    GameLanguage language,
  ) {
    final normAnswer = normalizeByLanguage(answer, language);
    final normLetter = normalizeByLanguage(roundLetter, language);
    if (normAnswer.isEmpty || normLetter.isEmpty) {
      return false;
    }
    return normAnswer.startsWith(normLetter);
  }

  static int normalizedLength(String answer, GameLanguage language) {
    return normalizeByLanguage(answer, language)
        .replaceAll(_multiSpace, '')
        .length;
  }
}
