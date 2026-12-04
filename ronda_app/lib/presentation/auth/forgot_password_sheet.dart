import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';

/// Borderless V3 bottom sheet sending a standard password reset email via `sendPasswordResetEmail`.
class ForgotPasswordSheet extends ConsumerStatefulWidget {
  const ForgotPasswordSheet({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  ConsumerState<ForgotPasswordSheet> createState() =>
      _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends ConsumerState<ForgotPasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  bool _isSubmitting = false;
  bool _isSent = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final ok = await ref
        .read(authActionControllerProvider.notifier)
        .sendPasswordResetEmail(email: _emailController.text);

    if (!mounted) return;
    if (ok) {
      setState(() {
        _isSubmitting = false;
        _isSent = true;
      });
      return;
    }

    final error = ref.read(authActionControllerProvider).asError?.error;
    final failure = error != null
        ? AppFailure.fromException(error)
        : const AuthFailure(
            message: 'Gagal mengirim tautan atur ulang kata sandi.',
          );
    setState(() {
      _isSubmitting = false;
      _errorMessage = failure.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceSection + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Atur Ulang Kata Sandi',
                      style: textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: CivicTokens.spaceXs),
              Text(
                'Masukkan email terdaftar Anda untuk menerima tautan pembuatan kata sandi baru.',
                style: textTheme.bodyMedium?.copyWith(
                  color: tokens.inkSecondary,
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: CivicTokens.spaceMd),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.statusEmergencyTint,
                    borderRadius: BorderRadius.circular(
                      CivicTokens.radiusControl,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(CivicTokens.spaceMd),
                    child: Text(
                      _errorMessage!,
                      style: textTheme.bodyMedium?.copyWith(
                        color: tokens.statusEmergencyText,
                      ),
                    ),
                  ),
                ),
              ],
              if (_isSent) ...[
                const SizedBox(height: CivicTokens.spaceLg),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.statusVerifiedTint,
                    borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(CivicTokens.spaceLg),
                    child: Text(
                      'Tautan atur ulang kata sandi telah dikirim ke ${_emailController.text.trim()}. Periksa kotak masuk atau folder spam Anda.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: tokens.statusVerified,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: CivicTokens.spaceLg),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Tutup'),
                ),
              ] else ...[
                const SizedBox(height: CivicTokens.spaceLg),
                TextFormField(
                  controller: _emailController,
                  enabled: !_isSubmitting,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(
                    labelText: 'Email Terdaftar',
                    hintText: 'nama@email.com',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                  validator: (value) {
                    final text = (value ?? '').trim();
                    if (text.isEmpty ||
                        !text.contains('@') ||
                        !text.contains('.')) {
                      return 'Masukkan alamat email yang valid.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: CivicTokens.spaceXl),
                FilledButton(
                  onPressed: _isSubmitting ? null : _submit,
                  child: _isSubmitting
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: tokens.onBrandPrimary,
                          ),
                        )
                      : const Text('Kirim Tautan Atur Ulang'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
