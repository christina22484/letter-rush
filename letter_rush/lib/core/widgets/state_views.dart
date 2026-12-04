import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

/// Shared state feedback widgets (Loading, Empty, Error, Offline) supporting
/// RTL layouts, large font scaling (up to 200%), and screen-reader semantics.
class AppLoadingView extends StatelessWidget {
  const AppLoadingView({
    super.key,
    this.message,
  });

  final String? message;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              message ?? l10n.commonLoading,
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class AppStatusStateView extends StatelessWidget {
  const AppStatusStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.isError = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isError;

  factory AppStatusStateView.offline(
    BuildContext context, {
    VoidCallback? onRetry,
  }) {
    final l10n = AppLocalizations.of(context);
    return AppStatusStateView(
      icon: Icons.wifi_off_rounded,
      title: l10n.statusOfflineTitle,
      message: l10n.statusOfflineMessage,
      actionLabel: onRetry != null ? l10n.commonRetry : null,
      onAction: onRetry,
      isError: true,
    );
  }

  factory AppStatusStateView.error(
    BuildContext context, {
    String? message,
    VoidCallback? onRetry,
  }) {
    final l10n = AppLocalizations.of(context);
    return AppStatusStateView(
      icon: Icons.error_outline_rounded,
      title: l10n.statusErrorTitle,
      message: message ?? l10n.statusErrorGeneric,
      actionLabel: onRetry != null ? l10n.commonRetry : null,
      onAction: onRetry,
      isError: true,
    );
  }

  factory AppStatusStateView.empty(
    BuildContext context, {
    required String message,
    IconData icon = Icons.inbox_outlined,
  }) {
    final l10n = AppLocalizations.of(context);
    return AppStatusStateView(
      icon: icon,
      title: l10n.statusEmptyTitle,
      message: message,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tint = isError ? colors.error : colors.primary;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(24),
        child: Semantics(
          liveRegion: isError,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: tint.withValues(alpha: 0.12),
                child: Icon(icon, size: 34, color: tint),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
