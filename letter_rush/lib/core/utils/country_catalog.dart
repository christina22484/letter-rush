import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/lobby/domain/room_models.dart';
import 'text_normalizer.dart';

/// Loads and caches the bundled EN & AR country catalogs for instant client
/// pre-validation feedback before submitting answers to the server.
class CountryCatalog {
  CountryCatalog({
    Set<String>? normalizedEn,
    Set<String>? normalizedAr,
  })  : _enCountries = normalizedEn ?? <String>{},
        _arCountries = normalizedAr ?? <String>{};

  Set<String> _enCountries;
  Set<String> _arCountries;
  bool _loaded = false;

  bool get isLoaded => _loaded;

  Future<void> ensureLoaded() async {
    if (_loaded) {
      return;
    }
    final enRaw = await rootBundle.loadString('assets/data/countries_en.json');
    final arRaw = await rootBundle.loadString('assets/data/countries_ar.json');

    final enList = (jsonDecode(enRaw) as List<dynamic>).cast<String>();
    final arList = (jsonDecode(arRaw) as List<dynamic>).cast<String>();

    _enCountries = enList.map(TextNormalizer.normalizeEnglish).toSet();
    _arCountries = arList.map(TextNormalizer.normalizeArabic).toSet();
    _loaded = true;
  }

  /// Creates an in-memory catalog directly from raw lists (useful in unit tests).
  factory CountryCatalog.fromLists({
    required List<String> english,
    required List<String> arabic,
  }) {
    final catalog = CountryCatalog(
      normalizedEn: english.map(TextNormalizer.normalizeEnglish).toSet(),
      normalizedAr: arabic.map(TextNormalizer.normalizeArabic).toSet(),
    );
    catalog._loaded = true;
    return catalog;
  }

  bool isValidCountry(String answer, GameLanguage language) {
    if (!_loaded) {
      return true; // Defer to authoritative server until assets finish loading
    }
    return switch (language) {
      GameLanguage.en =>
        _enCountries.contains(TextNormalizer.normalizeEnglish(answer)),
      GameLanguage.ar =>
        _arCountries.contains(TextNormalizer.normalizeArabic(answer)),
    };
  }
}

final countryCatalogProvider = Provider<CountryCatalog>((ref) {
  return CountryCatalog();
});
