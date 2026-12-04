import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../application/room_controller.dart';

/// Join Room screen supporting manual 6-character code entry and on-demand
/// QR code scanning with explicit camera permission rationale.
class JoinRoomScreen extends ConsumerStatefulWidget {
  const JoinRoomScreen({super.key});

  @override
  ConsumerState<JoinRoomScreen> createState() => _JoinRoomScreenState();
}

class _JoinRoomScreenState extends ConsumerState<JoinRoomScreen> {
  final TextEditingController _codeController = TextEditingController();
  String? _localError;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _joinWithCode(String rawCode) async {
    final l10n = AppLocalizations.of(context);
    final code = rawCode.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(code)) {
      setState(() => _localError = l10n.joinRoomCodeInvalid);
      return;
    }
    setState(() => _localError = null);
    final roomId =
        await ref.read(roomControllerProvider.notifier).joinRoom(code);
    if (roomId != null && mounted) {
      context.go(AppRoutes.lobby(roomId));
    }
  }

  Future<void> _promptQrScanner() async {
    final l10n = AppLocalizations.of(context);
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.joinRoomCameraRationaleTitle),
        content: Text(l10n.joinRoomCameraRationaleBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.joinRoomCameraGrant),
          ),
        ],
      ),
    );

    if (approved != true || !mounted) {
      return;
    }

    final scanned = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => const _QrScannerSheet(),
    );

    if (scanned != null && mounted) {
      final parsed = _extractCode(scanned);
      _codeController.text = parsed;
      await _joinWithCode(parsed);
    }
  }

  String _extractCode(String rawPayload) {
    final trimmed = rawPayload.trim().toUpperCase();
    final match = RegExp(r'([A-Z2-9]{6})$').firstMatch(trimmed);
    return match?.group(1) ?? trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final roomState = ref.watch(roomControllerProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.joinRoomTitle)),
      body: ResponsiveBody(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _codeController,
                maxLength: AppConstants.roomCodeLength,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                onSubmitted: _joinWithCode,
                onChanged: (_) {
                  if (_localError != null) {
                    setState(() => _localError = null);
                  }
                  ref.read(roomControllerProvider.notifier).clearError();
                },
                decoration: InputDecoration(
                  labelText: l10n.joinRoomCodeLabel,
                  hintText: l10n.joinRoomCodeHint,
                  prefixIcon: const Icon(Icons.vpn_key_outlined),
                  errorText: _localError ??
                      roomState.failure?.localizedMessage(l10n),
                ),
              ),
              const SizedBox(height: 16),
              if (roomState.isBusy)
                AppLoadingView(message: l10n.commonLoading)
              else ...[
                FilledButton.icon(
                  onPressed: () => _joinWithCode(_codeController.text),
                  icon: const Icon(Icons.login_rounded),
                  label: Text(l10n.joinRoomButton),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _promptQrScanner,
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: Text(l10n.joinRoomScanQr),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _QrScannerSheet extends StatefulWidget {
  const _QrScannerSheet();

  @override
  State<_QrScannerSheet> createState() => _QrScannerSheetState();
}

class _QrScannerSheetState extends State<_QrScannerSheet> {
  final MobileScannerController _controller = MobileScannerController();
  bool _handled = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: 420,
      child: Column(
        children: [
          AppBar(
            title: Text(l10n.joinRoomScanQr),
            automaticallyImplyLeading: false,
            actions: [
              IconButton(
                tooltip: l10n.commonClose,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          Expanded(
            child: MobileScanner(
              controller: _controller,
              errorBuilder: (ctx, error, child) => Padding(
                padding: const EdgeInsetsDirectional.all(24),
                child: Center(
                  child: Text(
                    l10n.joinRoomCameraDenied,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              onDetect: (capture) {
                if (_handled) {
                  return;
                }
                final raw = capture.barcodes.isEmpty
                    ? null
                    : capture.barcodes.first.rawValue;
                if (raw != null && raw.isNotEmpty) {
                  _handled = true;
                  Navigator.of(context).pop(raw);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
