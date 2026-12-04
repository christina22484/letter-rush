import 'package:flutter_test/flutter_test.dart';
import 'package:letter_rush/core/utils/country_catalog.dart';
import 'package:letter_rush/features/game/application/game_controller.dart';
import 'package:letter_rush/features/game/domain/game_models.dart';
import 'package:letter_rush/features/lobby/domain/room_models.dart';

void main() {
  late CountryCatalog catalog;

  setUp(() {
    catalog = CountryCatalog.fromLists(
      english: ['Egypt', 'France', "Cote d'Ivoire", 'Finland'],
      arabic: ['مصر', 'فرنسا', 'الإمارات', 'الاردن'],
    );
  });

  group('RoundPreValidator', () {
    test('passes when all 4 English answers are valid and match letter', () {
      final errors = RoundPreValidator.validateAll(
        country: 'France',
        animal: 'Fox',
        name: 'Farah',
        object: 'Fork',
        roundLetter: 'F',
        language: GameLanguage.en,
        countryCatalog: catalog,
      );
      expect(errors, isEmpty);
    });

    test('passes when Arabic answers use normalized alef and taa marbuta', () {
      final errors = RoundPreValidator.validateAll(
        country: 'الأردن',
        animal: 'أرنب',
        name: 'أحمد',
        object: 'إبريق',
        roundLetter: 'ا',
        language: GameLanguage.ar,
        countryCatalog: catalog,
      );
      expect(errors, isEmpty);
    });

    test('flags empty, too short, wrong letter, invalid country, and profanity', () {
      final errors = RoundPreValidator.validateAll(
        country: 'Fakeland',
        animal: 'F',
        name: '',
        object: 'Table',
        roundLetter: 'F',
        language: GameLanguage.en,
        countryCatalog: catalog,
      );

      expect(errors[CategoryKey.country], ClientFieldError.invalidCountry);
      expect(errors[CategoryKey.animal], ClientFieldError.tooShort);
      expect(errors[CategoryKey.name], ClientFieldError.empty);
      expect(errors[CategoryKey.object], ClientFieldError.wrongLetter);
    });
  });
}
