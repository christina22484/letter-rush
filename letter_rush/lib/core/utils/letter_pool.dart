import 'dart:math';

import '../../features/lobby/domain/room_models.dart';

/// Bilingual alphabet pools and unused-letter selection for rounds.
abstract final class LetterPool {
  static const List<String> _englishAlphabet = [
    'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M',
    'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
  ];
  static const Set<String> _englishHardLetters = {'X', 'Q', 'Z'};

  static const List<String> _arabicAlphabet = [
    'ا', 'ب', 'ت', 'ث', 'ج', 'ح', 'خ', 'د', 'ذ', 'ر', 'ز', 'س', 'ش', 'ص',
    'ض', 'ط', 'ظ', 'ع', 'غ', 'ف', 'ق', 'ك', 'ل', 'م', 'ن', 'ه', 'و', 'ي',
  ];
  static const Set<String> _arabicHardLetters = {'ظ', 'ض', 'غ', 'ث'};

  static final Random _random = Random.secure();

  static List<String> getLetterPool({
    required GameLanguage language,
    required bool includeHardLetters,
  }) {
    if (language == GameLanguage.ar) {
      return includeHardLetters
          ? List<String>.of(_arabicAlphabet)
          : _arabicAlphabet
              .where((ch) => !_arabicHardLetters.contains(ch))
              .toList(growable: false);
    }
    return includeHardLetters
        ? List<String>.of(_englishAlphabet)
        : _englishAlphabet
            .where((ch) => !_englishHardLetters.contains(ch))
            .toList(growable: false);
  }

  static String pickNextLetter({
    required GameLanguage language,
    required bool includeHardLetters,
    required List<String> usedLetters,
  }) {
    final pool = getLetterPool(
      language: language,
      includeHardLetters: includeHardLetters,
    );
    final used = usedLetters.toSet();
    final available = pool
        .where((letter) => !used.contains(letter))
        .toList(growable: false);
    final candidates = available.isNotEmpty ? available : pool;
    return candidates[_random.nextInt(candidates.length)];
  }
}
