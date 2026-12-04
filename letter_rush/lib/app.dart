import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/l10n/app_localizations.dart';
import 'core/router/app_router.dart';
import 'core/security/secure_preferences.dart';
import 'core/theme/app_theme.dart';

/// Root MaterialApp widget configuring M3 light/dark themes, EN/AR localization,
/// explicit RTL/LTR [Directionality], and guarded `go_router` navigation.
class LetterRushApp extends ConsumerWidget {
  const LetterRushApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final router = ref.watch(appRouterProvider);
    final locale = prefs.locale;
    final textDirection =
        locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr;

    return Directionality(
      textDirection: textDirection,
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        onGenerateTitle: (ctx) => AppLocalizations.of(ctx).appName,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: prefs.themeMode,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );
  }
}
