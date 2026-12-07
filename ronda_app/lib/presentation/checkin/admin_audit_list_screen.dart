import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_detail_screen.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_table_wide.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/sos/sos_history_list_view.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';

enum _AdminAuditSection { patrolLogs, sosLogs }

/// V3.4 Sortable Level-2 Admin Audit Table (`< 840 dp` cards, `>= 840 dp` 2-pane split inspector).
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
  ConsumerState<AdminAuditListScreen> createState() => _AdminAuditListScreenState();
}

class _AdminAuditListScreenState extends ConsumerState<AdminAuditListScreen> {
  _AdminAuditSection _section = _AdminAuditSection.patrolLogs;
  late AuditFilterPreset _preset;
  AuditSortColumn _sortColumn = AuditSortColumn.flag;
  bool _sortAscending = true;
  String? _selectedOfficerId;
  String? _checkpointId;
  String? _checkpointLabel;
  DateTime? _selectedDate;
  String? _selectedCheckinId;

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

  void _toggleSort(AuditSortColumn column) => setState(() {
    if (_sortColumn == column) {
      _sortAscending = !_sortAscending;
    } else {
      _sortColumn = column;
      _sortAscending = column != AuditSortColumn.time;
    }
  });

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(2024),
      lastDate: now.add(const Duration(days: 1)),
      helpText: 'Pilih Tanggal Pemeriksaan',
    );
    if (picked != null && mounted) setState(() => _selectedDate = picked);
  }

  void _resetFilters() => setState(() {
    _preset = AuditFilterPreset.all;
    _selectedOfficerId = null;
    _checkpointId = null;
    _checkpointLabel = null;
    _selectedDate = null;
  });

  String _formatDateLabel(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _openDetail(PatrolCheckin checkin) async {
    if (widget.evidenceImageBuilder == null && GoRouter.maybeOf(context) != null) {
      await context.push<void>(AppRoutes.adminAuditDetail(checkin.id), extra: checkin);
    } else {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => AdminAuditDetailScreen(
            siteId: widget.siteId,
            checkin: checkin,
            evidenceImageBuilder: widget.evidenceImageBuilder,
          ),
        ),
      );
    }
    if (mounted) ref.invalidate(auditQueueProvider(_queryParams));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final queueAsync = ref.watch(auditQueueProvider(_queryParams));
    final members = ref.watch(siteMembersProvider(widget.siteId)).asData?.value;
    final staffMembers = members?.where((m) => m.membership.isActive && m.membership.role.isStaff).toList(growable: false) ?? const [];
    final hasFilters =
        _selectedOfficerId != null || _selectedDate != null || _checkpointId != null || _preset != AuditFilterPreset.all;

    final body = LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 840;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: tokens.surface,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: CivicTokens.spaceLg, vertical: CivicTokens.spaceMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!widget.showAppBar) ...[
                      Text('Tabel Audit Patroli', style: textTheme.titleLarge),
                      const SizedBox(height: CivicTokens.spaceSm),
                    ],
                    SegmentedButton<_AdminAuditSection>(
                      showSelectedIcon: false,
                      style: ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        ),
                        textStyle: WidgetStatePropertyAll(textTheme.labelMedium),
                      ),
                      segments: const [
                        ButtonSegment<_AdminAuditSection>(
                          value: _AdminAuditSection.patrolLogs,
                          label: Text('Log Patroli Pos', maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        ButtonSegment<_AdminAuditSection>(
                          value: _AdminAuditSection.sosLogs,
                          label: Text('Log SOS', maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                      selected: <_AdminAuditSection>{_section},
                      onSelectionChanged: (selection) => setState(() => _section = selection.first),
                    ),
                    if (_section == _AdminAuditSection.patrolLogs) ...[
                      const SizedBox(height: CivicTokens.spaceSm),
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
                                  for (final m in staffMembers)
                                    DropdownMenuItem<String?>(value: m.profile.id, child: Text(m.profile.fullName, overflow: TextOverflow.ellipsis)),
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
                      if (!isWide) ...[
                        const SizedBox(height: CivicTokens.spaceSm),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final col in AuditSortColumn.values) ...[
                                FilterChip(
                                  label: Text(col.labelId),
                                  selected: _sortColumn == col,
                                  showCheckmark: false,
                                  avatar: Icon(
                                    _sortColumn == col
                                        ? (_sortAscending ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded)
                                        : Icons.sort_rounded,
                                    size: 15,
                                  ),
                                  onSelected: (_) => _toggleSort(col),
                                ),
                                const SizedBox(width: CivicTokens.spaceXs),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            if (_section == _AdminAuditSection.sosLogs)
              Expanded(child: SosHistoryListView(siteId: widget.siteId))
            else
            Expanded(
              child: queueAsync.when(
                loading: () => const LoadingStateView(message: 'Memuat tabel audit patroli...'),
                error: (error, _) => ErrorStateView.fromFailure(
                  AppFailure.fromException(error),
                  title: 'Gagal memuat antrean audit',
                  onRetry: () => ref.invalidate(auditQueueProvider(_queryParams)),
                ),
                data: (rawItems) {
                  final items = sortAuditCheckins(rawItems, column: _sortColumn, ascending: _sortAscending);
                  if (items.isEmpty) {
                    return EmptyStateView(
                      title: 'Tidak ada pemeriksaan ditemukan',
                      description: hasFilters
                          ? 'Tidak ada bukti patroli yang cocok dengan filter status, tanggal, atau petugas saat ini.'
                          : 'Belum ada pemeriksaan patroli yang tercatat di wilayah ini.',
                      icon: Icons.fact_check_outlined,
                      actionLabel: hasFilters ? 'Tampilkan Semua' : null,
                      onAction: hasFilters ? _resetFilters : null,
                    );
                  }
                  if (isWide) {
                    final selected = items.firstWhere((c) => c.id == _selectedCheckinId, orElse: () => items.first);
                    return AdminAuditSplitWorkspace(
                      siteId: widget.siteId,
                      items: items,
                      selectedCheckin: selected,
                      sortColumn: _sortColumn,
                      sortAscending: _sortAscending,
                      onToggleSort: _toggleSort,
                      onSelectCheckin: (c) => setState(() => _selectedCheckinId = c.id),
                      onReviewUpdated: (updated) {
                        setState(() => _selectedCheckinId = updated.id);
                        ref.invalidate(auditQueueProvider(_queryParams));
                      },
                      evidenceImageBuilder: widget.evidenceImageBuilder,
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
                      itemBuilder: (context, index) => AuditMobileCard(
                        checkin: items[index],
                        onTap: () => _openDetail(items[index]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );

    if (!widget.showAppBar) return body;
    return Scaffold(appBar: AppBar(title: const Text('Audit Patroli Pos')), body: SafeArea(child: body));
  }
}
