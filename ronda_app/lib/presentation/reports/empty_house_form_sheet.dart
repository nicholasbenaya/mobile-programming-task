import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// V3 Resident bottom sheet for requesting a confidential Titip Rumah Kosong watch
/// that enters pengurus approval before becoming a temporary patrol priority.
class EmptyHouseFormSheet extends ConsumerStatefulWidget {
  const EmptyHouseFormSheet({super.key, required this.activeMembership});

  final SiteMembershipWithSite activeMembership;

  @override
  ConsumerState<EmptyHouseFormSheet> createState() =>
      _EmptyHouseFormSheetState();
}

class _EmptyHouseFormSheetState extends ConsumerState<EmptyHouseFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _houseLabelCtrl;
  final _contactCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  late DateTime _startDate;
  late DateTime _endDate;
  late LatLng _pinLocation;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _houseLabelCtrl = TextEditingController(
      text: widget.activeMembership.membership.unitAddress,
    );
    final now = DateTime.now();
    _startDate = DateTime(now.year, now.month, now.day);
    _endDate = _startDate.add(const Duration(days: 3));
    final reading = ref.read(liveLocationProvider).asData?.value;
    _pinLocation = reading != null
        ? LatLng(reading.latitude, reading.longitude)
        : LatLng(
            widget.activeMembership.site.centerLat,
            widget.activeMembership.site.centerLng,
          );
  }

  @override
  void dispose() {
    _houseLabelCtrl.dispose();
    _contactCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
      helpText: 'Rentang Tanggal Rumah Kosong',
    );
    if (picked != null && mounted) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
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
      final created = await ref
          .read(reportActionControllerProvider.notifier)
          .createEmptyHouseWatch(
            siteId: widget.activeMembership.site.id,
            houseLabel: _houseLabelCtrl.text.trim(),
            latitude: _pinLocation.latitude,
            longitude: _pinLocation.longitude,
            startDate: _startDate,
            endDate: _endDate,
            emergencyContact: _contactCtrl.text.trim(),
            notes: _notesCtrl.text.trim(),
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
              Text('Ajukan Titip Rumah Kosong', style: textTheme.titleLarge),
              const SizedBox(height: CivicTokens.spaceSm),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.surfaceSubtle,
                  borderRadius: BorderRadius.circular(
                    CivicTokens.radiusControl,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceMd),
                  child: Text(
                    'Data rumah kosong bersifat rahasia dan hanya terlihat oleh Anda, pengurus, serta petugas jaga. Setelah disetujui pengurus, rumah Anda menjadi prioritas patroli sementara.',
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.inkSecondary,
                    ),
                  ),
                ),
              ),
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
              TextFormField(
                controller: _houseLabelCtrl,
                enabled: !_isSubmitting,
                decoration: const InputDecoration(
                  labelText: 'Alamat Rumah / Blok',
                  hintText: 'Contoh: Blok C4 No. 12',
                ),
                validator: (v) => (v ?? '').trim().length < 2
                    ? 'Isi alamat rumah minimal 2 karakter.'
                    : null,
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              OutlinedButton.icon(
                onPressed: _isSubmitting ? null : _pickDateRange,
                icon: const Icon(Icons.date_range_outlined, size: 18),
                label: Text(
                  '${formatIndonesianDate(_startDate)} - ${formatIndonesianDate(_endDate)}',
                ),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              TextFormField(
                controller: _contactCtrl,
                enabled: !_isSubmitting,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Kontak Darurat (WhatsApp / Telepon)',
                  hintText: 'Contoh: 081234567890',
                ),
                validator: (v) => (v ?? '').trim().length < 6
                    ? 'Masukkan nomor kontak darurat yang valid.'
                    : null,
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              TextFormField(
                controller: _notesCtrl,
                enabled: !_isSubmitting,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Catatan untuk Petugas Patroli (Opsional)',
                  hintText:
                      'Contoh: Lampu teras menyala otomatis pukul 18.00',
                ),
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              Text(
                'Titik lokasi rumah (${ForensicStrip.formatCoordinates(_pinLocation.latitude, _pinLocation.longitude)})',
                style: textTheme.labelSmall?.copyWith(
                  color: tokens.inkSecondary,
                ),
              ),
              const SizedBox(height: CivicTokens.spaceXs),
              ClipRRect(
                borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                child: SizedBox(
                  height: 140,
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
                                Icons.home_work_outlined,
                                color: tokens.statusFlagged,
                                size: 32,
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
                icon: const Icon(Icons.shield_outlined),
                label: Text(
                  _isSubmitting
                      ? 'Mengirim Pengajuan...'
                      : 'Kirim Pengajuan Titip Rumah',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
