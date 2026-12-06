import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';

typedef SosPickedPhoto = ({String path, Uint8List? bytes});
typedef SosPhotoPicker = Future<SosPickedPhoto?> Function(ImageSource source);
typedef SosResolveResult = ({
  String resolutionNote,
  String? localPhotoPath,
  Uint8List? resolutionPhotoBytes,
});

/// Dialog for Staff to enter an SOS resolution summary and attach an optional evidence photo.
class SosResolveDialog extends StatefulWidget {
  const SosResolveDialog({super.key, this.photoPicker});

  final SosPhotoPicker? photoPicker;

  @override
  State<SosResolveDialog> createState() => _SosResolveDialogState();
}

class _SosResolveDialogState extends State<SosResolveDialog> {
  final _noteController = TextEditingController();
  SosPickedPhoto? _pickedPhoto;
  String? _noteError;
  String? _photoError;
  bool _isPicking = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    setState(() {
      _isPicking = true;
      _photoError = null;
    });
    try {
      final picked = widget.photoPicker != null
          ? await widget.photoPicker!(source)
          : await _pickWithDevicePicker(source);
      if (!mounted) return;
      if (picked != null && picked.path.trim().isNotEmpty) {
        setState(() => _pickedPhoto = picked);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _photoError = AppFailure.fromException(error).message);
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  Future<SosPickedPhoto?> _pickWithDevicePicker(ImageSource source) async {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 78,
    );
    if (file == null) return null;
    Uint8List? bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      bytes = null;
    }
    return (path: file.path, bytes: bytes);
  }

  void _submit() {
    final note = _noteController.text.trim();
    if (note.length < 5) {
      setState(() => _noteError = 'Catatan minimal 5 karakter.');
      return;
    }
    Navigator.of(context).pop<SosResolveResult>((
      resolutionNote: note,
      localPhotoPath: _pickedPhoto?.path,
      resolutionPhotoBytes: _pickedPhoto?.bytes,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final photo = _pickedPhoto;
    final bytes = photo?.bytes;

    return AlertDialog(
      title: const Text('Selesaikan Penanganan SOS'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _noteController,
                maxLines: 3,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Ringkasan penanganan di lapangan',
                  errorText: _noteError,
                ),
                onChanged: (_) {
                  if (_noteError != null) setState(() => _noteError = null);
                },
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              Text(
                'Foto Bukti Penyelesaian (Opsional)',
                style: textTheme.labelLarge,
              ),
              const SizedBox(height: CivicTokens.spaceXs),
              if (photo == null)
                Wrap(
                  spacing: CivicTokens.spaceSm,
                  runSpacing: CivicTokens.spaceXs,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _isPicking
                          ? null
                          : () => _pickPhoto(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: const Text('Ambil Foto'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _isPicking
                          ? null
                          : () => _pickPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('Pilih Galeri'),
                    ),
                  ],
                )
              else ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(
                    CivicTokens.radiusControl,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: tokens.surfaceSubtle),
                    child: bytes != null && bytes.isNotEmpty
                        ? Image.memory(
                            bytes,
                            height: 140,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          )
                        : Padding(
                            padding: const EdgeInsets.all(CivicTokens.spaceMd),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.check_circle_outline,
                                  color: tokens.statusVerified,
                                  size: 20,
                                ),
                                const SizedBox(width: CivicTokens.spaceSm),
                                Expanded(
                                  child: Text(
                                    'Foto bukti siap diunggah.',
                                    style: textTheme.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: CivicTokens.spaceXs),
                Wrap(
                  spacing: CivicTokens.spaceSm,
                  children: [
                    TextButton.icon(
                      onPressed: _isPicking
                          ? null
                          : () => _pickPhoto(ImageSource.camera),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Ganti Foto'),
                    ),
                    TextButton.icon(
                      onPressed: _isPicking
                          ? null
                          : () => setState(() => _pickedPhoto = null),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: tokens.statusEmergencyText,
                      ),
                      label: Text(
                        'Hapus Foto',
                        style: TextStyle(color: tokens.statusEmergencyText),
                      ),
                    ),
                  ],
                ),
              ],
              if (_photoError != null) ...[
                const SizedBox(height: CivicTokens.spaceXs),
                Text(
                  _photoError!,
                  style: textTheme.bodySmall?.copyWith(
                    color: tokens.statusEmergencyText,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _isPicking ? null : _submit,
          child: const Text('Tandai Selesai'),
        ),
      ],
    );
  }
}

/// Simple text-note confirmation dialog for SOS false-alarm cancellation.
class SosNotePromptDialog extends StatefulWidget {
  const SosNotePromptDialog({
    super.key,
    required this.title,
    required this.label,
    required this.confirmLabel,
  });

  final String title;
  final String label;
  final String confirmLabel;

  @override
  State<SosNotePromptDialog> createState() => _SosNotePromptDialogState();
}

class _SosNotePromptDialogState extends State<SosNotePromptDialog> {
  final _ctrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        maxLines: 3,
        autofocus: true,
        decoration: InputDecoration(
          labelText: widget.label,
          errorText: _errorText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (_ctrl.text.trim().length < 5) {
              setState(() => _errorText = 'Catatan minimal 5 karakter.');
              return;
            }
            Navigator.of(context).pop(_ctrl.text.trim());
          },
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
