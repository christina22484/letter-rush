import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/security/secure_preferences.dart';
import '../../../core/theme/responsive.dart';
import '../../auth/application/auth_controller.dart';

/// Settings screen with Theme, EN/AR UI language, SFX/Haptics toggles,
/// Privacy Policy, Content Policy, and Delete My Data action.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final prefs = ref.watch(preferencesProvider);
    final prefsNotifier = ref.read(preferencesProvider.notifier);
    final authState = ref.watch(authControllerProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ResponsiveBody(
        child: ListView(
          children: [
            ListTile(
              leading: const Icon(Icons.translate_rounded),
              title: Text(l10n.settingsUiLanguage),
              subtitle: Text(prefs.localeCode == 'ar' ? 'العربية' : 'English'),
              onTap: prefsNotifier.toggleLocale,
            ),
            ListTile(
              leading: const Icon(Icons.brightness_6_outlined),
              title: Text(l10n.settingsAppearance),
              trailing: DropdownButton<ThemeMode>(
                value: prefs.themeMode,
                onChanged: (mode) {
                  if (mode != null) {
                    prefsNotifier.setThemeMode(mode);
                  }
                },
                items: [
                  DropdownMenuItem(
                    value: ThemeMode.system,
                    child: Text(l10n.settingsThemeSystem),
                  ),
                  DropdownMenuItem(
                    value: ThemeMode.light,
                    child: Text(l10n.settingsThemeLight),
                  ),
                  DropdownMenuItem(
                    value: ThemeMode.dark,
                    child: Text(l10n.settingsThemeDark),
                  ),
                ],
              ),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.volume_up_outlined),
              title: Text(l10n.settingsSoundEffects),
              value: prefs.soundEnabled,
              onChanged: prefsNotifier.setSoundEnabled,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.vibration_rounded),
              title: Text(l10n.settingsHaptics),
              value: prefs.hapticsEnabled,
              onChanged: prefsNotifier.setHapticsEnabled,
            ),
            const Divider(height: 28),
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 16,
                vertical: 6,
              ),
              child: Text(
                l10n.settingsSafetySection,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.policy_outlined),
              title: Text(l10n.settingsContentPolicy),
              onTap: () => context.push(AppRoutes.contentPolicy),
            ),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: Text(l10n.settingsPrivacyPolicy),
              onTap: () => context.push(AppRoutes.privacyPolicy),
            ),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.errorContainer,
                foregroundColor: theme.colorScheme.onErrorContainer,
              ),
              onPressed: authState.isSubmitting
                  ? null
                  : () => _confirmDeleteData(context, ref, l10n),
              icon: const Icon(Icons.delete_forever_outlined),
              label: Text(l10n.settingsDeleteData),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteData(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsDeleteDataConfirmTitle),
        content: Text(l10n.settingsDeleteDataConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.commonConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    final deleted =
        await ref.read(authControllerProvider.notifier).deleteMyData();
    if (deleted && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.settingsDeleteDataSuccess)),
      );
    }
  }
}

/// Policy display screen for Privacy Policy (with hosted URL) and Content Policy.
class PolicyScreen extends StatelessWidget {
  const PolicyScreen({super.key, required this.isPrivacy});

  final bool isPrivacy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isPrivacy ? l10n.settingsPrivacyPolicy : l10n.settingsContentPolicy,
        ),
      ),
      body: ResponsiveBody(
        child: SingleChildScrollView(
          child: Card(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isPrivacy
                        ? l10n.settingsPrivacyPolicyBody
                        : l10n.settingsContentPolicyBody,
                    style: theme.textTheme.bodyLarge,
                  ),
                  if (isPrivacy) ...[
                    const SizedBox(height: 16),
                    Text(
                      l10n.settingsPrivacyUrlLabel,
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 4),
                    SelectableText(
                      AppConstants.privacyPolicyUrl,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
