import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/presentation/reports/incident_report_form_sheet.dart';
import 'package:ronda_app/providers/report_providers.dart';

typedef TriagePhotoResult = ({String path, Uint8List? bytes});
typedef TriagePhotoPicker =
    Future<TriagePhotoResult?> Function(ImageSource source);

/// V3 Admin/Officer bottom sheet to triage a Laporan Lingkungan with resolution photo support.
class IncidentTriageSheet extends ConsumerStatefulWidget {
  const IncidentTriageSheet({
    super.key,
    required this.report,
    this.photoPicker,
    this.triagePhotoPicker,
  });

  final IncidentReport report;
  final ReportPhotoPicker? photoPicker;
  final TriagePhotoPicker? triagePhotoPicker;

  @override
  ConsumerState<IncidentTriageSheet> createState() =>
      _IncidentTriageSheetState();
}

class _IncidentTriageSheetState extends ConsumerState<IncidentTriageSheet> {
  final _noteCtrl = TextEditingController();
  late IncidentStatus _selectedStatus;
  Uint8List? _pickedPhotoBytes;
  String? _pickedPhotoPath;
  bool _isSubmitting = false;
  String? _errorMessage;

  static const List<IncidentStatus> _triageStatuses = <IncidentStatus>[
    IncidentStatus.inProgress,
    IncidentStatus.resolved,
    IncidentStatus.rejected,
  ];

  bool get _hasExistingServerPhoto =>
      (widget.report.resolutionPhotoPath?.trim().isNotEmpty ?? false);

