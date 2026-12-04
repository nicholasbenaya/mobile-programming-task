import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

typedef HandoverPhotoPicker = Future<String?> Function();

/// Borderless V3 sheet to compose a 15-30m end-of-shift Buku Mutasi Regu note.
class HandoverComposerSheet extends ConsumerStatefulWidget {
  const HandoverComposerSheet({
    super.key,
    required this.siteId,
    this.fromScheduleId,
    this.photoPicker,
  });

  final String siteId;
  final String? fromScheduleId;
  final HandoverPhotoPicker? photoPicker;

  @override
  ConsumerState<HandoverComposerSheet> createState() => _HandoverComposerSheetState();
}

class _HandoverComposerSheetState extends ConsumerState<HandoverComposerSheet> {
  final _formKey = GlobalKey<FormState>();
  final _summaryCtrl = TextEditingController();
  final _assetCtrl = TextEditingController();
  String? _localPhotoPath;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _summaryCtrl.dispose();
    _assetCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final path = widget.photoPicker != null
          ? await widget.photoPicker!()
          : (await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 80))?.path;
      if (path != null && mounted) setState(() => _localPhotoPath = path);
    } catch (error) {
      if (mounted) setState(() => _errorMessage = AppFailure.fromException(error).message);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final created = await ref.read(scheduleActionControllerProvider.notifier).submitHandover(
        siteId: widget.siteId,
        fromScheduleId: widget.fromScheduleId,
        summary: _summaryCtrl.text.trim(),
        assetStatus: _assetCtrl.text.trim(),
        localPhotoPath: _localPhotoPath,
      );
      if (mounted) Navigator.of(context).pop(created);
    } catch (error) {
      if (mounted) setState(() => _errorMessage = AppFailure.fromException(error).message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final isOnline = ref.watch(isOnlineProvider).asData?.value ?? true;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        MediaQuery.viewInsetsOf(context).bottom + CivicTokens.spaceSection,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Tulis Buku Mutasi Regu', style: textTheme.titleLarge),
              const SizedBox(height: CivicTokens.spaceXs),
              Text(
                'Disarankan diisi 15 - 30 menit menjelang pergantian shift agar regu berikutnya langsung siap bertugas.',
                style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
              ),
              if (!isOnline) ...[
                const SizedBox(height: CivicTokens.spaceSm),
                Material(
                  color: tokens.statusFlaggedTint,
                  borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                  child: Padding(
                    padding: const EdgeInsets.all(CivicTokens.spaceSm),
                    child: Text(
                      'Tanpa sinyal: catatan disimpan di perangkat dan dikirim otomatis saat jaringan kembali.',
                      style: textTheme.bodySmall?.copyWith(color: tokens.statusFlagged),
                    ),
                  ),
                ),
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: CivicTokens.spaceSm),
                Material(
                  color: tokens.statusEmergencyTint,
                  borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                  child: Padding(
                    padding: const EdgeInsets.all(CivicTokens.spaceSm),
                    child: Text(_errorMessage!, style: textTheme.bodySmall?.copyWith(color: tokens.statusEmergencyText)),
                  ),
                ),
              ],
              const SizedBox(height: CivicTokens.spaceMd),
              TextFormField(
                controller: _summaryCtrl,
                enabled: !_isSubmitting,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Ringkasan Kondisi Shift (Wajib)',
                  hintText: 'Contoh: Seluruh gerbang terkunci, lampu Pos 3 sempat padam pukul 02.00',
                ),
                validator: (v) => (v ?? '').trim().length < 5 ? 'Ringkasan mutasi minimal 5 karakter.' : null,
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              TextFormField(
                controller: _assetCtrl,
                enabled: !_isSubmitting,
                decoration: const InputDecoration(
                  labelText: 'Status Aset & Kunci (Opsional)',
                  hintText: 'Contoh: 2 HT, 1 senter, kunci gerbang lengkap',
                ),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSubmitting ? null : _pickPhoto,
                      icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                      label: Text(_localPhotoPath == null ? 'Lampirkan Foto Kondisi Pos' : 'Foto Terlampir (Ganti)'),
                    ),
                  ),
                  if (_localPhotoPath != null)
                    IconButton(
                      tooltip: 'Hapus lampiran foto',
                      onPressed: _isSubmitting ? null : () => setState(() => _localPhotoPath = null),
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
              const SizedBox(height: CivicTokens.spaceXl),
              FilledButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: const Icon(Icons.send_outlined),
                label: Text(_isSubmitting ? 'Menyimpan...' : 'Simpan & Serahkan Tugas'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
