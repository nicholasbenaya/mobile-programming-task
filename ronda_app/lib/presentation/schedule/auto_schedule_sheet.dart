import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Admin bottom sheet to configure and run collision-safe patrol auto-scheduling.
class AutoScheduleSheet extends ConsumerStatefulWidget {
  const AutoScheduleSheet({
    super.key,
    required this.siteId,
    required this.initialDate,
  });

  final String siteId;
  final DateTime initialDate;

  @override
  ConsumerState<AutoScheduleSheet> createState() => _AutoScheduleSheetState();
}

class _AutoScheduleSheetState extends ConsumerState<AutoScheduleSheet> {
  late DateTime _startDate;
  late DateTime _endDate;
  final Set<String> _selectedOfficerIds = <String>{};
  final Set<String> _selectedTemplateIds = <String>{};
  bool _initializedOfficers = false;
  bool _initializedTemplates = false;
  int _workDays = 5;
  int _restDays = 1;
  int _officersPerShift = 1;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _startDate = DateTime(
      widget.initialDate.year,
      widget.initialDate.month,
      widget.initialDate.day,
    );
    _endDate = _startDate.add(const Duration(days: 6));
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
      helpText: 'Rentang Tanggal Jadwal Otomatis',
    );
    if (picked != null && mounted) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
    }
  }

  Future<void> _addQuickTemplate() async {
    final nameCtrl = TextEditingController(text: 'Shift Malam');
    final startCtrl = TextEditingController(text: '22:00');
    final endCtrl = TextEditingController(text: '06:00');
    var isOvernight = true;
    final created = await showDialog<ShiftTemplate>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Tambah Template Shift'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Shift'),
                ),
                const SizedBox(height: CivicTokens.spaceSm),
                TextField(
                  controller: startCtrl,
                  decoration: const InputDecoration(labelText: 'Jam Mulai (HH:mm)'),
                ),
                const SizedBox(height: CivicTokens.spaceSm),
                TextField(
                  controller: endCtrl,
                  decoration: const InputDecoration(labelText: 'Jam Selesai (HH:mm)'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Shift Lintas Malam'),
                  value: isOvernight,
                  onChanged: (v) => setDialogState(() => isOvernight = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final tpl = await ref
                      .read(scheduleActionControllerProvider.notifier)
                      .saveShiftTemplate(
                        siteId: widget.siteId,
                        name: nameCtrl.text,
                        startTime: startCtrl.text,
                        endTime: endCtrl.text,
                        isOvernight: isOvernight,
                      );
                  if (ctx.mounted) Navigator.of(ctx).pop(tpl);
                } catch (error) {
                  if (mounted) {
                    setState(() => _errorMessage = AppFailure.fromException(error).message);
                  }
                  if (ctx.mounted) Navigator.of(ctx).pop();
                }
              },
              child: const Text('Simpan Template'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    startCtrl.dispose();
    endCtrl.dispose();
    if (created != null && mounted) {
      setState(() => _selectedTemplateIds.add(created.id));
    }
  }

  Future<void> _submit(List<ShiftTemplate> allTemplates) async {
    final chosenTemplates = allTemplates
        .where((t) => _selectedTemplateIds.contains(t.id))
        .toList(growable: false);
    if (_selectedOfficerIds.isEmpty) {
      setState(() => _errorMessage = 'Pilih minimal satu petugas patroli.');
      return;
    }
    if (chosenTemplates.isEmpty) {
      setState(() => _errorMessage = 'Pilih minimal satu template shift aktif.');
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final created = await ref
          .read(scheduleActionControllerProvider.notifier)
          .generateAutoSchedule(
            siteId: widget.siteId,
            config: AutoScheduleConfig(
              startDate: _startDate,
              endDate: _endDate,
              officerIds: _selectedOfficerIds.toList(growable: false),
              templates: chosenTemplates,
              workDaysPerCycle: _workDays,
              restDaysPerCycle: _restDays,
              officersPerShift: _officersPerShift,
            ),
          );
      if (!mounted) return;
      Navigator.of(context).pop(created.length);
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
    final members = ref.watch(siteMembersProvider(widget.siteId)).asData?.value ?? const <SiteMemberDetail>[];
    final staff = members.where((m) => m.membership.isActive && m.membership.role.isStaff).toList(growable: false);
    final templates = (ref.watch(siteShiftTemplatesProvider(widget.siteId)).asData?.value ?? const <ShiftTemplate>[])
        .where((t) => t.isActive)
        .toList(growable: false);

    if (!_initializedOfficers && staff.isNotEmpty) {
      _initializedOfficers = true;
      _selectedOfficerIds.addAll(staff.map((m) => m.profile.id));
    }
    if (!_initializedTemplates && templates.isNotEmpty) {
      _initializedTemplates = true;
      _selectedTemplateIds.addAll(templates.map((t) => t.id));
    }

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
            Text('Buat Jadwal Otomatis', style: textTheme.titleLarge),
            const SizedBox(height: CivicTokens.spaceXs),
            Text(
              'Rotasi adil bebas bentrok dengan pola hari kerja dan hari libur.',
              style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.statusEmergencyTint,
                  borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceSm),
                  child: Text(_errorMessage!, style: textTheme.bodySmall?.copyWith(color: tokens.statusEmergencyText)),
                ),
              ),
            ],
            const SizedBox(height: CivicTokens.spaceMd),
            OutlinedButton.icon(
              onPressed: _isSubmitting ? null : _pickDateRange,
              icon: const Icon(Icons.date_range_outlined),
              label: Text('${formatIndonesianDate(_startDate)} - ${formatIndonesianDate(_endDate)}'),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            Row(
              children: [
                Expanded(child: Text('Template Shift', style: textTheme.titleMedium)),
                TextButton.icon(
                  onPressed: _isSubmitting ? null : _addQuickTemplate,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Template Baru'),
                ),
              ],
            ),
            if (templates.isEmpty)
              Text(
                'Belum ada template shift aktif. Tambahkan minimal satu template terlebih dahulu.',
                style: textTheme.bodySmall?.copyWith(color: tokens.statusFlagged),
              )
            else
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceSm,
                children: [
                  for (final tpl in templates)
                    FilterChip(
                      label: Text('${tpl.name} (${tpl.startTime}-${tpl.endTime})'),
                      selected: _selectedTemplateIds.contains(tpl.id),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _selectedTemplateIds.add(tpl.id);
                        } else {
                          _selectedTemplateIds.remove(tpl.id);
                        }
                      }),
                    ),
                ],
              ),
            const SizedBox(height: CivicTokens.spaceMd),
            Text('Petugas Terlibat (${_selectedOfficerIds.length})', style: textTheme.titleMedium),
            const SizedBox(height: CivicTokens.spaceSm),
            if (staff.isEmpty)
              Text('Belum ada petugas aktif pada wilayah ini.', style: textTheme.bodySmall)
            else
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceSm,
                children: [
                  for (final member in staff)
                    FilterChip(
                      label: Text(member.profile.fullName),
                      selected: _selectedOfficerIds.contains(member.profile.id),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _selectedOfficerIds.add(member.profile.id);
                        } else {
                          _selectedOfficerIds.remove(member.profile.id);
                        }
                      }),
                    ),
                ],
              ),
            const SizedBox(height: CivicTokens.spaceMd),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _workDays,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Hari Kerja',
                      isDense: true,
                    ),
                    items: [
                      for (var i = 1; i <= 7; i++)
                        DropdownMenuItem(value: i, child: Text('$i hari')),
                    ],
                    onChanged: (v) => setState(() => _workDays = v ?? 5),
                  ),
                ),
                const SizedBox(width: CivicTokens.spaceSm),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _restDays,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Hari Libur',
                      isDense: true,
                    ),
                    items: [
                      for (var i = 0; i <= 3; i++)
                        DropdownMenuItem(value: i, child: Text('$i hari')),
                    ],
                    onChanged: (v) => setState(() => _restDays = v ?? 1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceSm),
            DropdownButtonFormField<int>(
              initialValue: _officersPerShift,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Petugas per Shift',
                isDense: true,
              ),
              items: [
                for (var i = 1; i <= 4; i++)
                  DropdownMenuItem(value: i, child: Text('$i petugas')),
              ],
              onChanged: (v) => setState(() => _officersPerShift = v ?? 1),
            ),
            const SizedBox(height: CivicTokens.spaceXl),
            FilledButton.icon(
              onPressed: _isSubmitting ? null : () => _submit(templates),
              icon: const Icon(Icons.auto_awesome_outlined),
              label: Text(_isSubmitting ? 'Menyusun Jadwal...' : 'Jalankan Auto-Scheduler'),
            ),
          ],
        ),
      ),
    );
  }
}
