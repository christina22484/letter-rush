import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/security/secure_preferences.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/utils/connectivity_provider.dart';
import '../../../core/utils/profanity_filter.dart';
import '../../../core/utils/text_normalizer.dart';
import '../../../core/widgets/state_views.dart';
import '../application/auth_controller.dart';

/// Nickname setup and anonymous authentication screen with 13+ age gate.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  late final TextEditingController _nicknameController;
  bool _confirmed13Plus = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    final cached = ref.read(authControllerProvider).cachedNickname ?? '';
    _nicknameController = TextEditingController(text: cached);
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final clean = TextNormalizer.sanitize(_nicknameController.text);

    if (clean.length < AppConstants.minNicknameLength ||
        clean.length > AppConstants.maxNicknameLength) {
      setState(() => _localError = l10n.authNicknameErrorLength);
      return;
    }
    if (!TextNormalizer.isValidNicknameFormat(clean)) {
      setState(() => _localError = l10n.authNicknameErrorChars);
      return;
    }
    if (ProfanityFilter.containsProfanity(clean)) {
      setState(() => _localError = l10n.authNicknameErrorProfanity);
      return;
    }
    if (!_confirmed13Plus) {
      setState(() => _localError = l10n.authAgeRequiredError);
      return;
    }

    setState(() => _localError = null);
    await ref.read(authControllerProvider.notifier).submitNickname(clean);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final authState = ref.watch(authControllerProvider);
    final isOnline = ref.watch(isOnlineProvider).valueOrNull ?? true;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appName),
        actions: [
          IconButton(
            tooltip: l10n.homeLanguageToggleLabel,
            onPressed: () =>
                ref.read(preferencesProvider.notifier).toggleLocale(),
            icon: const Icon(Icons.translate_rounded),
          ),
        ],
      ),
      body: ResponsiveBody(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isOnline) ...[
                MaterialBanner(
                  content: Text(l10n.statusOfflineMessage),
                  leading: Icon(Icons.wifi_off_rounded,
                      color: theme.colorScheme.error),
                  actions: const [SizedBox.shrink()],
                ),
                const SizedBox(height: 16),
              ],
              Text(l10n.authTitle, style: theme.textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text(
                l10n.authSubtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _nicknameController,
                maxLength: AppConstants.maxNicknameLength,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                onChanged: (_) {
                  if (_localError != null) {
                    setState(() => _localError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: l10n.authNicknameLabel,
                  hintText: l10n.authNicknameHint,
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                  errorText: _localError ??
                      authState.failure?.localizedMessage(l10n),
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                toggled: _confirmed13Plus,
                child: CheckboxListTile(
                  value: _confirmed13Plus,
                  onChanged: authState.isSubmitting
                      ? null
                      : (v) => setState(() => _confirmed13Plus = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsetsDirectional.zero,
                  title: Text(l10n.authAgeConfirmation),
                ),
              ),
              const SizedBox(height: 20),
              if (authState.isSubmitting)
                AppLoadingView(message: l10n.commonLoading)
              else
                FilledButton.icon(
                  onPressed: isOnline ? _submit : null,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: Text(l10n.authEnterGame),
                ),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: () => context.push(AppRoutes.privacyPolicy),
                icon: const Icon(Icons.privacy_tip_outlined),
                label: Text(l10n.settingsPrivacyPolicy),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
