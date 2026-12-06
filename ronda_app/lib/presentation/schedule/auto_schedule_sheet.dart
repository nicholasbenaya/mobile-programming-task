import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/shared/controlled_dropdown_field.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Borderless V3 Admin `Penyusun Jadwal Otomatis` sheet with multi-officer crew & collision guard.
class AutoScheduleSheet extends ConsumerStatefulWidget {
  const AutoScheduleSheet({super.key, required this.siteId, required this.initialDate});

  final String siteId;
  final DateTime initialDate;

  @override
  ConsumerState<AutoScheduleSheet> createState() => _AutoScheduleSheetState();
}

class _AutoScheduleSheetState extends ConsumerState<AutoScheduleSheet> {
  late DateTime _startDate;
  late DateTime _endDate;
  Set<String>? _customOfficerIds;
  Set<String>? _customTemplateIds;
  int? _userOfficersPerShift;
  int _workDays = 5;
  int _restDays = 1;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _startDate = DateTime(widget.initialDate.year, widget.initialDate.month, widget.initialDate.day);
    _endDate = _startDate.add(const Duration(days: 6));
  }

  Set<String> _toggled(Set<String> current, String id, bool selected) {
    final next = Set<String>.from(current);
    selected ? next.add(id) : next.remove(id);
    return next;
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context, firstDate: DateTime(2024), lastDate: DateTime(2030),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate), helpText: 'Rentang Tanggal Penyusun Jadwal',
    );
    if (picked != null && mounted) setState(() { _startDate = picked.start; _endDate = picked.end; });
  }

  Future<void> _seedStandard8hShifts(List<ShiftTemplate> existingTemplates) async {
    setState(() { _isSubmitting = true; _errorMessage = null; });
    const presets = <(String, String, String, bool)>[
      ('Shift Pagi', '06:00', '14:00', false),
      ('Shift Sore', '14:00', '22:00', false),
      ('Shift Malam', '22:00', '06:00', true),
    ];
    final seededIds = <String>{};
    try {
      for (final p in presets) {
        final match = existingTemplates.cast<ShiftTemplate?>().firstWhere(
          (t) =>
              t != null &&
              (t.name.trim().toLowerCase() == p.$1.toLowerCase() ||
                  (ShiftTemplate.formatHhMm(t.startTime) == p.$2 && ShiftTemplate.formatHhMm(t.endTime) == p.$3)),
          orElse: () => null,
        );
        if (match != null) {
          seededIds.add(match.id);
          continue;
        }
        final tpl = await ref.read(scheduleActionControllerProvider.notifier).saveShiftTemplate(
          siteId: widget.siteId, name: p.$1, startTime: p.$2, endTime: p.$3, isOvernight: p.$4,
        );
        seededIds.add(tpl.id);
      }
      if (mounted && _customTemplateIds != null) setState(() => _customTemplateIds = {..._customTemplateIds!, ...seededIds});
    } catch (error) {
      if (mounted) setState(() => _errorMessage = AppFailure.fromException(error).message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _confirmDeactivateTemplate(ShiftTemplate tpl) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Template Shift?'),
        content: Text('Template "${tpl.name} (${tpl.timeRangeLabel})" akan dihapus dari pilihan jadwal baru.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Hapus Template')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() { _isSubmitting = true; _errorMessage = null; });
    try {
      await ref.read(scheduleActionControllerProvider.notifier).deactivateShiftTemplate(siteId: widget.siteId, templateId: tpl.id);
      if (mounted && _customTemplateIds != null) setState(() => _customTemplateIds = Set<String>.from(_customTemplateIds!)..remove(tpl.id));
    } catch (error) {
      if (mounted) setState(() => _errorMessage = AppFailure.fromException(error).message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _addQuickTemplate() async {
    final created = await showDialog<ShiftTemplate>(
      context: context,
      builder: (_) => _QuickShiftTemplateDialog(siteId: widget.siteId, onError: (msg) { if (mounted) setState(() => _errorMessage = msg); }),
    );
    if (created != null && mounted && _customTemplateIds != null) setState(() => _customTemplateIds = {..._customTemplateIds!, created.id});
  }

  Future<void> _submit({
    required List<ShiftTemplate> allTemplates, required Set<String> effectiveOfficerIds,
    required Set<String> effectiveTemplateIds, required int effectiveOfficersPerShift,
  }) async {
    final chosen = allTemplates.where((t) => effectiveTemplateIds.contains(t.id)).toList(growable: false);
    if (effectiveOfficerIds.isEmpty) { setState(() => _errorMessage = 'Pilih minimal satu petugas patroli.'); return; }
    if (chosen.isEmpty) { setState(() => _errorMessage = 'Pilih minimal satu template shift aktif.'); return; }
    if (effectiveOfficerIds.length < effectiveOfficersPerShift) {
      setState(() => _errorMessage = 'Jumlah petugas terpilih minimal sama dengan Jumlah Petugas per Shift ($effectiveOfficersPerShift).');
      return;
    }
    var didPop = false;
    setState(() { _isSubmitting = true; _errorMessage = null; });
    try {
      final created = await ref.read(scheduleActionControllerProvider.notifier).generateAutoSchedule(
        siteId: widget.siteId,
        config: AutoScheduleConfig(
          startDate: _startDate, endDate: _endDate, officerIds: effectiveOfficerIds.toList(growable: false),
          templates: chosen, workDaysPerCycle: _workDays, restDaysPerCycle: _restDays, officersPerShift: effectiveOfficersPerShift,
        ),
      );
      if (mounted) { didPop = true; Navigator.of(context).pop(created.length); }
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
    final templates = (ref.watch(siteShiftTemplatesProvider(widget.siteId)).asData?.value ?? const <ShiftTemplate>[]).where((t) => t.isActive).toList(growable: false);

    final allStaffIds = <String>{for (final m in staff) m.profile.id};
    final effectiveOfficerIds = _customOfficerIds == null ? allStaffIds : _customOfficerIds!.intersection(allStaffIds);
    final allTemplateIds = <String>{for (final t in templates) t.id};
    final effectiveTemplateIds = _customTemplateIds == null ? allTemplateIds : _customTemplateIds!.intersection(allTemplateIds);
    final effectiveOfficersPerShift = _userOfficersPerShift ?? (staff.isEmpty ? 2 : (staff.length < 2 ? staff.length : 2));

    return Padding(
      padding: EdgeInsets.fromLTRB(CivicTokens.spaceLg, CivicTokens.spaceLg, CivicTokens.spaceLg, MediaQuery.viewInsetsOf(context).bottom + CivicTokens.spaceSection),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Penyusun Jadwal Otomatis', style: textTheme.titleLarge),
            const SizedBox(height: CivicTokens.spaceXs),
            Text('Susun rotasi regu bebas bentrok untuk pola 8 jam x 3 shift berkelanjutan.', style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary)),
            if (_errorMessage != null) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              Material(
                color: tokens.statusEmergencyTint,
                borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                child: Padding(padding: const EdgeInsets.all(CivicTokens.spaceSm), child: Text(_errorMessage!, style: textTheme.bodySmall?.copyWith(color: tokens.statusEmergencyText))),
              ),
            ],
            const SizedBox(height: CivicTokens.spaceMd),
            OutlinedButton.icon(onPressed: _isSubmitting ? null : _pickDateRange, icon: const Icon(Icons.date_range_outlined), label: Text('${formatIndonesianDate(_startDate)} - ${formatIndonesianDate(_endDate)}')),
            const SizedBox(height: CivicTokens.spaceMd),
            Row(
              children: [
                Expanded(child: Text('Template Shift (8 Jam x 3)', style: textTheme.titleMedium)),
                TextButton.icon(onPressed: _isSubmitting ? null : _addQuickTemplate, icon: const Icon(Icons.add, size: 18), label: const Text('Template Baru')),
              ],
            ),
            if (templates.isEmpty)
              OutlinedButton.icon(onPressed: _isSubmitting ? null : () => _seedStandard8hShifts(templates), icon: const Icon(Icons.schedule_outlined, size: 18), label: const Text('Muat 3 Shift Standar (06:00 / 14:00 / 22:00)'))
            else
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceSm,
                children: [
                  for (final tpl in templates)
                    InputChip(
                      label: Text('${tpl.name} (${tpl.timeRangeLabel})'),
                      selected: effectiveTemplateIds.contains(tpl.id),
                      onSelected: _isSubmitting ? null : (s) => setState(() => _customTemplateIds = _toggled(effectiveTemplateIds, tpl.id, s)),
                      deleteIcon: const Icon(Icons.close_rounded, size: 16),
                      deleteButtonTooltipMessage: 'Hapus Template',
                      onDeleted: _isSubmitting ? null : () => _confirmDeactivateTemplate(tpl),
                    ),
                ],
              ),
            const SizedBox(height: CivicTokens.spaceMd),
            Text('Petugas Terlibat (${effectiveOfficerIds.length})', style: textTheme.titleMedium),
            const SizedBox(height: CivicTokens.spaceSm),
            if (staff.isEmpty)
              Text('Belum ada petugas aktif pada wilayah ini.', style: textTheme.bodySmall)
            else
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceSm,
                children: [
                  for (final m in staff)
                    FilterChip(
                      label: Text(m.profile.fullName),
                      selected: effectiveOfficerIds.contains(m.profile.id),
                      onSelected: _isSubmitting ? null : (s) => setState(() => _customOfficerIds = _toggled(effectiveOfficerIds, m.profile.id, s)),
                    ),
                ],
              ),
            const SizedBox(height: CivicTokens.spaceMd),
            ControlledDropdownField<int>(
              value: effectiveOfficersPerShift, enabled: !_isSubmitting, decoration: const InputDecoration(labelText: 'Jumlah Petugas per Shift', isDense: true),
              items: [for (var i = 1; i <= 4; i++) DropdownMenuItem<int>(value: i, child: Text('$i petugas per shift'))],
              onChanged: (v) => setState(() => _userOfficersPerShift = v ?? 2),
            ),
            const SizedBox(height: CivicTokens.spaceSm),
            Row(
              children: [
                Expanded(
                  child: ControlledDropdownField<int>(
                    value: _workDays, enabled: !_isSubmitting, decoration: const InputDecoration(labelText: 'Hari Kerja', isDense: true),
                    items: [for (var i = 1; i <= 7; i++) DropdownMenuItem<int>(value: i, child: Text('$i hari'))],
                    onChanged: (v) => setState(() => _workDays = v ?? 5),
                  ),
                ),
                const SizedBox(width: CivicTokens.spaceSm),
                Expanded(
                  child: ControlledDropdownField<int>(
                    value: _restDays, enabled: !_isSubmitting, decoration: const InputDecoration(labelText: 'Hari Libur', isDense: true),
                    items: [for (var i = 0; i <= 3; i++) DropdownMenuItem<int>(value: i, child: Text('$i hari'))],
                    onChanged: (v) => setState(() => _restDays = v ?? 1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceXs),
            Text('Rasio $_workDays hari jaga : $_restDays hari libur · Anti-bentrok otomatis', style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
            const SizedBox(height: CivicTokens.spaceXl),
            FilledButton.icon(
              onPressed: _isSubmitting ? null : () => _submit(allTemplates: templates, effectiveOfficerIds: effectiveOfficerIds, effectiveTemplateIds: effectiveTemplateIds, effectiveOfficersPerShift: effectiveOfficersPerShift),
              icon: const Icon(Icons.auto_fix_high_outlined),
              label: Text(_isSubmitting ? 'Menyusun Jadwal...' : 'Susun Jadwal Regu Otomatis'),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickShiftTemplateDialog extends ConsumerStatefulWidget {
  const _QuickShiftTemplateDialog({required this.siteId, this.onError});
  final String siteId;
  final ValueChanged<String>? onError;

  @override
  ConsumerState<_QuickShiftTemplateDialog> createState() => _QuickShiftTemplateDialogState();
}

class _QuickShiftTemplateDialogState extends ConsumerState<_QuickShiftTemplateDialog> {
  final _nameCtrl = TextEditingController();
  final _startCtrl = TextEditingController(text: '14:00');
  final _endCtrl = TextEditingController(text: '22:00');
  bool _isOvernight = false;
  bool _isSaving = false;
  String? _nameError;

  static int? _parseMinutes(String raw) {
    final parts = ShiftTemplate.formatHhMm(raw).split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    return (h != null && m != null && h >= 0 && h <= 23 && m >= 0 && m <= 59) ? h * 60 + m : null;
  }

  void _syncOvernightFromHours() {
    final startMin = _parseMinutes(_startCtrl.text);
    final endMin = _parseMinutes(_endCtrl.text);
    if (startMin != null && endMin != null && endMin <= startMin && !_isOvernight) {
      setState(() => _isOvernight = true);
    }
  }

  @override
  void dispose() { _nameCtrl.dispose(); _startCtrl.dispose(); _endCtrl.dispose(); super.dispose(); }

  Future<void> _save() async {
    final trimmedName = _nameCtrl.text.trim();
    if (trimmedName.length < 2) { setState(() => _nameError = 'Nama shift minimal 2 karakter.'); return; }
    final startMin = _parseMinutes(_startCtrl.text);
    final endMin = _parseMinutes(_endCtrl.text);
    final effectiveOvernight = (startMin != null && endMin != null && endMin <= startMin) ? true : _isOvernight;
    var didPop = false;
    setState(() { _isSaving = true; _nameError = null; });
    try {
      final tpl = await ref.read(scheduleActionControllerProvider.notifier).saveShiftTemplate(
        siteId: widget.siteId, name: trimmedName, startTime: ShiftTemplate.formatHhMm(_startCtrl.text), endTime: ShiftTemplate.formatHhMm(_endCtrl.text), isOvernight: effectiveOvernight,
      );
      if (mounted) { didPop = true; Navigator.of(context).pop(tpl); }
    } catch (error) {
      widget.onError?.call(AppFailure.fromException(error).message);
      if (mounted) { didPop = true; Navigator.of(context).pop(); }
    } finally {
      if (mounted && !didPop) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tambah Template Shift'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: _nameCtrl, enabled: !_isSaving, decoration: InputDecoration(labelText: 'Nama Shift', hintText: 'Contoh: Shift Tambahan Sore', errorText: _nameError)),
          const SizedBox(height: CivicTokens.spaceSm),
          TextField(controller: _startCtrl, enabled: !_isSaving, onChanged: (_) => _syncOvernightFromHours(), decoration: const InputDecoration(labelText: 'Jam Mulai (HH:mm)')),
          const SizedBox(height: CivicTokens.spaceSm),
          TextField(controller: _endCtrl, enabled: !_isSaving, onChanged: (_) => _syncOvernightFromHours(), decoration: const InputDecoration(labelText: 'Jam Selesai (HH:mm)')),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Shift Lintas Malam'), value: _isOvernight, onChanged: _isSaving ? null : (v) => setState(() => _isOvernight = v)),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: _isSaving ? null : () => Navigator.of(context).pop(), child: const Text('Batal')),
      FilledButton(onPressed: _isSaving ? null : _save, child: const Text('Simpan Template')),
    ],
  );
}
