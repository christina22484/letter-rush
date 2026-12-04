import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/utils/feedback_service.dart';
import '../../../core/widgets/state_views.dart';
import '../../lobby/application/room_controller.dart';
import '../../lobby/domain/room_models.dart';
import '../application/game_controller.dart';
import '../domain/game_models.dart';

/// Active Round screen: synchronized 3-2-1 countdown, big round letter reveal,
/// live "X players finished" indicator, and keyboard-safe 4-category form.
class GameScreen extends ConsumerStatefulWidget {
  const GameScreen({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen> {
  final TextEditingController _countryCtrl = TextEditingController();
  final TextEditingController _animalCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _objectCtrl = TextEditingController();

  Timer? _tickTimer;
  int _countdownRemaining = AppConstants.countdownSeconds;
  int? _lastRoundNumber;
  bool _flushedCurrentRound = false;
  bool _playedRevealFeedback = false;

  @override
  void initState() {
    super.initState();
    _tickTimer = Timer.periodic(
      const Duration(milliseconds: 200),
      (_) => _updateCountdown(),
    );
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _countryCtrl.dispose();
    _animalCtrl.dispose();
    _nameCtrl.dispose();
    _objectCtrl.dispose();
    super.dispose();
  }

  void _resetForRound(int roundNumber) {
    if (_lastRoundNumber == roundNumber) {
      return;
    }
    _lastRoundNumber = roundNumber;
    _flushedCurrentRound = false;
    _playedRevealFeedback = false;
    _countryCtrl.clear();
    _animalCtrl.clear();
    _nameCtrl.clear();
    _objectCtrl.clear();
  }

  void _updateCountdown() {
    final room = ref.read(roomStreamProvider(widget.roomId)).valueOrNull;
    if (room == null || room.currentRound <= 0) {
      return;
    }
    final round = ref
        .read(
          roundStreamProvider((
            roomId: widget.roomId,
            roundNumber: room.currentRound,
          )),
        )
        .valueOrNull;
    if (round == null) {
      return;
    }

    final offsetMs = ref.read(serverClockOffsetMsProvider);
    final serverNowMs = DateTime.now().millisecondsSinceEpoch + offsetMs;
    final remainingMs =
        round.countdownEndAt.millisecondsSinceEpoch - serverNowMs;
    final nextSec =
        remainingMs <= 0 ? 0 : ((remainingMs + 999) ~/ 1000).clamp(0, 3);

    if (nextSec != _countdownRemaining && mounted) {
      setState(() => _countdownRemaining = nextSec);
      if (nextSec > 0) {
        unawaited(ref.read(feedbackServiceProvider).playSfx(GameSfx.countdownTick));
      }
    }

    if (nextSec == 0 && !_playedRevealFeedback) {
      _playedRevealFeedback = true;
      unawaited(ref.read(feedbackServiceProvider).triggerImpact());
      unawaited(ref.read(feedbackServiceProvider).playSfx(GameSfx.roundReveal));
    }

    // Flush answers automatically if another player locked the round
    if (round.isLocked && !_flushedCurrentRound) {
      _flushedCurrentRound = true;
      unawaited(
        ref.read(gameControllerProvider.notifier).flushCurrentAnswers(
              roomId: widget.roomId,
              roundNumber: round.roundNumber,
              country: _countryCtrl.text,
              animal: _animalCtrl.text,
              name: _nameCtrl.text,
              object: _objectCtrl.text,
            ),
      );
    }
  }

  String? _localizedFieldError(
    ClientFieldError? error,
    String letter,
    AppLocalizations l10n,
  ) {
    if (error == null) {
      return null;
    }
    return switch (error) {
      ClientFieldError.empty => l10n.gameValidationEmpty,
      ClientFieldError.tooShort => l10n.gameValidationTooShort,
      ClientFieldError.wrongLetter => l10n.gameValidationWrongLetter(letter),
      ClientFieldError.invalidCountry => l10n.gameValidationCountry,
      ClientFieldError.profanity => l10n.gameValidationProfanity,
    };
  }

  Future<void> _onFinishPressed(GameRoom room, GameRound round) async {
    await ref.read(gameControllerProvider.notifier).submitFinish(
          roomId: room.id,
          roundNumber: round.roundNumber,
          roundLetter: round.letter,
          language: room.gameLanguage,
          country: _countryCtrl.text,
          animal: _animalCtrl.text,
          name: _nameCtrl.text,
          object: _objectCtrl.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final roomAsync = ref.watch(roomStreamProvider(widget.roomId));
    final gameAction = ref.watch(gameControllerProvider);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: roomAsync.maybeWhen(
          data: (room) => room == null
              ? Text(l10n.appName)
              : Text(l10n.gameRoundHeader(room.currentRound, room.totalRounds)),
          orElse: () => Text(l10n.appName),
        ),
        leading: IconButton(
          tooltip: l10n.commonLeave,
          onPressed: () =>
              ref.read(roomControllerProvider.notifier).leaveRoom(widget.roomId),
          icon: const Icon(Icons.exit_to_app_rounded),
        ),
      ),
      body: ResponsiveBody(
        maxWidth: 840,
        child: roomAsync.when(
          loading: () => AppLoadingView(message: l10n.commonLoading),
          error: (_, __) => AppStatusStateView.error(context),
          data: (room) {
            if (room == null || room.currentRound <= 0) {
              return AppLoadingView(message: l10n.commonLoading);
            }
            _resetForRound(room.currentRound);

            final roundAsync = ref.watch(
              roundStreamProvider((
                roomId: room.id,
                roundNumber: room.currentRound,
              )),
            );

            return roundAsync.when(
              loading: () => AppLoadingView(message: l10n.commonLoading),
              error: (_, __) => AppStatusStateView.error(context),
              data: (round) {
                if (round == null) {
                  return AppLoadingView(message: l10n.commonLoading);
                }

                // 3-2-1 Synchronized Countdown Gate
                if (_countdownRemaining > 0 && !round.isLocked) {
                  return _CountdownOverlay(
                    seconds: _countdownRemaining,
                    readyLabel: l10n.gameCountdownReady,
                  );
                }

                final inputsLocked = round.isLocked || gameAction.isSubmitting;

                final letterDirection = room.gameLanguage == GameLanguage.ar
                    ? TextDirection.rtl
                    : TextDirection.ltr;

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final useTwoCol = windowSizeClassForWidth(
                          constraints.maxWidth,
                        ) !=
                        WindowSizeClass.compact;

                    final fields = [
                      _CategoryField(
                        label: l10n.gameCategoryCountry,
                        hint: l10n.gameAnswerHint(round.letter),
                        icon: Icons.public_rounded,
                        controller: _countryCtrl,
                        enabled: !inputsLocked,
                        textDirection: letterDirection,
                        textInputAction: TextInputAction.next,
                        errorText: _localizedFieldError(
                          gameAction.fieldErrors[CategoryKey.country],
                          round.letter,
                          l10n,
                        ),
                        onChanged: () => ref
                            .read(gameControllerProvider.notifier)
                            .clearFieldError(CategoryKey.country),
                      ),
                      _CategoryField(
                        label: l10n.gameCategoryAnimal,
                        hint: l10n.gameAnswerHint(round.letter),
                        icon: Icons.pets_rounded,
                        controller: _animalCtrl,
                        enabled: !inputsLocked,
                        textDirection: letterDirection,
                        textInputAction: TextInputAction.next,
                        errorText: _localizedFieldError(
                          gameAction.fieldErrors[CategoryKey.animal],
                          round.letter,
                          l10n,
                        ),
                        onChanged: () => ref
                            .read(gameControllerProvider.notifier)
                            .clearFieldError(CategoryKey.animal),
                      ),
                      _CategoryField(
                        label: l10n.gameCategoryName,
                        hint: l10n.gameAnswerHint(round.letter),
                        icon: Icons.badge_outlined,
                        controller: _nameCtrl,
                        enabled: !inputsLocked,
                        textDirection: letterDirection,
                        textInputAction: TextInputAction.next,
                        errorText: _localizedFieldError(
                          gameAction.fieldErrors[CategoryKey.name],
                          round.letter,
                          l10n,
                        ),
                        onChanged: () => ref
                            .read(gameControllerProvider.notifier)
                            .clearFieldError(CategoryKey.name),
                      ),
                      _CategoryField(
                        label: l10n.gameCategoryObject,
                        hint: l10n.gameAnswerHint(round.letter),
                        icon: Icons.chair_outlined,
                        controller: _objectCtrl,
                        enabled: !inputsLocked,
                        textDirection: letterDirection,
                        textInputAction: TextInputAction.done,
                        errorText: _localizedFieldError(
                          gameAction.fieldErrors[CategoryKey.object],
                          round.letter,
                          l10n,
                        ),
                        onChanged: () => ref
                            .read(gameControllerProvider.notifier)
                            .clearFieldError(CategoryKey.object),
                        onSubmitted: () => _onFinishPressed(room, round),
                      ),
                    ];

                    return SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (round.isLocked) ...[
                            Card(
                              color: colors.secondaryContainer,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.all(14),
                                child: Row(
                                  children: [
                                    Icon(Icons.lock_clock_rounded,
                                        color: colors.onSecondaryContainer),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        l10n.gameLockedBanner,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          color: colors.onSecondaryContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          Card(
                            color: colors.primaryContainer,
                            child: Padding(
                              padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: 20,
                                vertical: 16,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          l10n.gameLetterLabel,
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                            color: colors.onPrimaryContainer,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.flag_outlined,
                                              size: 18,
                                              color: colors.onPrimaryContainer,
                                            ),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                l10n.gamePlayersFinished(
                                                  round.finishedCount,
                                                ),
                                                style: theme
                                                    .textTheme.bodyMedium
                                                    ?.copyWith(
                                                  color:
                                                      colors.onPrimaryContainer,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Semantics(
                                    label:
                                        '${l10n.gameLetterLabel} ${round.letter}',
                                    child: Container(
                                      width: 72,
                                      height: 72,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: colors.primary,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        round.letter,
                                        style: theme.textTheme.displayMedium
                                            ?.copyWith(
                                          color: colors.onPrimary,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (useTwoCol) ...[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: fields[0]),
                                const SizedBox(width: 14),
                                Expanded(child: fields[1]),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: fields[2]),
                                const SizedBox(width: 14),
                                Expanded(child: fields[3]),
                              ],
                            ),
                          ] else ...[
                            for (int i = 0; i < fields.length; i++) ...[
                              fields[i],
                              if (i < fields.length - 1)
                                const SizedBox(height: 12),
                            ],
                          ],
                          if (gameAction.failure != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              gameAction.failure!.localizedMessage(l10n),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.error,
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: inputsLocked
                                ? null
                                : () => _onFinishPressed(room, round),
                            icon: gameAction.isSubmitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.done_all_rounded),
                            label: Text(l10n.gameFinishButton),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _CountdownOverlay extends StatelessWidget {
  const _CountdownOverlay({
    required this.seconds,
    required this.readyLabel,
  });

  final int seconds;
  final String readyLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Semantics(
        liveRegion: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(readyLabel, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 20),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Container(
                key: ValueKey<int>(seconds),
                width: 120,
                height: 120,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  seconds.toString(),
                  style: theme.textTheme.displayLarge?.copyWith(
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryField extends StatelessWidget {
  const _CategoryField({
    required this.label,
    required this.hint,
    required this.icon,
    required this.controller,
    required this.enabled,
    required this.textDirection,
    required this.textInputAction,
    this.errorText,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final String hint;
  final IconData icon;
  final TextEditingController controller;
  final bool enabled;
  final TextDirection textDirection;
  final TextInputAction textInputAction;
  final String? errorText;
  final VoidCallback? onChanged;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: textDirection,
      child: TextField(
        controller: controller,
        enabled: enabled,
        maxLength: AppConstants.maxAnswerLength,
        textInputAction: textInputAction,
        onChanged: (_) => onChanged?.call(),
        onSubmitted: (_) => onSubmitted?.call(),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon),
          counterText: '',
          errorText: errorText,
        ),
      ),
    );
  }
}
