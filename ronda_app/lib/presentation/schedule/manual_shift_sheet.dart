import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/services/shift_collision_rules.dart';
import 'package:ronda_app/presentation/shared/controlled_dropdown_field.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Borderless V3 Admin bottom sheet to assign a single patrol shift manually with collision guard.
class ManualShiftSheet extends ConsumerStatefulWidget {
  const ManualShiftSheet({
    super.key,
    required this.siteId,
    required this.initialDate,
    this.existingSchedules = const <PatrolSchedule>[],
  });

  final String siteId;
  final DateTime initialDate;
  final List<PatrolSchedule> existingSchedules;

  @override
  ConsumerState<ManualShiftSheet> createState() => _ManualShiftSheetState();
}

class _ManualShiftSheetState extends ConsumerState<ManualShiftSheet> {
  final _formKey = GlobalKey<FormState>();
  final _shiftNameCtrl = TextEditingController(text: 'Shift Malam');
  final _startCtrl = TextEditingController(text: '22:00');
  final _endCtrl = TextEditingController(text: '06:00');
  late DateTime _shiftDate;
  String? _selectedOfficerId;
  String? _selectedTemplateId;
  bool _isOvernight = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _shiftDate = DateTime(widget.initialDate.year, widget.initialDate.month, widget.initialDate.day);
  }

  @override
  void dispose() {
    _shiftNameCtrl.dispose();
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  void _applyTemplate(ShiftTemplate? template) => setState(() {
    _selectedTemplateId = template?.id;
    if (template != null) {
      _shiftNameCtrl.text = template.name;
      _startCtrl.text = ShiftTemplate.formatHhMm(template.startTime);
      _endCtrl.text = ShiftTemplate.formatHhMm(template.endTime);
      _isOvernight = template.isOvernight;
    }
  });

  Future<void> _confirmDeactivateTemplate(ShiftTemplate tpl) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Template Shift?'),
        content: Text('Template "${tpl.name} (${tpl.timeRangeLabel})" akan dihapus dari pilihan shift baru.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Hapus Template')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      await ref.read(scheduleActionControllerProvider.notifier).deactivateShiftTemplate(siteId: widget.siteId, templateId: tpl.id);
      if (mounted) setState(() => _selectedTemplateId = null);
    } catch (error) {
      if (mounted) setState(() => _errorMessage = AppFailure.fromException(error).message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  DateTime? _parseWibInstant(DateTime date, String hhmm) {
    final parts = hhmm.trim().split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;
    return DateTime.utc(date.year, date.month, date.day, h, m).subtract(const Duration(hours: 7));
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _shiftDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      helpText: 'Pilih Tanggal Shift',
    );
    if (picked != null && mounted) setState(() => _shiftDate = picked);
  }

  Future<void> _submit(
    String? effectiveOfficerId,
    String? effectiveTemplateId,
  ) async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (effectiveOfficerId == null) {
      setState(() => _errorMessage = 'Pilih petugas patroli terlebih dahulu.');
      return;
    }
    final startsAt = _parseWibInstant(_shiftDate, _startCtrl.text);
    final rawEnd = _parseWibInstant(_shiftDate, _endCtrl.text);
    if (startsAt == null || rawEnd == null) {
      setState(() => _errorMessage = 'Gunakan format jam HH:mm yang valid.');
      return;
    }
    final endsAt = (_isOvernight || !rawEnd.isAfter(startsAt))
        ? rawEnd.add(const Duration(days: 1))
        : rawEnd;

    if (ShiftCollisionRules.hasOfficerCollision(
      siteId: widget.siteId,
      officerId: effectiveOfficerId,
      startsAt: startsAt,
      endsAt: endsAt,
      existingSchedules: widget.existingSchedules,
    )) {
      setState(() => _errorMessage = 'Petugas terpilih sudah memiliki jadwal bentrok pada rentang jam tersebut.');
      return;
    }

    var didPop = false;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final created = await ref.read(scheduleActionControllerProvider.notifier).assignManualShift(
        siteId: widget.siteId,
        officerId: effectiveOfficerId,
        templateId: effectiveTemplateId,
        shiftName: _shiftNameCtrl.text.trim(),
        shiftDate: _shiftDate,
        startsAt: startsAt,
        endsAt: endsAt,
      );
      if (mounted) {
        didPop = true;
        Navigator.of(context).pop(created);
      }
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
    final members = ref.watch(siteMembersProvider(widget.siteId)).asData?.value ?? const <SiteMemberDetail>[];
    final staff = members.where((m) => m.membership.isActive && m.membership.role.isStaff).toList(growable: false);
    final templates = (ref.watch(siteShiftTemplatesProvider(widget.siteId)).asData?.value ?? const <ShiftTemplate>[])
        .where((t) => t.isActive)
        .toList(growable: false);

    final String? effectiveOfficerId =
        staff.any((m) => m.profile.id == _selectedOfficerId)
        ? _selectedOfficerId
        : (staff.isNotEmpty ? staff.first.profile.id : null);
    final String? effectiveTemplateId =
        templates.any((t) => t.id == _selectedTemplateId)
        ? _selectedTemplateId
        : null;
    final ShiftTemplate? selectedTemplate = effectiveTemplateId == null
        ? null
        : templates.cast<ShiftTemplate?>().firstWhere(
            (t) => t?.id == effectiveTemplateId,
            orElse: () => null,
          );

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
              Text('Tambah Shift Manual', style: textTheme.titleLarge),
              if (_errorMessage != null) ...[
                const SizedBox(height: CivicTokens.spaceMd),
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
              ControlledDropdownField<String>(
                value: effectiveOfficerId,
                enabled: !_isSubmitting,
                decoration: const InputDecoration(labelText: 'Petugas Patroli'),
                items: [
                  for (final m in staff)
                    DropdownMenuItem<String>(value: m.profile.id, child: Text(m.profile.fullName, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _selectedOfficerId = v),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              OutlinedButton.icon(
                onPressed: _isSubmitting ? null : _pickDate,
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text('Tanggal: ${formatIndonesianDate(_shiftDate)}'),
              ),
              if (templates.isNotEmpty) ...[
                const SizedBox(height: CivicTokens.spaceSm),
                Row(
                  children: [
                    Expanded(
                      child: ControlledDropdownField<String?>(
                        value: effectiveTemplateId,
                        enabled: !_isSubmitting,
                        decoration: const InputDecoration(labelText: 'Template Shift (Opsional)'),
                        items: [
                          const DropdownMenuItem<String?>(value: null, child: Text('Kustom')),
                          for (final tpl in templates)
                            DropdownMenuItem<String?>(
                              value: tpl.id,
                              child: Text('${tpl.name} (${tpl.timeRangeLabel})', overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (id) => _applyTemplate(id == null ? null : templates.firstWhere((t) => t.id == id)),
                      ),
                    ),
                    if (selectedTemplate != null) ...[
                      const SizedBox(width: CivicTokens.spaceXs),
                      IconButton(
                        tooltip: 'Hapus Template Shift',
                        onPressed: _isSubmitting ? null : () => _confirmDeactivateTemplate(selectedTemplate),
                        icon: Icon(Icons.delete_outline_rounded, color: tokens.statusEmergencyText),
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: CivicTokens.spaceSm),
              TextFormField(
                controller: _shiftNameCtrl,
                enabled: !_isSubmitting,
                decoration: const InputDecoration(labelText: 'Nama Shift'),
                validator: (v) => (v ?? '').trim().length < 2 ? 'Nama shift minimal 2 karakter.' : null,
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _startCtrl,
                      enabled: !_isSubmitting,
                      decoration: const InputDecoration(labelText: 'Mulai (HH:mm)'),
                    ),
                  ),
                  const SizedBox(width: CivicTokens.spaceSm),
                  Expanded(
                    child: TextFormField(
                      controller: _endCtrl,
                      enabled: !_isSubmitting,
                      decoration: const InputDecoration(labelText: 'Selesai (HH:mm)'),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Lintas Malam (berakhir keesokan hari)'),
                value: _isOvernight,
                onChanged: _isSubmitting ? null : (v) => setState(() => _isOvernight = v),
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              FilledButton.icon(
                onPressed: _isSubmitting ? null : () => _submit(effectiveOfficerId, effectiveTemplateId),
                icon: const Icon(Icons.event_available_outlined),
                label: Text(_isSubmitting ? 'Menyimpan...' : 'Simpan Jadwal Shift'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
