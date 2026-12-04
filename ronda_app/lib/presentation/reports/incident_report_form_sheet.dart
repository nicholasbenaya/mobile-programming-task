import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';

typedef ReportPhotoPicker = Future<String?> Function(ImageSource source);

/// V3 bottom sheet form for creating a non-SOS Laporan Lingkungan with
/// 5+1 categories, optional anonymous toggle, photo evidence, and map pin.
class IncidentReportFormSheet extends ConsumerStatefulWidget {
  const IncidentReportFormSheet({
    super.key,
    required this.site,
    this.photoPicker,
  });

  final Site site;
  final ReportPhotoPicker? photoPicker;

  @override
  ConsumerState<IncidentReportFormSheet> createState() =>
      _IncidentReportFormSheetState();
}

class _IncidentReportFormSheetState
    extends ConsumerState<IncidentReportFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  IncidentCategory _category = IncidentCategory.utilitas;
  bool _isAnonymous = false;
  String? _localPhotoPath;
  late LatLng _pinLocation;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final reading = ref.read(liveLocationProvider).asData?.value;
    _pinLocation = reading != null
        ? LatLng(reading.latitude, reading.longitude)
        : LatLng(widget.site.centerLat, widget.site.centerLng);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final path = widget.photoPicker != null
          ? await widget.photoPicker!(source)
          : (await ImagePicker().pickImage(source: source, imageQuality: 80))
                ?.path;
      if (path != null && mounted) {
        setState(() {
          _localPhotoPath = path;
          _errorMessage = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = AppFailure.fromException(error).message);
      }
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_localPhotoPath == null || _localPhotoPath!.trim().isEmpty) {
      setState(
        () => _errorMessage = 'Lampirkan foto bukti kondisi terlebih dahulu.',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final created = await ref
          .read(reportActionControllerProvider.notifier)
          .submitIncidentReport(
            siteId: widget.site.id,
            category: _category,
            title: _titleCtrl.text.trim(),
            description: _descriptionCtrl.text.trim(),
            localPhotoPath: _localPhotoPath!,
            latitude: _pinLocation.latitude,
            longitude: _pinLocation.longitude,
            isAnonymous: _isAnonymous,
          );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = AppFailure.fromException(error).message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final enableTiles = ref.watch(mapNetworkTilesEnabledProvider);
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
              Text('Buat Laporan Lingkungan', style: textTheme.titleLarge),
              if (!isOnline) ...[
                const SizedBox(height: CivicTokens.spaceSm),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.statusFlaggedTint,
                    borderRadius: BorderRadius.circular(
                      CivicTokens.radiusControl,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(CivicTokens.spaceSm),
                    child: Text(
                      'Mode offline aktif: laporan akan disimpan ke antrean dan dikirim otomatis saat jaringan kembali.',
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.statusFlagged,
                      ),
                    ),
                  ),
                ),
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: CivicTokens.spaceSm),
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
              DropdownButtonFormField<IncidentCategory>(
                initialValue: _category,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Kategori Laporan',
                ),
                items: [
                  for (final cat in v3IncidentCategories)
                    DropdownMenuItem(
                      value: cat,
                      child: Row(
                        children: [
                          Icon(cat.icon, size: 16, color: tokens.inkSecondary),
                          const SizedBox(width: CivicTokens.spaceSm),
                          Expanded(
                            child: Text(
                              cat.labelId,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                onChanged: _isSubmitting
                    ? null
                    : (v) => setState(() => _category = v ?? _category),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              TextFormField(
                controller: _titleCtrl,
                enabled: !_isSubmitting,
                decoration: const InputDecoration(
                  labelText: 'Judul Laporan',
                  hintText: 'Contoh: Lampu PJU Blok B2 padam',
                ),
                validator: (v) => (v ?? '').trim().length < 3
                    ? 'Judul laporan minimal 3 karakter.'
                    : null,
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              TextFormField(
                controller: _descriptionCtrl,
                enabled: !_isSubmitting,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Deskripsi Kondisi',
                  hintText: 'Jelaskan patokan lokasi dan kondisi saat ini',
                ),
                validator: (v) => (v ?? '').trim().length < 5
                    ? 'Deskripsi kondisi minimal 5 karakter.'
                    : null,
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              Material(
                color: tokens.surfaceSubtle,
                borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                clipBehavior: Clip.antiAlias,
                child: SwitchListTile(
                  value: _isAnonymous,
                  onChanged: _isSubmitting
                      ? null
                      : (value) => setState(() => _isAnonymous = value),
                  title: const Text('Sembunyikan Nama Saya'),
                  subtitle: Text(
                    'Warga lain melihat laporan sebagai Warga (Anonim), namun pengurus dan petugas tetap dapat melihat identitas untuk verifikasi.',
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.inkSecondary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSubmitting
                          ? null
                          : () => _pickPhoto(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: const Text('Ambil Foto'),
                    ),
                  ),
                  const SizedBox(width: CivicTokens.spaceSm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSubmitting
                          ? null
                          : () => _pickPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('Pilih Galeri'),
                    ),
                  ),
                ],
              ),
              if (_localPhotoPath != null) ...[
                const SizedBox(height: CivicTokens.spaceXs),
                Text(
                  'Foto bukti siap dikirim.',
                  style: textTheme.bodySmall?.copyWith(
                    color: tokens.statusVerified,
                  ),
                ),
              ],
              const SizedBox(height: CivicTokens.spaceMd),
              Text(
                'Ketuk peta untuk menyesuaikan titik lokasi (${ForensicStrip.formatCoordinates(_pinLocation.latitude, _pinLocation.longitude)})',
                style: textTheme.labelSmall?.copyWith(
                  color: tokens.inkSecondary,
                ),
              ),
              const SizedBox(height: CivicTokens.spaceXs),
              ClipRRect(
                borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                child: SizedBox(
                  height: 148,
                  child: ColoredBox(
                    color: tokens.surfaceSubtle,
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: _pinLocation,
                        initialZoom: 16,
                        onTap: (_, point) =>
                            setState(() => _pinLocation = point),
                      ),
                      children: [
                        if (enableTiles)
                          TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'id.rondadigital.ronda_app',
                          ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: _pinLocation,
                              width: 36,
                              height: 36,
                              child: Icon(
                                Icons.location_pin,
                                color: tokens.accentOperational,
                                size: 34,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: CivicTokens.spaceXl),
              FilledButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: const Icon(Icons.send_outlined),
                label: Text(
                  _isSubmitting ? 'Mengirim Laporan...' : 'Kirim Laporan',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
