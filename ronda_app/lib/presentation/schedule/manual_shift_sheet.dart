import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Admin bottom sheet to assign a single patrol shift manually with collision feedback.
class ManualShiftSheet extends ConsumerStatefulWidget {
  const ManualShiftSheet({
    super.key,
    required this.siteId,
    required this.initialDate,
  });

  final String siteId;
  final DateTime initialDate;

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
    _shiftDate = DateTime(
      widget.initialDate.year,
      widget.initialDate.month,
      widget.initialDate.day,
    );
  }

  @override
  void dispose() {
    _shiftNameCtrl.dispose();
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  void _applyTemplate(ShiftTemplate? template) {
    setState(() {
      _selectedTemplateId = template?.id;
      if (template != null) {
        _shiftNameCtrl.text = template.name;
        _startCtrl.text = template.startTime;
        _endCtrl.text = template.endTime;
        _isOvernight = template.isOvernight;
      }
    });
  }

  DateTime? _parseWibInstant(DateTime date, String hhmm) {
    final parts = hhmm.trim().split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return DateTime.utc(
      date.year,
      date.month,
      date.day,
      h,
      m,
    ).subtract(const Duration(hours: 7));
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

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedOfficerId == null) {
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

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final created = await ref
          .read(scheduleActionControllerProvider.notifier)
          .assignManualShift(
            siteId: widget.siteId,
            officerId: _selectedOfficerId!,
            templateId: _selectedTemplateId,
            shiftName: _shiftNameCtrl.text.trim(),
            shiftDate: _shiftDate,
            startsAt: startsAt,
            endsAt: endsAt,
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
    final members =
        ref.watch(siteMembersProvider(widget.siteId)).asData?.value ??
        const <SiteMemberDetail>[];
    final staff = members
        .where((m) => m.membership.isActive && m.membership.role.isStaff)
        .toList(growable: false);
    final templates =
        (ref.watch(siteShiftTemplatesProvider(widget.siteId)).asData?.value ??
                const <ShiftTemplate>[])
            .where((t) => t.isActive)
            .toList(growable: false);

    if (_selectedOfficerId == null && staff.isNotEmpty) {
      _selectedOfficerId = staff.first.profile.id;
    }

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
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.statusEmergencyTint,
                    borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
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
              DropdownButtonFormField<String>(
                initialValue: _selectedOfficerId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Petugas Patroli'),
                items: [
                  for (final m in staff)
                    DropdownMenuItem(
                      value: m.profile.id,
                      child: Text(m.profile.fullName, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _isSubmitting
                    ? null
                    : (v) => setState(() => _selectedOfficerId = v),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              OutlinedButton.icon(
                onPressed: _isSubmitting ? null : _pickDate,
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text('Tanggal: ${formatIndonesianDate(_shiftDate)}'),
              ),
              if (templates.isNotEmpty) ...[
                const SizedBox(height: CivicTokens.spaceSm),
                DropdownButtonFormField<String?>(
                  initialValue: _selectedTemplateId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Template Shift (Opsional)'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Kustom')),
                    for (final tpl in templates)
                      DropdownMenuItem<String?>(
                        value: tpl.id,
                        child: Text(
                          '${tpl.name} (${tpl.startTime}-${tpl.endTime})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _isSubmitting
                      ? null
                      : (id) => _applyTemplate(
                          id == null
                              ? null
                              : templates.firstWhere((t) => t.id == id),
                        ),
                ),
              ],
              const SizedBox(height: CivicTokens.spaceSm),
              TextFormField(
                controller: _shiftNameCtrl,
                enabled: !_isSubmitting,
                decoration: const InputDecoration(labelText: 'Nama Shift'),
                validator: (v) => (v ?? '').trim().length < 2
                    ? 'Nama shift minimal 2 karakter.'
                    : null,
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
                onChanged: _isSubmitting
                    ? null
                    : (v) => setState(() => _isOvernight = v),
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              FilledButton.icon(
                onPressed: _isSubmitting ? null : _submit,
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
