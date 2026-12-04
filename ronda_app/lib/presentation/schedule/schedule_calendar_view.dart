import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/schedule/auto_schedule_sheet.dart';
import 'package:ronda_app/presentation/schedule/manual_shift_sheet.dart';
import 'package:ronda_app/presentation/schedule/schedule_roster_card.dart';
import 'package:ronda_app/presentation/schedule/shift_swap_widgets.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:table_calendar/table_calendar.dart';

/// Borderless V3 `table_calendar` crew roster view showing 8h x 3 continuous shifts & round rules.
class ScheduleCalendarView extends ConsumerStatefulWidget {
  const ScheduleCalendarView({
    super.key,
    required this.siteId,
    required this.role,
    required this.currentUserId,
    this.site,
    this.initialDate,
    this.nowProvider,
  });

  final String siteId;
  final Site? site;
  final SiteRole role;
  final String currentUserId;
  final DateTime? initialDate;
  final DateTime Function()? nowProvider;

  @override
  ConsumerState<ScheduleCalendarView> createState() =>
      _ScheduleCalendarViewState();
}

class _ScheduleCalendarViewState extends ConsumerState<ScheduleCalendarView> {
  late DateTime _focusedDay;
  late DateTime _selectedDay;
  CalendarFormat _calendarFormat = CalendarFormat.month;

  @override
  void initState() {
    super.initState();
    final base = widget.initialDate ?? widget.nowProvider?.call() ?? DateTime.now();
    _focusedDay = DateTime(base.year, base.month, base.day);
    _selectedDay = _focusedDay;
  }

  ScheduleMonthKey get _monthKey => ScheduleMonthKey(
    siteId: widget.siteId,
    year: _focusedDay.year,
    month: _focusedDay.month,
  );

  String _roundRuleLabel() {
    final s = widget.site;
    final normalH = ((s?.normalRoundMinutes ?? 120) / 60).round();
    final peakH = ((s?.peakRoundMinutes ?? 60) / 60).round();
    final pStart = (s?.peakNightStartHour ?? 0).toString().padLeft(2, '0');
    final endExclusive = s?.peakNightEndHour ?? 5;
    final pEnd = ((endExclusive - 1 + 24) % 24).toString().padLeft(2, '0');
    return '${normalH}j Normal / ${peakH}j Rawan ($pStart:00 - $pEnd:59 WIB)';
  }

