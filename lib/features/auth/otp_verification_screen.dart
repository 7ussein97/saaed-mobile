import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/services/services.dart';
import '../../core/theme/app_colors.dart';

/// Phone verification via OTP.
///
/// Sends a code to [phoneNumber] on open (backend returns "1234" in dev), lets
/// the user enter it, verifies against the backend, and pops a [VerifyResult]
/// back to the caller. The caller decides whether to go to the dashboard
/// (registered) or to registration (new phone).
class OtpVerificationScreen extends StatefulWidget {
  final String phoneNumber;

  const OtpVerificationScreen({super.key, required this.phoneNumber});

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _codeController = TextEditingController();
  bool _isSending = false;
  bool _isVerifying = false;
  String? _devCode;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sendCode());
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _isSending = true;
      _error = null;
    });
    try {
      final code = await context.read<AuthService>().sendOtp(widget.phoneNumber);
      if (mounted) setState(() => _devCode = code);
    } catch (e) {
      // The exception message carries the backend's raw response body, so it is
      // for the log only — the user gets a localized line.
      debugPrint('Error sending OTP: $e');
      if (mounted) {
        setState(() => _error =
            e is ApiException ? l10n.error : l10n.noConnection);
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _verify() async {
    final l10n = AppLocalizations.of(context);
    final code = _codeController.text.trim();
    if (code.length < 4) {
      setState(() => _error = l10n.invalidCode);
      return;
    }
    setState(() {
      _isVerifying = true;
      _error = null;
    });
    try {
      final result =
          await context.read<AuthService>().verifyOtp(widget.phoneNumber, code);
      if (!mounted) return;
      if (!result.verified) {
        setState(() {
          _error = l10n.invalidCode;
          _isVerifying = false;
        });
        return;
      }
      Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = l10n.invalidCode;
          _isVerifying = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.sms, color: Colors.white, size: 36),
              ),
              const SizedBox(height: 24),
              Text(
                l10n.verifyPhone,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                '${l10n.otpSentTo} ${widget.phoneNumber}',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 32),

              // Dev hint (development only)
              if (_devCode != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.info.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline,
                          color: AppColors.info, size: 18),
                      const SizedBox(width: 8),
                      Text(l10n.devCodeHint,
                          style: const TextStyle(color: AppColors.info)),
                    ],
                  ),
                ),

              // Code field
              TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 4,
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 16,
                ),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  counterText: '',
                  hintText: '••••',
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onSubmitted: (_) => _verify(),
              ),

              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AppColors.error)),
              ],

              const SizedBox(height: 24),

              SizedBox(
                height: 56,
                child: ElevatedButton(
                  onPressed: _isVerifying ? null : _verify,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _isVerifying
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2),
                        )
                      : Text(l10n.verify,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),

              const SizedBox(height: 16),
              Center(
                child: TextButton(
                  onPressed: _isSending ? null : _sendCode,
                  child: Text(_isSending ? l10n.sendingCode : l10n.resendCode),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
