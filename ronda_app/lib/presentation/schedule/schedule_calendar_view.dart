import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/presentation/schedule/auto_schedule_sheet.dart';
import 'package:ronda_app/presentation/schedule/manual_shift_sheet.dart';
import 'package:ronda_app/presentation/schedule/schedule_roster_card.dart';
import 'package:ronda_app/presentation/schedule/shift_swap_widgets.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:table_calendar/table_calendar.dart';

/// Interactive `table_calendar` duty roster view with role-scoped Admin/Officer/Resident actions.
class ScheduleCalendarView extends ConsumerStatefulWidget {
  const ScheduleCalendarView({
    super.key,
    required this.siteId,
    required this.role,
    required this.currentUserId,
    this.initialDate,
  });

  final String siteId;
  final SiteRole role;
  final String currentUserId;
  final DateTime? initialDate;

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
    final base = widget.initialDate ?? DateTime.now();
    _focusedDay = DateTime(base.year, base.month, base.day);
    _selectedDay = _focusedDay;
  }

  ScheduleMonthKey get _monthKey => ScheduleMonthKey(
    siteId: widget.siteId,
    year: _focusedDay.year,
    month: _focusedDay.month,
  );

  Future<void> _openAutoScheduler() async {
    final createdCount = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AutoScheduleSheet(
        siteId: widget.siteId,
        initialDate: _selectedDay,
      ),
    );
    if (createdCount != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$createdCount jadwal patroli otomatis berhasil dibuat.'),
        ),
      );
    }
  }

  Future<void> _openManualAssignment() async {
    final created = await showModalBottomSheet<PatrolSchedule>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ManualShiftSheet(
        siteId: widget.siteId,
        initialDate: _selectedDay,
      ),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Shift ${created.shiftName} berhasil ditambahkan.'),
        ),
      );
    }
  }

  Future<void> _openSwapRequest(
    PatrolSchedule schedule,
    List<PatrolSchedule> monthSchedules,
  ) async {
    final created = await showModalBottomSheet<ShiftSwap>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ShiftSwapRequestSheet(
        siteId: widget.siteId,
        schedule: schedule,
        currentUserId: widget.currentUserId,
        monthSchedules: monthSchedules,
      ),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pengajuan tukar shift telah dikirim ke rekan Anda.'),
        ),
      );
    }
  }

  Future<void> _updateStatus(String scheduleId, ScheduleStatus status) async {
    try {
      await ref
          .read(scheduleActionControllerProvider.notifier)
          .updateScheduleStatus(scheduleId: scheduleId, status: status);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppFailure.fromException(error).message)),
      );
    }
  }

  Future<void> _deleteSchedule(String scheduleId) async {
    try {
      await ref
          .read(scheduleActionControllerProvider.notifier)
          .deleteSchedule(scheduleId);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppFailure.fromException(error).message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final schedulesAsync = ref.watch(siteMonthSchedulesProvider(_monthKey));
    final swaps = widget.role == SiteRole.resident
        ? const <ShiftSwap>[]
        : (ref.watch(siteShiftSwapsProvider(widget.siteId)).asData?.value ??
              const <ShiftSwap>[]);

    return schedulesAsync.when(
      loading: () => const LoadingStateView(
        message: 'Memuat jadwal patroli wilayah...',
      ),
      error: (error, _) => ErrorStateView.fromFailure(
        AppFailure.fromException(error),
        title: 'Gagal memuat jadwal patroli',
        onRetry: () => ref.invalidate(siteMonthSchedulesProvider(_monthKey)),
      ),
      data: (schedules) {
        final daySchedules = schedules
            .where((s) => isSameCalendarDate(s.shiftDate, _selectedDay))
            .toList(growable: false);

        return ListView(
          padding: const EdgeInsets.all(CivicTokens.spaceLg),
          children: [
            if (widget.role == SiteRole.admin) ...[
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceSm,
                children: [
                  FilledButton.icon(
                    onPressed: _openAutoScheduler,
                    icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                    label: const Text('Buat Jadwal Otomatis'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openManualAssignment,
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    label: const Text('Tambah Shift Manual'),
                  ),
                ],
              ),
              const SizedBox(height: CivicTokens.spaceMd),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceSm),
                child: TableCalendar<PatrolSchedule>(
                  firstDay: DateTime.utc(2024, 1, 1),
                  lastDay: DateTime.utc(2030, 12, 31),
                  focusedDay: _focusedDay,
                  selectedDayPredicate: (day) =>
                      isSameCalendarDate(day, _selectedDay),
                  calendarFormat: _calendarFormat,
                  availableCalendarFormats: const <CalendarFormat, String>{
                    CalendarFormat.month: 'Bulan',
                    CalendarFormat.twoWeeks: '2 Minggu',
                    CalendarFormat.week: 'Minggu',
                  },
                  startingDayOfWeek: StartingDayOfWeek.monday,
                  eventLoader: (day) => schedules
                      .where((s) => isSameCalendarDate(s.shiftDate, day))
                      .toList(growable: false),
                  onDaySelected: (selected, focused) => setState(() {
                    _selectedDay = selected;
                    _focusedDay = focused;
                  }),
                  onFormatChanged: (format) =>
                      setState(() => _calendarFormat = format),
                  onPageChanged: (focused) =>
                      setState(() => _focusedDay = focused),
                  headerStyle: HeaderStyle(
                    formatButtonShowsNext: false,
                    formatButtonDecoration: BoxDecoration(
                      border: Border.all(color: tokens.borderInteractive),
                      borderRadius: BorderRadius.circular(
                        CivicTokens.radiusControl,
                      ),
                    ),
                    formatButtonTextStyle: textTheme.labelSmall!,
                  ),
                  calendarStyle: CalendarStyle(
                    selectedDecoration: BoxDecoration(
                      color: tokens.brandPrimary,
                      shape: BoxShape.circle,
                    ),
                    selectedTextStyle: TextStyle(
                      color: tokens.onBrandPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                    todayDecoration: BoxDecoration(
                      color: tokens.statusFlaggedTint,
                      shape: BoxShape.circle,
                      border: Border.all(color: tokens.statusFlagged),
                    ),
                    todayTextStyle: TextStyle(
                      color: tokens.inkPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                    markerDecoration: BoxDecoration(
                      color: tokens.accentOperational,
                      shape: BoxShape.circle,
                    ),
                    outsideTextStyle: TextStyle(color: tokens.inkSecondary),
                  ),
                  calendarBuilders: CalendarBuilders<PatrolSchedule>(
                    headerTitleBuilder: (_, day) => Text(
                      formatIndonesianMonthYear(day),
                      style: textTheme.titleMedium,
                    ),
                    dowBuilder: (_, day) => Center(
                      child: Text(
                        indonesianWeekdaysShort[day.weekday - 1],
                        style: textTheme.labelSmall?.copyWith(
                          color: tokens.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceLg),
            Text(
              'Jadwal ${formatIndonesianDate(_selectedDay)}',
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: CivicTokens.spaceSm),
            if (daySchedules.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceLg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Belum ada shift patroli pada tanggal ini.',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: CivicTokens.spaceXs),
                      Text(
                        widget.role == SiteRole.admin
                            ? 'Gunakan Buat Jadwal Otomatis atau Tambah Shift Manual untuk menugaskan petugas.'
                            : 'Pilih tanggal lain yang bertanda titik pada kalender untuk melihat jadwal petugas jaga.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: tokens.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              for (final item in daySchedules)
                ScheduleRosterCard(
                  schedule: item,
                  role: widget.role,
                  isOwnShift: item.officerId == widget.currentUserId,
                  onRequestSwap: () => _openSwapRequest(item, schedules),
                  onMarkCompleted: () =>
                      _updateStatus(item.id, ScheduleStatus.completed),
                  onMarkAbsent: () =>
                      _updateStatus(item.id, ScheduleStatus.absent),
                  onDelete: () => _deleteSchedule(item.id),
                ),
            if (widget.role != SiteRole.resident && swaps.isNotEmpty) ...[
              const SizedBox(height: CivicTokens.spaceLg),
              SwapInboxSection(
                siteId: widget.siteId,
                role: widget.role,
                currentUserId: widget.currentUserId,
                swaps: swaps,
              ),
            ],
          ],
        );
      },
    );
  }
}
