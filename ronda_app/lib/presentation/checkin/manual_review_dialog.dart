import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/audit_providers.dart';

/// Mandatory audit-note dialog/sheet for Admin manual check-in override (min 5 chars).
class ManualReviewDialog extends ConsumerStatefulWidget {
  const ManualReviewDialog({
    super.key,
    required this.siteId,
    required this.checkinId,
    required this.decision,
    required this.checkpointLabel,
  });

  final String siteId;
  final String checkinId;
  final ManualReviewStatus decision;
  final String checkpointLabel;

  @override
  ConsumerState<ManualReviewDialog> createState() => _ManualReviewDialogState();
}

class _ManualReviewDialogState extends ConsumerState<ManualReviewDialog> {
  final _formKey = GlobalKey<FormState>();
  final _noteController = TextEditingController();
  bool _isSubmitting = false;
  String? _errorMessage;

  bool get _isApprove => widget.decision == ManualReviewStatus.manualApproved;

  @override
  void dispose() {
    _noteController.dispose();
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

    try {
      final updated = await ref
          .read(manualAuditControllerProvider.notifier)
          .submitReview(
            siteId: widget.siteId,
            checkinId: widget.checkinId,
            decision: widget.decision,
            reviewNote: _noteController.text,
          );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(updated);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorMessage = AppFailure.fromException(error).message;
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      title: Text(
        _isApprove ? 'Setujui Manual (Override)' : 'Tolak Manual Check-In',
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: StatusBadge(
                  status: _isApprove
                      ? OperationalStatus.manualApproved
                      : OperationalStatus.manualRejected,
                  compact: true,
                ),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              Text(
                _isApprove
                    ? 'Keputusan ini akan menyetujui check-in ${widget.checkpointLabel} dan dicatat permanen pada log audit.'
                    : 'Keputusan ini akan menolak check-in ${widget.checkpointLabel} dan dicatat permanen pada log audit.',
                style: textTheme.bodyMedium,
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
                    padding: const EdgeInsets.all(CivicTokens.spaceSm),
                    child: Text(
                      _errorMessage!,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.statusEmergencyText,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: CivicTokens.spaceMd),
              TextFormField(
                controller: _noteController,
                enabled: !_isSubmitting,
                maxLines: 3,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Catatan Audit (Wajib)',
                  hintText:
                      'Contoh: Foto jelas menunjukkan Pos 2, GPS meleset karena hujan deras',
                  helperText: 'Minimal 5 karakter',
                ),
                validator: (value) {
                  if ((value ?? '').trim().length < 5) {
                    return 'Catatan audit minimal 5 karakter.';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: _isApprove
              ? null
              : FilledButton.styleFrom(
                  backgroundColor: tokens.statusEmergency,
                  foregroundColor: tokens.onStatusEmergency,
                ),
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: tokens.onBrandPrimary,
                  ),
                )
              : Text(_isApprove ? 'Konfirmasi Setujui' : 'Konfirmasi Tolak'),
        ),
      ],
    );
  }
}
