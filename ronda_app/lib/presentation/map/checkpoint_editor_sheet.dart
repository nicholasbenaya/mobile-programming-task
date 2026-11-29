import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

/// Admin modal sheet to create a new checkpoint at a tapped map coordinate or edit an existing one.
class CheckpointEditorSheet extends ConsumerStatefulWidget {
  const CheckpointEditorSheet({
    super.key,
    required this.siteId,
    required this.initialLatitude,
    required this.initialLongitude,
    this.defaultRadiusMeters = 30,
    this.nextSortOrder = 0,
    this.existing,
  });

  final String siteId;
  final double initialLatitude;
  final double initialLongitude;
  final int defaultRadiusMeters;
  final int nextSortOrder;
  final Checkpoint? existing;

  @override
  ConsumerState<CheckpointEditorSheet> createState() =>
      _CheckpointEditorSheetState();
}

class _CheckpointEditorSheetState extends ConsumerState<CheckpointEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeController;
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _radiusController;
  late final TextEditingController _orderController;
  late final TextEditingController _targetTimeController;
  bool _isSubmitting = false;
  String? _errorMessage;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final cp = widget.existing;
    _codeController = TextEditingController(
      text: cp?.code ?? 'POS-${(widget.nextSortOrder + 1).toString().padLeft(2, '0')}',
    );
    _nameController = TextEditingController(text: cp?.name ?? '');
    _descController = TextEditingController(text: cp?.description ?? '');
    _radiusController = TextEditingController(
      text: (cp?.radiusMeters ?? widget.defaultRadiusMeters).toString(),
    );
    _orderController = TextEditingController(
      text: (cp?.sortOrder ?? widget.nextSortOrder).toString(),
    );
    _targetTimeController = TextEditingController(
      text: cp?.targetTimeLocal ?? '',
    );
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    _descController.dispose();
    _radiusController.dispose();
    _orderController.dispose();
    _targetTimeController.dispose();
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

    final code = _codeController.text.trim().toUpperCase();
    final name = _nameController.text.trim();
    final description = _descController.text.trim();
    final radius = int.parse(_radiusController.text.trim());
    final sortOrder = int.tryParse(_orderController.text.trim()) ?? 0;
    final targetTime = _targetTimeController.text.trim();

    try {
      final controller = ref.read(checkpointActionControllerProvider.notifier);
      final Checkpoint saved;
      if (_isEditing) {
        saved = await controller.updateCheckpoint(
          checkpointId: widget.existing!.id,
          code: code,
          name: name,
          description: description,
          latitude: widget.initialLatitude,
          longitude: widget.initialLongitude,
          radiusMeters: radius,
          sortOrder: sortOrder,
          targetTimeLocal: targetTime.isEmpty ? null : targetTime,
          clearTargetTimeLocal: targetTime.isEmpty,
        );
      } else {
        saved = await controller.createCheckpoint(
          siteId: widget.siteId,
          code: code,
          name: name,
          description: description,
          latitude: widget.initialLatitude,
          longitude: widget.initialLongitude,
          radiusMeters: radius,
          sortOrder: sortOrder,
          targetTimeLocal: targetTime.isEmpty ? null : targetTime,
        );
      }

      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(saved);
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
                      _isEditing ? 'Edit Pos Patroli' : 'Tambah Pos Patroli',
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
              const SizedBox(height: CivicTokens.spaceSm),
              ForensicStrip(
                entries: [
                  ForensicEntry(
                    label: 'Koordinat Pos',
                    value: ForensicStrip.formatCoordinates(
                      widget.initialLatitude,
                      widget.initialLongitude,
                    ),
                    icon: Icons.my_location_outlined,
                  ),
                ],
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
              const SizedBox(height: CivicTokens.spaceMd),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _codeController,
                      enabled: !_isSubmitting,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Kode Pos',
                        hintText: 'POS-01',
                      ),
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? 'Kode wajib diisi.'
                          : null,
                    ),
                  ),
                  const SizedBox(width: CivicTokens.spaceMd),
                  Expanded(
                    flex: 1,
                    child: TextFormField(
                      controller: _orderController,
                      enabled: !_isSubmitting,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Urutan'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              TextFormField(
                controller: _nameController,
                enabled: !_isSubmitting,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nama Pos Patroli',
                  hintText: 'Contoh: Pos Gerbang Utama',
                ),
                validator: (value) => (value ?? '').trim().length < 2
                    ? 'Nama pos minimal 2 karakter.'
                    : null,
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              TextFormField(
                controller: _descController,
                enabled: !_isSubmitting,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Keterangan Lokasi (Opsional)',
                  hintText: 'Patokan letak stiker QR di pos',
                ),
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _radiusController,
                      enabled: !_isSubmitting,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Radius (m)',
                        helperText: '10 sampai 200',
                      ),
                      validator: (value) {
                        final parsed = int.tryParse((value ?? '').trim());
                        if (parsed == null || parsed < 10 || parsed > 200) {
                          return '10 sampai 200 m';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: CivicTokens.spaceMd),
                  Expanded(
                    child: TextFormField(
                      controller: _targetTimeController,
                      enabled: !_isSubmitting,
                      decoration: const InputDecoration(
                        labelText: 'Target Jam',
                        hintText: '22:30',
                        helperText: 'Format HH:mm',
                      ),
                      validator: (value) {
                        final text = (value ?? '').trim();
                        if (text.isEmpty) {
                          return null;
                        }
                        final regex = RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$');
                        if (!regex.hasMatch(text)) {
                          return 'Gunakan HH:mm';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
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
                    : Text(_isEditing ? 'Simpan Perubahan' : 'Simpan Pos Baru'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
