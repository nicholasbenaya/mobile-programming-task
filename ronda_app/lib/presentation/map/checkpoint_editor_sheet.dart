import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

/// V3 Hybrid Pos CRUD modal sheet (map tap OR "Pakai Lokasi Saya", zero fixed target scan hour).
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
  late double _latitude;
  late double _longitude;
  bool _isSubmitting = false;
  bool _isFetchingLocation = false;
  String? _errorMessage;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final cp = widget.existing;
    _latitude = widget.initialLatitude;
    _longitude = widget.initialLongitude;
    _codeController = TextEditingController(
      text:
          cp?.code ??
          'POS-${(widget.nextSortOrder + 1).toString().padLeft(2, '0')}',
    );
    _nameController = TextEditingController(text: cp?.name ?? '');
    _descController = TextEditingController(text: cp?.description ?? '');
    _radiusController = TextEditingController(
      text: (cp?.radiusMeters ?? widget.defaultRadiusMeters).toString(),
    );
    _orderController = TextEditingController(
      text: (cp?.sortOrder ?? widget.nextSortOrder).toString(),
    );
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    _descController.dispose();
    _radiusController.dispose();
    _orderController.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    setState(() {
      _isFetchingLocation = true;
      _errorMessage = null;
    });
    try {
      final cached = ref.read(liveLocationProvider).asData?.value;
      final reading =
          cached ?? await ref.read(locationServiceProvider).getCurrentReading();
      if (!mounted) return;
      setState(() {
        _latitude = reading.latitude;
        _longitude = reading.longitude;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = AppFailure.fromException(error).message);
    } finally {
      if (mounted) setState(() => _isFetchingLocation = false);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final code = _codeController.text.trim().toUpperCase();
    final name = _nameController.text.trim();
    final description = _descController.text.trim();
    final radius = int.parse(_radiusController.text.trim());
    final sortOrder = int.tryParse(_orderController.text.trim()) ?? 0;

    try {
      final controller = ref.read(checkpointActionControllerProvider.notifier);
      final Checkpoint saved;
      if (_isEditing) {
        saved = await controller.updateCheckpoint(
          checkpointId: widget.existing!.id,
          code: code,
          name: name,
          description: description,
          latitude: _latitude,
          longitude: _longitude,
          radiusMeters: radius,
          sortOrder: sortOrder,
          clearTargetTimeLocal: true,
        );
      } else {
        saved = await controller.createCheckpoint(
          siteId: widget.siteId,
          code: code,
          name: name,
          description: description,
          latitude: _latitude,
          longitude: _longitude,
          radiusMeters: radius,
          sortOrder: sortOrder,
        );
      }
      if (mounted) Navigator.of(context).pop(saved);
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = AppFailure.fromException(error).message);
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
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
              Material(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceMd),
                  child: Row(
                    children: [
                      Icon(
                        Icons.my_location_outlined,
                        size: 18,
                        color: tokens.inkSecondary,
                      ),
                      const SizedBox(width: CivicTokens.spaceSm),
                      Expanded(
                        child: Text(
                          '${_latitude.toStringAsFixed(5)}, ${_longitude.toStringAsFixed(5)}',
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.inkSecondary,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: (_isSubmitting || _isFetchingLocation)
                            ? null
                            : _useCurrentLocation,
                        icon: const Icon(Icons.gps_fixed_rounded, size: 16),
                        label: const Text('Pakai Lokasi Saya'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: CivicTokens.spaceXs),
              Text(
                'Seluruh pos mengikuti jadwal ronde kolektif wilayah (2 jam normal, 1 jam rawan).',
                style: textTheme.bodySmall?.copyWith(
                  color: tokens.inkSecondary,
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: CivicTokens.spaceMd),
                Material(
                  color: tokens.statusEmergencyTint,
                  borderRadius: BorderRadius.circular(
                    CivicTokens.radiusControl,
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
                      validator: (v) =>
                          (v ?? '').trim().isEmpty ? 'Kode wajib diisi.' : null,
                    ),
                  ),
                  const SizedBox(width: CivicTokens.spaceMd),
                  Expanded(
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
                validator: (v) => (v ?? '').trim().length < 2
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
              TextFormField(
                controller: _radiusController,
                enabled: !_isSubmitting,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Radius Jangkauan Pos (m)',
                  helperText: '10 sampai 200 meter',
                ),
                validator: (v) {
                  final parsed = int.tryParse((v ?? '').trim());
                  if (parsed == null || parsed < 10 || parsed > 200) {
                    return '10 sampai 200 m';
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
                    : Text(_isEditing ? 'Simpan Perubahan' : 'Simpan Pos Baru'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
