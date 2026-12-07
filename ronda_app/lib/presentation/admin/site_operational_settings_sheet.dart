import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/auth/site_settings_form_card.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';

/// Opens the technical operational site settings modal sheet for Admin Wilayah.
Future<bool?> showSiteOperationalSettingsSheet(
  BuildContext context, {
  required SiteMembershipWithSite activeMembership,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(CivicTokens.radiusSheet),
      ),
    ),
    builder: (_) =>
        SiteOperationalSettingsSheet(activeMembership: activeMembership),
  );
}

/// Modal Bottom Sheet housing site identity, geofence, SOS SLA, and round cadence settings.
class SiteOperationalSettingsSheet extends ConsumerStatefulWidget {
  const SiteOperationalSettingsSheet({
    super.key,
    required this.activeMembership,
  });

  final SiteMembershipWithSite activeMembership;

  @override
  ConsumerState<SiteOperationalSettingsSheet> createState() =>
      _SiteOperationalSettingsSheetState();
}

class _SiteOperationalSettingsSheetState
    extends ConsumerState<SiteOperationalSettingsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _addressController;
  late final TextEditingController _geofenceController;
  late final TextEditingController _sosSlaController;
  late final TextEditingController _normalRoundController;
  late final TextEditingController _peakRoundController;
  late SiteType _siteType;
  late bool _requireJoinApproval;
  late int _peakStartHour;
  late int _peakEndHour;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final site = widget.activeMembership.site;
    _nameController = TextEditingController(text: site.name);
    _addressController = TextEditingController(text: site.addressSummary);
    _geofenceController = TextEditingController(
      text: site.defaultGeofenceMeters.toString(),
    );
    _sosSlaController = TextEditingController(
      text: site.sosEscalationMinutes.toString(),
    );
    _normalRoundController = TextEditingController(
      text: site.normalRoundMinutes.toString(),
    );
    _peakRoundController = TextEditingController(
      text: site.peakRoundMinutes.toString(),
    );
    _siteType = site.siteType;
    _requireJoinApproval = site.requireJoinApproval;
    _peakStartHour = site.peakNightStartHour;
    _peakEndHour = site.peakNightEndHour;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _geofenceController.dispose();
    _sosSlaController.dispose();
    _normalRoundController.dispose();
    _peakRoundController.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    try {
      await ref
          .read(mySitesProvider.notifier)
          .updateSiteSettings(
            siteId: widget.activeMembership.site.id,
            name: _nameController.text.trim(),
            siteType: _siteType,
            addressSummary: _addressController.text.trim(),
            requireJoinApproval: _requireJoinApproval,
            defaultGeofenceMeters: int.parse(_geofenceController.text.trim()),
            sosEscalationMinutes: int.parse(_sosSlaController.text.trim()),
            normalRoundMinutes: int.parse(_normalRoundController.text.trim()),
            peakNightStartHour: _peakStartHour,
            peakNightEndHour: _peakEndHour,
            peakRoundMinutes: int.parse(_peakRoundController.text.trim()),
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppFailure.fromException(error).message)),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _formatHour(int hour) => '${hour.toString().padLeft(2, '0')}:00';

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceMd,
        CivicTokens.spaceLg,
        CivicTokens.spaceSection + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pengaturan Operasional Wilayah',
                    style: textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: _isSaving
                      ? null
                      : () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Text(
              'Atur radius geofence pos, target eskalasi SOS, serta durasi ronde normal dan jam rawan.',
              style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _peakStartHour,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Mulai Jam Rawan',
                    ),
                    items: List<DropdownMenuItem<int>>.generate(
                      24,
                      (hour) => DropdownMenuItem<int>(
                        value: hour,
                        child: Text(_formatHour(hour)),
                      ),
                    ),
                    onChanged: _isSaving
                        ? null
                        : (v) {
                            if (v != null) setState(() => _peakStartHour = v);
                          },
                  ),
                ),
                const SizedBox(width: CivicTokens.spaceMd),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _peakEndHour,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Akhir Jam Rawan',
                    ),
                    items: List<DropdownMenuItem<int>>.generate(
                      24,
                      (hour) => DropdownMenuItem<int>(
                        value: hour,
                        child: Text(_formatHour(hour)),
                      ),
                    ),
                    onChanged: _isSaving
                        ? null
                        : (v) {
                            if (v != null) setState(() => _peakEndHour = v);
                          },
                  ),
                ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            SiteSettingsFormCard(
              formKey: _formKey,
              nameController: _nameController,
              addressController: _addressController,
              geofenceController: _geofenceController,
              sosSlaController: _sosSlaController,
              normalRoundController: _normalRoundController,
              peakRoundController: _peakRoundController,
              siteType: _siteType,
              requireJoinApproval: _requireJoinApproval,
              isSaving: _isSaving,
              onSiteTypeChanged: (type) => setState(() => _siteType = type),
              onRequireApprovalChanged: (value) =>
                  setState(() => _requireJoinApproval = value),
              onSave: _saveSettings,
            ),
          ],
        ),
      ),
    );
  }
}
