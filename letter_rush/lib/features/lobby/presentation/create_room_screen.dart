import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../application/room_controller.dart';
import '../domain/room_models.dart';

/// Host configuration screen for creating a new private Letter Rush room.
class CreateRoomScreen extends ConsumerStatefulWidget {
  const CreateRoomScreen({super.key});

  @override
  ConsumerState<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends ConsumerState<CreateRoomScreen> {
  GameLanguage _gameLanguage = GameLanguage.en;
  int _rounds = AppConstants.defaultRounds;
  bool _includeHardLetters = false;

  Future<void> _create() async {
    final roomId =
        await ref.read(roomControllerProvider.notifier).createRoom(
              gameLanguage: _gameLanguage,
              totalRounds: _rounds,
              includeHardLetters: _includeHardLetters,
            );
    if (roomId != null && mounted) {
      context.go(AppRoutes.lobby(roomId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final roomState = ref.watch(roomControllerProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.createRoomTitle)),
      body: ResponsiveBody(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.createRoomGameLanguage,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              SegmentedButton<GameLanguage>(
                segments: [
                  ButtonSegment(
                    value: GameLanguage.en,
                    label: Text(l10n.createRoomLangEnglish),
                    icon: const Icon(Icons.abc_rounded),
                  ),
                  ButtonSegment(
                    value: GameLanguage.ar,
                    label: Text(l10n.createRoomLangArabic),
                    icon: const Icon(Icons.language_rounded),
                  ),
                ],
                selected: {_gameLanguage},
                onSelectionChanged: roomState.isBusy
                    ? null
                    : (values) {
                        setState(() => _gameLanguage = values.first);
                      },
              ),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsetsDirectional.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.createRoomRoundsLabel(_rounds),
                        style: theme.textTheme.titleMedium,
                      ),
                      Slider(
                        value: _rounds.toDouble(),
                        min: AppConstants.minRounds.toDouble(),
                        max: AppConstants.maxRounds.toDouble(),
                        divisions: AppConstants.maxRounds - AppConstants.minRounds,
                        label: _rounds.toString(),
                        onChanged: roomState.isBusy
                            ? null
                            : (v) => setState(() => _rounds = v.round()),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                value: _includeHardLetters,
                onChanged: roomState.isBusy
                    ? null
                    : (v) => setState(() => _includeHardLetters = v),
                title: Text(l10n.createRoomHardLettersTitle),
                subtitle: Text(
                  _gameLanguage == GameLanguage.en
                      ? l10n.createRoomHardLettersEn
                      : l10n.createRoomHardLettersAr,
                ),
              ),
              if (roomState.failure != null) ...[
                const SizedBox(height: 12),
                Card(
                  color: theme.colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(12),
                    child: SelectableText(
                      roomState.failure!.localizedMessage(l10n),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              if (roomState.isBusy)
                AppLoadingView(message: l10n.commonLoading)
              else
                FilledButton.icon(
                  onPressed: _create,
                  icon: const Icon(Icons.meeting_room_outlined),
                  label: Text(l10n.createRoomButton),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