  void _showSnack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _openAutoScheduler() async {
    final createdCount = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AutoScheduleSheet(siteId: widget.siteId, initialDate: _selectedDay),
    );
    if (createdCount != null) {
      _showSnack('$createdCount jadwal regu patroli otomatis berhasil disusun.');
    }
  }

  Future<void> _openManualAssignment(List<PatrolSchedule> monthSchedules) async {
    final created = await showModalBottomSheet<PatrolSchedule>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ManualShiftSheet(
        siteId: widget.siteId,
        initialDate: _selectedDay,
        existingSchedules: monthSchedules,
      ),
    );
    if (created != null) {
      _showSnack('Shift ${created.shiftName} berhasil ditambahkan.');
    }
  }

  Future<void> _openSwapRequest(
    PatrolSchedule schedule,
    List<PatrolSchedule> monthSchedules,
    List<ShiftSwap> swaps,
  ) async {
    final created = await showModalBottomSheet<ShiftSwap>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ShiftSwapRequestSheet(
        siteId: widget.siteId,
        schedule: schedule,
        currentUserId: widget.currentUserId,
        monthSchedules: monthSchedules,
        existingSwaps: swaps,
        nowProvider: widget.nowProvider,
      ),
    );
    if (created != null) {
      _showSnack('Pengajuan tukar jaga telah dikirim ke rekan Anda.');
    }
  }

  Future<void> _updateStatus(String scheduleId, ScheduleStatus status) async {
    try {
      await ref
          .read(scheduleActionControllerProvider.notifier)
          .updateScheduleStatus(scheduleId: scheduleId, status: status);
    } catch (error) {
      _showSnack(AppFailure.fromException(error).message);
    }
  }

  Future<void> _deleteSchedule(String scheduleId) async {
    try {
      await ref.read(scheduleActionControllerProvider.notifier).deleteSchedule(scheduleId);
    } catch (error) {
      _showSnack(AppFailure.fromException(error).message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final schedulesAsync = ref.watch(siteMonthSchedulesProvider(_monthKey));
    final swaps = widget.role == SiteRole.resident
        ? const <ShiftSwap>[]
        : (ref.watch(siteShiftSwapsProvider(widget.siteId)).asData?.value ?? const <ShiftSwap>[]);

    return schedulesAsync.when(
      loading: () => const LoadingStateView(message: 'Memuat jadwal regu patroli wilayah...'),
      error: (error, _) => ErrorStateView.fromFailure(
        AppFailure.fromException(error),
        title: 'Gagal memuat jadwal patroli',
        onRetry: () => ref.invalidate(siteMonthSchedulesProvider(_monthKey)),
      ),
      data: (schedules) {
        final daySchedules = schedules
            .where((s) => isSameCalendarDate(s.shiftDate, _selectedDay))
            .toList(growable: false);
        final crewGroups = groupSchedulesByShiftCrew(daySchedules);

        return ListView(
          padding: const EdgeInsets.all(CivicTokens.spaceLg),
          children: [
            Material(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceMd),
                child: Row(
                  children: [
                    Icon(Icons.schedule_rounded, color: tokens.accentOperational, size: 22),
                    const SizedBox(width: CivicTokens.spaceMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Pola Jaga 8 Jam x 3 Regu Berkelanjutan', style: textTheme.titleSmall),
                          const SizedBox(height: 2),
                          Text(_roundRuleLabel(), style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            if (widget.role == SiteRole.admin) ...[
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceSm,
                children: [
                  FilledButton.icon(
                    onPressed: _openAutoScheduler,
                    icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
                    label: const Text('Penyusun Jadwal Otomatis'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _openManualAssignment(schedules),
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    label: const Text('Tambah Shift Manual'),
                  ),
                ],
              ),
              const SizedBox(height: CivicTokens.spaceMd),
            ],
            Material(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceSm),
                child: TableCalendar<PatrolSchedule>(
                  firstDay: DateTime.utc(2024, 1, 1),
                  lastDay: DateTime.utc(2030, 12, 31),
                  focusedDay: _focusedDay,
                  selectedDayPredicate: (day) => isSameCalendarDate(day, _selectedDay),
                  calendarFormat: _calendarFormat,
                  availableCalendarFormats: const <CalendarFormat, String>{
                    CalendarFormat.month: 'Bulan',
                    CalendarFormat.twoWeeks: '2 Minggu',
                    CalendarFormat.week: 'Minggu',
                  },
                  startingDayOfWeek: StartingDayOfWeek.monday,
                  eventLoader: (day) => schedules.where((s) => isSameCalendarDate(s.shiftDate, day)).toList(growable: false),
                  onDaySelected: (selected, focused) => setState(() {
                    _selectedDay = selected;
                    _focusedDay = focused;
                  }),
                  onFormatChanged: (format) => setState(() => _calendarFormat = format),
                  onPageChanged: (focused) => setState(() => _focusedDay = focused),
                  headerStyle: HeaderStyle(
                    formatButtonShowsNext: false,
                    formatButtonDecoration: BoxDecoration(
                      color: tokens.surfaceSubtle,
                      borderRadius: BorderRadius.circular(CivicTokens.radiusChip),
                    ),
                    formatButtonTextStyle: textTheme.labelSmall!,
                  ),
                  calendarStyle: CalendarStyle(
                    selectedDecoration: BoxDecoration(color: tokens.brandPrimary, shape: BoxShape.circle),
                    selectedTextStyle: TextStyle(color: tokens.onBrandPrimary, fontWeight: FontWeight.w700),
                    todayDecoration: BoxDecoration(color: tokens.statusFlaggedTint, shape: BoxShape.circle),
                    todayTextStyle: TextStyle(color: tokens.statusFlagged, fontWeight: FontWeight.w700),
                    markerDecoration: BoxDecoration(color: tokens.accentOperational, shape: BoxShape.circle),
                    outsideTextStyle: TextStyle(color: tokens.inkSecondary),
                  ),
                  calendarBuilders: CalendarBuilders<PatrolSchedule>(
                    headerTitleBuilder: (_, day) => Text(formatIndonesianMonthYear(day), style: textTheme.titleMedium),
                    dowBuilder: (_, day) => Center(
                      child: Text(indonesianWeekdaysShort[day.weekday - 1], style: textTheme.labelSmall?.copyWith(color: tokens.inkSecondary)),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceLg),
            Text('Regu Jaga ${formatIndonesianDate(_selectedDay)}', style: textTheme.titleMedium),
            const SizedBox(height: CivicTokens.spaceSm),
            if (crewGroups.isEmpty)
              Material(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceLg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Belum ada shift patroli pada tanggal ini.', style: textTheme.titleMedium),
                      const SizedBox(height: CivicTokens.spaceXs),
                      Text(
                        widget.role == SiteRole.admin
                            ? 'Gunakan Penyusun Jadwal Otomatis atau Tambah Shift Manual untuk menugaskan regu.'
                            : 'Pilih tanggal bertanda titik pada kalender untuk melihat regu petugas jaga.',
                        style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
                      ),
                    ],
                  ),
                ),
              )
            else
              for (final group in crewGroups)
                ScheduleRosterCard(
                  schedule: group.assignments.first,
                  crewAssignments: group.assignments,
                  role: widget.role,
                  currentUserId: widget.currentUserId,
                  isOwnShift: group.assignments.any((a) => a.officerId == widget.currentUserId),
                  onRequestSwapFor: (s) => _openSwapRequest(s, schedules, swaps),
                  onMarkCompletedFor: (s) => _updateStatus(s.id, ScheduleStatus.completed),
                  onMarkAbsentFor: (s) => _updateStatus(s.id, ScheduleStatus.absent),
                  onDeleteFor: (s) => _deleteSchedule(s.id),
                ),
            if (widget.role != SiteRole.resident && swaps.isNotEmpty) ...[
              const SizedBox(height: CivicTokens.spaceLg),
              SwapInboxSection(siteId: widget.siteId, role: widget.role, currentUserId: widget.currentUserId, swaps: swaps),
            ],
          ],
        );
      },
    );
  }
}
