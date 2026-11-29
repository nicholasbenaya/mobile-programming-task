import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_detail_screen.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';

/// Admin Rekap & Audit Check-In queue screen with status, date, officer, and checkpoint filters.
class AdminAuditListScreen extends ConsumerStatefulWidget {
  const AdminAuditListScreen({
    super.key,
    required this.siteId,
    this.initialPreset = AuditFilterPreset.flaggedReview,
    this.initialCheckpointId,
    this.initialCheckpointLabel,
    this.showAppBar = false,
    this.evidenceImageBuilder,
  });

  final String siteId;
  final AuditFilterPreset initialPreset;
  final String? initialCheckpointId;
  final String? initialCheckpointLabel;
  final bool showAppBar;
  final EvidenceImageBuilder? evidenceImageBuilder;

  @override
  ConsumerState<AdminAuditListScreen> createState() =>
      _AdminAuditListScreenState();
}

class _AdminAuditListScreenState extends ConsumerState<AdminAuditListScreen> {
  late AuditFilterPreset _preset;
  String? _selectedOfficerId;
  String? _checkpointId;
  String? _checkpointLabel;
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    _preset = widget.initialPreset;
    _checkpointId = widget.initialCheckpointId;
    _checkpointLabel = widget.initialCheckpointLabel;
  }

  AuditQueryParams get _queryParams => AuditQueryParams(
    siteId: widget.siteId,
    preset: _preset,
    officerId: _selectedOfficerId,
    checkpointId: _checkpointId,
    date: _selectedDate,
  );

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(2024),
      lastDate: now.add(const Duration(days: 1)),
      helpText: 'Pilih Tanggal Check-In',
    );
    if (picked != null && mounted) setState(() => _selectedDate = picked);
  }

  void _resetFilters() {
    setState(() {
      _preset = AuditFilterPreset.all;
      _selectedOfficerId = null;
      _checkpointId = null;
      _checkpointLabel = null;
      _selectedDate = null;
    });
  }

  String _formatDateLabel(DateTime date) {
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    return '$dd/$mm/${date.year}';
  }

  Future<void> _openDetail(PatrolCheckin checkin) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AdminAuditDetailScreen(
          siteId: widget.siteId,
          checkin: checkin,
          evidenceImageBuilder: widget.evidenceImageBuilder,
        ),
      ),
    );
    if (mounted) ref.invalidate(auditQueueProvider(_queryParams));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final queueAsync = ref.watch(auditQueueProvider(_queryParams));
    final members = ref.watch(siteMembersProvider(widget.siteId)).asData?.value;
    final staffMembers =
        members?.where((m) => m.membership.isActive && m.membership.role.isStaff).toList(growable: false) ??
        const [];

    final hasSecondaryFilters =
        _selectedOfficerId != null ||
        _selectedDate != null ||
        _checkpointId != null ||
        _preset != AuditFilterPreset.all;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.surface,
            border: Border(bottom: BorderSide(color: tokens.borderHairline)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: CivicTokens.spaceLg,
              vertical: CivicTokens.spaceMd,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final preset in AuditFilterPreset.values) ...[
                        ChoiceChip(
                          label: Text(preset.labelId),
                          selected: _preset == preset,
                          onSelected: (_) => setState(() => _preset = preset),
                        ),
                        const SizedBox(width: CivicTokens.spaceSm),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: CivicTokens.spaceSm),
                Wrap(
                  spacing: CivicTokens.spaceSm,
                  runSpacing: CivicTokens.spaceSm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.calendar_today_outlined, size: 16),
                      label: Text(_selectedDate == null ? 'Semua Tanggal' : _formatDateLabel(_selectedDate!)),
                      onPressed: _pickDate,
                    ),
                    if (_selectedDate != null)
                      IconButton(
                        tooltip: 'Hapus filter tanggal',
                        onPressed: () => setState(() => _selectedDate = null),
                        icon: const Icon(Icons.clear, size: 18),
                      ),
                    if (staffMembers.isNotEmpty)
                      SizedBox(
                        width: 185,
                        child: DropdownButtonFormField<String?>(
                          initialValue: _selectedOfficerId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Petugas',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                          items: [
                            const DropdownMenuItem<String?>(value: null, child: Text('Semua Petugas')),
                            for (final member in staffMembers)
                              DropdownMenuItem<String?>(
                                value: member.profile.id,
                                child: Text(member.profile.fullName, overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (value) => setState(() => _selectedOfficerId = value),
                        ),
                      ),
                    if (_checkpointId != null)
                      InputChip(
                        label: Text(_checkpointLabel ?? 'Pos Terpilih'),
                        onDeleted: () => setState(() {
                          _checkpointId = null;
                          _checkpointLabel = null;
                        }),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: queueAsync.when(
            loading: () => const LoadingStateView(message: 'Memuat antrean audit check-in...'),
            error: (error, _) => ErrorStateView.fromFailure(
              AppFailure.fromException(error),
              title: 'Gagal memuat antrean audit',
              onRetry: () => ref.invalidate(auditQueueProvider(_queryParams)),
            ),
            data: (items) {
              if (items.isEmpty) {
                return EmptyStateView(
                  title: 'Tidak ada check-in ditemukan',
                  description: hasSecondaryFilters
                      ? 'Tidak ada bukti check-in yang cocok dengan filter status, tanggal, atau petugas saat ini.'
                      : 'Belum ada check-in patroli yang tercatat di wilayah ini.',
                  icon: Icons.fact_check_outlined,
                  actionLabel: hasSecondaryFilters ? 'Tampilkan Semua' : null,
                  onAction: hasSecondaryFilters ? _resetFilters : null,
                );
              }
              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(auditQueueProvider(_queryParams));
                  await ref.read(auditQueueProvider(_queryParams).future);
                },
                child: ListView.separated(
                  padding: const EdgeInsets.all(CivicTokens.spaceLg),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: CivicTokens.spaceMd),
                  itemBuilder: (context, index) => _AuditQueueCard(
                    checkin: items[index],
                    textTheme: textTheme,
                    tokens: tokens,
                    onTap: () => _openDetail(items[index]),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );

    if (!widget.showAppBar) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Rekap & Audit Check-In')),
      body: SafeArea(child: body),
    );
  }
}

class _AuditQueueCard extends StatelessWidget {
  const _AuditQueueCard({
    required this.checkin,
    required this.textTheme,
    required this.tokens,
    required this.onTap,
  });

  final PatrolCheckin checkin;
  final TextTheme textTheme;
  final CivicTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final checkpointTitle = [
      if (checkin.checkpointCode != null && checkin.checkpointCode!.isNotEmpty)
        checkin.checkpointCode!,
      checkin.checkpointName ?? 'Pos Patroli',
    ].join(' · ');

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(CivicTokens.spaceLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(checkpointTitle, style: textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(checkin.officerName ?? 'Petugas Patroli', style: textTheme.bodyMedium),
                      ],
                    ),
                  ),
                  const SizedBox(width: CivicTokens.spaceSm),
                  StatusBadge(
                    status: statusBadgeForCheckin(checkin.effectiveStatus),
                    compact: true,
                  ),
                ],
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              ForensicStrip(
                entries: [
                  ForensicEntry(
                    label: 'Waktu Foto',
                    value: formatForensicWibTime(checkin.capturedAtClient),
                    icon: Icons.schedule_outlined,
                  ),
                  ForensicEntry(
                    label: 'Jarak',
                    value: '${checkin.distanceMeters.toStringAsFixed(1)} m',
                    icon: Icons.straighten_outlined,
                  ),
                  ForensicEntry(
                    label: 'Akurasi',
                    value: '${checkin.accuracyMeters.toStringAsFixed(0)} m',
                    icon: Icons.gps_fixed_outlined,
                    isAlert: checkin.accuracyMeters > 35.0,
                  ),
                ],
              ),
              if (checkin.flagReasons.isNotEmpty) ...[
                const SizedBox(height: CivicTokens.spaceSm),
                Text(
                  'Flag: ${checkin.flagReasons.map((r) => r.labelId).join(', ')}',
                  style: textTheme.bodySmall?.copyWith(color: tokens.statusFlagged),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