  bool get _hasPickedPhoto =>
      (_pickedPhotoBytes != null && _pickedPhotoBytes!.isNotEmpty) ||
      (_pickedPhotoPath != null && _pickedPhotoPath!.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.report.status == IncidentStatus.open
        ? IncidentStatus.inProgress
        : widget.report.status;
    _noteCtrl.text = widget.report.resolutionNote ?? '';
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      Uint8List? bytes;
      String? path;
      if (widget.triagePhotoPicker != null) {
        final result = await widget.triagePhotoPicker!(source);
        if (result == null) return;
        path = result.path;
        bytes = result.bytes;
      } else if (widget.photoPicker != null) {
        path = await widget.photoPicker!(source);
        if (path == null || path.trim().isEmpty) return;
        final file = File(path);
        if (file.existsSync()) {
          bytes = await file.readAsBytes();
        }
      } else {
        final picked = await ImagePicker().pickImage(
          source: source,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 78,
        );
        if (picked == null) return;
        path = picked.path;
        bytes = await picked.readAsBytes();
      }
      if (!mounted) return;
      setState(() {
        _pickedPhotoPath = path;
        _pickedPhotoBytes = bytes;
        _errorMessage = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = AppFailure.fromException(error).message);
      }
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final trimmed = _noteCtrl.text.trim();
    if ((_selectedStatus == IncidentStatus.resolved || _selectedStatus == IncidentStatus.rejected) && trimmed.length < 5) {
      setState(() => _errorMessage = 'Tuliskan catatan tindak lanjut minimal 5 karakter untuk status ini.');
      return;
    }
    if (_selectedStatus == IncidentStatus.resolved && !_hasPickedPhoto && !_hasExistingServerPhoto) {
      setState(() => _errorMessage = 'Lampirkan foto bukti penyelesaian terlebih dahulu untuk status Selesai.');
      return;
    }

    var didPop = false;
    setState(() { _isSubmitting = true; _errorMessage = null; });
    try {
      final updated = await ref.read(reportActionControllerProvider.notifier).updateReportStatus(
        reportId: widget.report.id,
        siteId: widget.report.siteId,
        status: _selectedStatus,
        resolutionNote: trimmed.isEmpty ? null : trimmed,
        resolutionPhotoBytes: _pickedPhotoBytes,
        localResolutionPhotoPath: _pickedPhotoPath,
      );
      if (mounted) { didPop = true; Navigator.of(context).pop(updated); }
    } catch (error) {
      if (mounted) setState(() => _errorMessage = AppFailure.fromException(error).message);
    } finally {
      if (mounted && !didPop) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final photoRequired =
        _selectedStatus == IncidentStatus.resolved && !_hasExistingServerPhoto;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        MediaQuery.viewInsetsOf(context).bottom + CivicTokens.spaceSection,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Tindak Lanjut Laporan', style: textTheme.titleLarge),
            const SizedBox(height: CivicTokens.spaceXs),
            Text(
              widget.report.title,
              style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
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
            Wrap(
              spacing: CivicTokens.spaceSm,
              runSpacing: CivicTokens.spaceSm,
              children: [
                for (final status in _triageStatuses)
                  ChoiceChip(
                    avatar: Icon(status.icon, size: 16),
                    label: Text(status.labelId),
                    selected: _selectedStatus == status,
                    onSelected: _isSubmitting
                        ? null
                        : (_) => setState(() {
                            _selectedStatus = status;
                            _errorMessage = null;
                          }),
                  ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            TextField(
              controller: _noteCtrl,
              enabled: !_isSubmitting,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Catatan Penanganan',
                hintText:
                    'Contoh: Petugas telah memeriksa dan mengganti lampu PJU',
              ),
            ),
            if (_selectedStatus != IncidentStatus.rejected) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              Text(
                photoRequired
                    ? 'Foto Bukti Penyelesaian (Wajib)'
                    : 'Foto Bukti Penanganan (Opsional)',
                style: textTheme.titleSmall,
              ),
              if (_hasExistingServerPhoto && !_hasPickedPhoto) ...[
                const SizedBox(height: CivicTokens.spaceXs),
                Text(
                  'Foto bukti penyelesaian sebelumnya sudah tersimpan. Pilih foto baru jika ingin mengganti.',
                  style: textTheme.bodySmall?.copyWith(
                    color: tokens.statusVerified,
                  ),
                ),
              ],
              const SizedBox(height: CivicTokens.spaceSm),
              if (_hasPickedPhoto) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                  child: _pickedPhotoBytes != null
                      ? AspectRatio(aspectRatio: 16 / 9, child: Image.memory(_pickedPhotoBytes!, fit: BoxFit.cover))
                      : DecoratedBox(
                          decoration: BoxDecoration(color: tokens.statusVerifiedTint),
                          child: Padding(
                            padding: const EdgeInsets.all(CivicTokens.spaceMd),
                            child: Row(
                              children: [
                                Icon(Icons.check_circle_outline, color: tokens.statusVerified, size: 20),
                                const SizedBox(width: CivicTokens.spaceSm),
                                Expanded(child: Text('Foto bukti penyelesaian siap diunggah.', style: textTheme.bodySmall?.copyWith(color: tokens.statusVerified, fontWeight: FontWeight.w600))),
                              ],
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: CivicTokens.spaceSm),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isSubmitting ? null : () => _pickPhoto(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text('Ganti Foto'),
                      ),
                    ),
                    const SizedBox(width: CivicTokens.spaceSm),
                    OutlinedButton.icon(
                      onPressed: _isSubmitting ? null : () => setState(() { _pickedPhotoBytes = null; _pickedPhotoPath = null; }),
                      icon: Icon(Icons.delete_outline_rounded, size: 18, color: tokens.statusEmergencyText),
                      label: Text('Hapus Foto', style: TextStyle(color: tokens.statusEmergencyText)),
                    ),
                  ],
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isSubmitting ? null : () => _pickPhoto(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text('Ambil Foto'),
                      ),
                    ),
                    const SizedBox(width: CivicTokens.spaceSm),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isSubmitting ? null : () => _pickPhoto(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text('Pilih Galeri'),
                      ),
                    ),
                  ],
                ),
            ],
            const SizedBox(height: CivicTokens.spaceXl),
            FilledButton.icon(
              onPressed: _isSubmitting ? null : _submit,
              icon: const Icon(Icons.save_outlined),
              label: Text(
                _isSubmitting ? 'Menyimpan...' : 'Simpan Tindak Lanjut',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
