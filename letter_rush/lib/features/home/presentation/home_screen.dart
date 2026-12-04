import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/router/route_guard_state.dart';
import '../../../core/security/secure_preferences.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/utils/connectivity_provider.dart';

/// Main Home Hub with responsive action cards, quick language switch,
/// How-To-Play guide, and offline awareness.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final nickname = ref.watch(routeGuardProvider).state.nickname ?? '';
    final isOnline = ref.watch(isOnlineProvider).valueOrNull ?? true;
    final prefs = ref.watch(preferencesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appName),
        actions: [
          Semantics(
            button: true,
            label: l10n.homeLanguageToggleLabel,
            child: IconButton(
              tooltip: l10n.homeLanguageToggleLabel,
              onPressed: () =>
                  ref.read(preferencesProvider.notifier).toggleLocale(),
              icon: const Icon(Icons.translate_rounded),
            ),
          ),
          Semantics(
            button: true,
            label: l10n.homeSettingsSemantics,
            child: IconButton(
              tooltip: l10n.homeSettingsSemantics,
              onPressed: () => context.push(AppRoutes.settings),
              icon: const Icon(Icons.settings_outlined),
            ),
          ),
        ],
      ),
      body: ResponsiveBody(
        maxWidth: 840,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final sizeClass = windowSizeClassForWidth(constraints.maxWidth);
            final useTwoColumns = sizeClass != WindowSizeClass.compact;

            final createCard = _HomeActionCard(
              icon: Icons.add_circle_rounded,
              title: l10n.homeCreateRoom,
              subtitle: l10n.homeCreateRoomDesc,
              containerColor: colors.primaryContainer,
              onContainerColor: colors.onPrimaryContainer,
              onTap: isOnline ? () => context.push(AppRoutes.createRoom) : null,
            );

            final joinCard = _HomeActionCard(
              icon: Icons.qr_code_scanner_rounded,
              title: l10n.homeJoinRoom,
              subtitle: l10n.homeJoinRoomDesc,
              containerColor: colors.secondaryContainer,
              onContainerColor: colors.onSecondaryContainer,
              onTap: isOnline ? () => context.push(AppRoutes.joinRoom) : null,
            );

            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isOnline) ...[
                    Card(
                      color: colors.errorContainer,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.all(14),
                        child: Row(
                          children: [
                            Icon(Icons.wifi_off_rounded,
                                color: colors.onErrorContainer),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                l10n.statusOfflineMessage,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colors.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text(
                    l10n.homeGreeting(nickname),
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.appTagline,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Chip(
                        label: Text(
                          prefs.localeCode == 'ar' ? 'العربية' : 'EN',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (useTwoColumns)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: createCard),
                        const SizedBox(width: 16),
                        Expanded(child: joinCard),
                      ],
                    )
                  else ...[
                    createCard,
                    const SizedBox(height: 14),
                    joinCard,
                  ],
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.lightbulb_outline_rounded,
                                  color: colors.tertiary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  l10n.homeHowToPlay,
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            l10n.homeHowToPlayBody,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HomeActionCard extends StatelessWidget {
  const _HomeActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.containerColor,
    required this.onContainerColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color containerColor;
  final Color onContainerColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: containerColor,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 112),
          child: Padding(
            padding: const EdgeInsetsDirectional.all(20),
            child: Row(
              children: [
                Icon(icon, size: 36, color: onContainerColor),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: onContainerColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: onContainerColor.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 18,
                  color: onContainerColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
