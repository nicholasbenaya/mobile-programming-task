import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/config/env.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/local/offline_database.dart';
import 'package:ronda_app/data/local/offline_queue_dao.dart';
import 'package:ronda_app/data/remote/supabase_client_provider.dart';
import 'package:ronda_app/data/repositories/supabase_schedule_repository.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/repositories/schedule_repository.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';

/// Safe fallback repository when Supabase env is absent (headless widget tests).
class UnconfiguredScheduleRepository implements ScheduleRepository {
  const UnconfiguredScheduleRepository();

  static const ConfigurationFailure _notConfiguredFailure =
      ConfigurationFailure(
        message: 'Layanan jadwal dan buku mutasi belum terhubung ke Supabase.',
        code: 'SCHEDULE_BACKEND_NOT_WIRED',
      );

  @override
  Stream<List<ShiftTemplate>> watchShiftTemplates(String siteId) =>
      Stream.value(const <ShiftTemplate>[]);

  @override
  Future<ShiftTemplate> saveShiftTemplate({
    String? templateId,
    required String siteId,
    required String name,
    required String startTime,
    required String endTime,
    required bool isOvernight,
    bool isActive = true,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<void> deactivateShiftTemplate(String templateId) =>
      Future.error(_notConfiguredFailure);

  @override
  Stream<List<PatrolSchedule>> watchSchedules({
    required String siteId,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) => Stream.value(const <PatrolSchedule>[]);

  @override
  Future<List<PatrolSchedule>> generateAutoSchedule({
    required String siteId,
    required AutoScheduleConfig config,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<PatrolSchedule> assignManualShift({
    required String siteId,
    required String officerId,
    String? templateId,
    required String shiftName,
    required DateTime shiftDate,
    required DateTime startsAt,
    required DateTime endsAt,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<void> updateScheduleStatus({
    required String scheduleId,
    required ScheduleStatus status,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<void> deleteSchedule(String scheduleId) =>
      Future.error(_notConfiguredFailure);

  @override
  Stream<List<ShiftSwap>> watchShiftSwaps(String siteId) =>
      Stream.value(const <ShiftSwap>[]);

  @override
  Future<ShiftSwap> requestShiftSwap({
    required String siteId,
    required String scheduleId,
    required String targetOfficerId,
    String? targetScheduleId,
    required String reason,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<ShiftSwap> respondShiftSwap({
    required String swapId,
    required bool accept,
  }) => Future.error(_notConfiguredFailure);

  @override
  Stream<List<ShiftHandover>> watchHandovers(String siteId) =>
      Stream.value(const <ShiftHandover>[]);

  @override
  Future<ShiftHandover> submitHandover({
    required String siteId,
    String? fromScheduleId,
    required String summary,
    String assetStatus = '',
    String? localPhotoPath,
    String? clientEventId,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<ShiftHandover> acknowledgeHandover(String handoverId) =>
      Future.error(_notConfiguredFailure);
}

final scheduleRepositoryProvider = Provider<ScheduleRepository>((ref) {
  if (!Env.isSupabaseConfigured) {
    return const UnconfiguredScheduleRepository();
  }
  try {
    final client = ref.watch(supabaseClientProvider);
    final db = OfflineDatabase();
    final dao = SqfliteOfflineQueueDao(db);
    final monitor = ref.watch(connectivityMonitorProvider);
    ref.onDispose(() async {
      await dao.dispose();
      await db.close();
    });
    return SupabaseScheduleRepository(
      client: client,
      queueStore: dao,
      connectivityMonitor: monitor,
    );
  } on ConfigurationFailure {
    return const UnconfiguredScheduleRepository();
  }
});

/// Immutable month query key for [siteMonthSchedulesProvider].
class ScheduleMonthKey {
  const ScheduleMonthKey({
    required this.siteId,
    required this.year,
    required this.month,
  });

  final String siteId;
  final int year;
  final int month;

  /// Pads 7 days before and after month boundaries so weekly/adjacent calendar cells show markers.
  DateTime get rangeStart =>
      DateTime.utc(year, month, 1).subtract(const Duration(days: 7));

  DateTime get rangeEnd =>
      DateTime.utc(year, month + 1, 0).add(const Duration(days: 7));

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScheduleMonthKey &&
          other.siteId == siteId &&
          other.year == year &&
          other.month == month;

  @override
  int get hashCode => Object.hash(siteId, year, month);
}

final siteShiftTemplatesProvider =
    StreamProvider.family<List<ShiftTemplate>, String>(
      (ref, siteId) =>
          ref.watch(scheduleRepositoryProvider).watchShiftTemplates(siteId),
    );

final siteMonthSchedulesProvider =
    StreamProvider.family<List<PatrolSchedule>, ScheduleMonthKey>(
      (ref, key) => ref
          .watch(scheduleRepositoryProvider)
          .watchSchedules(
            siteId: key.siteId,
            rangeStart: key.rangeStart,
            rangeEnd: key.rangeEnd,
          ),
    );

final siteShiftSwapsProvider = StreamProvider.family<List<ShiftSwap>, String>(
  (ref, siteId) =>
      ref.watch(scheduleRepositoryProvider).watchShiftSwaps(siteId),
);

final siteHandoversProvider =
    StreamProvider.family<List<ShiftHandover>, String>(
      (ref, siteId) =>
          ref.watch(scheduleRepositoryProvider).watchHandovers(siteId),
    );

class ScheduleActionController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<T> _run<T>(Future<T> Function() action) async {
    state = const AsyncLoading();
    try {
      final result = await action();
      state = const AsyncData(null);
      return result;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<ShiftTemplate> saveShiftTemplate({
    String? templateId,
    required String siteId,
    required String name,
    required String startTime,
    required String endTime,
    required bool isOvernight,
    bool isActive = true,
  }) => _run(() async {
    final result = await ref
        .read(scheduleRepositoryProvider)
        .saveShiftTemplate(
          templateId: templateId,
          siteId: siteId,
          name: name,
          startTime: startTime,
          endTime: endTime,
          isOvernight: isOvernight,
          isActive: isActive,
        );
    ref.invalidate(siteShiftTemplatesProvider(siteId));
    return result;
  });

  Future<void> deactivateShiftTemplate({
    required String siteId,
    required String templateId,
  }) => _run(() async {
    await ref
        .read(scheduleRepositoryProvider)
        .deactivateShiftTemplate(templateId);
    ref.invalidate(siteShiftTemplatesProvider(siteId));
  });

  Future<List<PatrolSchedule>> generateAutoSchedule({
    required String siteId,
    required AutoScheduleConfig config,
  }) => _run(() async {
    final result = await ref
        .read(scheduleRepositoryProvider)
        .generateAutoSchedule(siteId: siteId, config: config);
    ref.invalidate(siteMonthSchedulesProvider);
    return result;
  });

  Future<PatrolSchedule> assignManualShift({
    required String siteId,
    required String officerId,
    String? templateId,
    required String shiftName,
    required DateTime shiftDate,
    required DateTime startsAt,
    required DateTime endsAt,
  }) => _run(() async {
    final result = await ref
        .read(scheduleRepositoryProvider)
        .assignManualShift(
          siteId: siteId,
          officerId: officerId,
          templateId: templateId,
          shiftName: shiftName,
          shiftDate: shiftDate,
          startsAt: startsAt,
          endsAt: endsAt,
        );
    ref.invalidate(siteMonthSchedulesProvider);
    return result;
  });

  Future<void> updateScheduleStatus({
    required String scheduleId,
    required ScheduleStatus status,
  }) => _run(() async {
    await ref
        .read(scheduleRepositoryProvider)
        .updateScheduleStatus(scheduleId: scheduleId, status: status);
    ref.invalidate(siteMonthSchedulesProvider);
  });

  Future<void> deleteSchedule(String scheduleId) => _run(() async {
    await ref.read(scheduleRepositoryProvider).deleteSchedule(scheduleId);
    ref.invalidate(siteMonthSchedulesProvider);
  });

  Future<ShiftSwap> requestShiftSwap({
    required String siteId,
    required String scheduleId,
    required String targetOfficerId,
    String? targetScheduleId,
    required String reason,
  }) => _run(() async {
    final result = await ref
        .read(scheduleRepositoryProvider)
        .requestShiftSwap(
          siteId: siteId,
          scheduleId: scheduleId,
          targetOfficerId: targetOfficerId,
          targetScheduleId: targetScheduleId,
          reason: reason,
        );
    ref.invalidate(siteShiftSwapsProvider(siteId));
    return result;
  });

  Future<ShiftSwap> respondShiftSwap({
    required String siteId,
    required String swapId,
    required bool accept,
  }) => _run(() async {
    final result = await ref
        .read(scheduleRepositoryProvider)
        .respondShiftSwap(swapId: swapId, accept: accept);
    ref.invalidate(siteShiftSwapsProvider(siteId));
    ref.invalidate(siteMonthSchedulesProvider);
    return result;
  });

  Future<ShiftHandover> submitHandover({
    required String siteId,
    String? fromScheduleId,
    required String summary,
    String assetStatus = '',
    String? localPhotoPath,
  }) => _run(() async {
    final result = await ref
        .read(scheduleRepositoryProvider)
        .submitHandover(
          siteId: siteId,
          fromScheduleId: fromScheduleId,
          summary: summary,
          assetStatus: assetStatus,
          localPhotoPath: localPhotoPath,
        );
    ref.invalidate(siteHandoversProvider(siteId));
    return result;
  });

  Future<ShiftHandover> acknowledgeHandover({
    required String siteId,
    required String handoverId,
  }) => _run(() async {
    final result = await ref
        .read(scheduleRepositoryProvider)
        .acknowledgeHandover(handoverId);
    ref.invalidate(siteHandoversProvider(siteId));
    return result;
  });
}

final scheduleActionControllerProvider =
    NotifierProvider<ScheduleActionController, AsyncValue<void>>(
      ScheduleActionController.new,
    );

extension ScheduleStatusMeta on ScheduleStatus {
  String get labelId => switch (this) {
    ScheduleStatus.scheduled => 'Terjadwal',
    ScheduleStatus.completed => 'Selesai',
    ScheduleStatus.absent => 'Absen',
    ScheduleStatus.swapped => 'Ditukar',
  };

  IconData get icon => switch (this) {
    ScheduleStatus.scheduled => Icons.schedule_outlined,
    ScheduleStatus.completed => Icons.check_circle_outline,
    ScheduleStatus.absent => Icons.person_off_outlined,
    ScheduleStatus.swapped => Icons.swap_horiz_rounded,
  };

  StatusTone get tone => switch (this) {
    ScheduleStatus.scheduled => StatusTone.flagged,
    ScheduleStatus.completed => StatusTone.verified,
    ScheduleStatus.absent => StatusTone.rejected,
    ScheduleStatus.swapped => StatusTone.offline,
  };
}

extension SwapStatusMeta on SwapStatus {
  String get labelId => switch (this) {
    SwapStatus.pending => 'Menunggu',
    SwapStatus.accepted => 'Diterima',
    SwapStatus.rejected => 'Ditolak',
    SwapStatus.expired => 'Kedaluwarsa',
    SwapStatus.adminOverridden => 'Disesuaikan Pengurus',
  };

  IconData get icon => switch (this) {
    SwapStatus.pending => Icons.hourglass_top_rounded,
    SwapStatus.accepted => Icons.check_circle_outline,
    SwapStatus.rejected => Icons.cancel_outlined,
    SwapStatus.expired => Icons.timer_off_outlined,
    SwapStatus.adminOverridden => Icons.admin_panel_settings_outlined,
  };

  StatusTone get tone => switch (this) {
    SwapStatus.pending => StatusTone.flagged,
    SwapStatus.accepted => StatusTone.verified,
    SwapStatus.rejected => StatusTone.rejected,
    SwapStatus.expired => StatusTone.offline,
    SwapStatus.adminOverridden => StatusTone.verified,
  };
}

const List<String> indonesianMonths = <String>[
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

const List<String> indonesianWeekdaysShort = <String>[
  'Sen',
  'Sel',
  'Rab',
  'Kam',
  'Jum',
  'Sab',
  'Min',
];

String formatIndonesianMonthYear(DateTime date) =>
    '${indonesianMonths[date.month - 1]} ${date.year}';

String formatIndonesianDate(DateTime date) =>
    '${date.day} ${indonesianMonths[date.month - 1]} ${date.year}';

String formatWibTimeRange(DateTime startsAt, DateTime endsAt) {
  final startWib = startsAt.toUtc().add(const Duration(hours: 7));
  final endWib = endsAt.toUtc().add(const Duration(hours: 7));
  String hhmm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  return '${hhmm(startWib)} - ${hhmm(endWib)} WIB';
}

bool isSameCalendarDate(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Multi-officer crew shift group rendered as a single V3 roster card.
class ShiftCrewGroup {
  const ShiftCrewGroup({
    required this.shiftName,
    required this.startsAt,
    required this.endsAt,
    required this.assignments,
  });

  final String shiftName;
  final DateTime startsAt;
  final DateTime endsAt;
  final List<PatrolSchedule> assignments;
}

/// Groups same-day shift rows sharing `(shiftName, startsAt, endsAt)` into crew cards.
List<ShiftCrewGroup> groupSchedulesByShiftCrew(List<PatrolSchedule> daySchedules) {
  final buckets = <String, List<PatrolSchedule>>{};
  for (final s in daySchedules) {
    final key =
        '${s.shiftName}|${s.startsAt.toUtc().millisecondsSinceEpoch}|${s.endsAt.toUtc().millisecondsSinceEpoch}';
    buckets.putIfAbsent(key, () => <PatrolSchedule>[]).add(s);
  }
  final groups = buckets.values
      .map(
        (list) => ShiftCrewGroup(
          shiftName: list.first.shiftName,
          startsAt: list.first.startsAt,
          endsAt: list.first.endsAt,
          assignments: List<PatrolSchedule>.unmodifiable(list),
        ),
      )
      .toList(growable: false);
  groups.sort((a, b) => a.startsAt.compareTo(b.startsAt));
  return groups;
}

/// Evaluates whether [officerId] is currently in the 15-30 minute end-of-shift Buku Mutasi window.
({PatrolSchedule? activeShift, int? minutesRemaining, bool isInHandoverComposeWindow})
evaluateHandoverWindowForOfficer({
  required List<PatrolSchedule> schedules,
  required String officerId,
  required DateTime nowUtc,
}) {
  final now = nowUtc.toUtc();
  for (final s in schedules) {
    if (s.officerId != officerId || s.status != ScheduleStatus.scheduled) {
      continue;
    }
    final start = s.startsAt.toUtc();
    final end = s.endsAt.toUtc();
    if (!now.isBefore(start) && !now.isAfter(end.add(const Duration(minutes: 10)))) {
      final mins = end.difference(now).inMinutes;
      return (
        activeShift: s,
        minutesRemaining: mins,
        isInHandoverComposeWindow: mins >= 0 && mins <= 30,
      );
    }
  }
  return (activeShift: null, minutesRemaining: null, isInHandoverComposeWindow: false);
}

/// Snapshot of an Officer's active, recently completed, and upcoming shift gate state.
@immutable
class OfficerShiftGateState {
  const OfficerShiftGateState({
    this.activeShift,
    this.recentlyCompletedShift,
    this.nextUpcomingShift,
  });

  final PatrolSchedule? activeShift;
  final PatrolSchedule? recentlyCompletedShift;
  final PatrolSchedule? nextUpcomingShift;

  bool get canCheckIn => activeShift != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OfficerShiftGateState &&
          other.activeShift == activeShift &&
          other.recentlyCompletedShift == recentlyCompletedShift &&
          other.nextUpcomingShift == nextUpcomingShift;

  @override
  int get hashCode =>
      Object.hash(activeShift, recentlyCompletedShift, nextUpcomingShift);
}

/// Pure shift-gate evaluator aligned with server-side `submit_patrol_checkin` rules.
OfficerShiftGateState evaluateOfficerShiftGate({
  required List<PatrolSchedule> schedules,
  required String officerId,
  required DateTime nowUtc,
}) {
  final normalizedId = officerId.trim();
  if (normalizedId.isEmpty) {
    return const OfficerShiftGateState();
  }
  final now = nowUtc.toUtc();
  final own = schedules
      .where((s) => s.officerId == normalizedId)
      .toList(growable: true)
    ..sort((a, b) {
      final byStart = a.startsAt.toUtc().compareTo(b.startsAt.toUtc());
      if (byStart != 0) return byStart;
      return a.endsAt.toUtc().compareTo(b.endsAt.toUtc());
    });

  PatrolSchedule? activeShift;
  for (final s in own) {
    if (s.status != ScheduleStatus.scheduled) continue;
    final openAt = s.startsAt.toUtc().subtract(const Duration(minutes: 30));
    final closeAt = s.endsAt.toUtc().add(const Duration(minutes: 30));
    if (!now.isBefore(openAt) && !now.isAfter(closeAt)) {
      activeShift = s;
      break;
    }
  }

  PatrolSchedule? recentlyCompletedShift;
  if (activeShift == null) {
    for (final s in own) {
      if (s.status != ScheduleStatus.completed) continue;
      final openAt = s.startsAt.toUtc().subtract(const Duration(minutes: 30));
      final closeAt = s.endsAt.toUtc().add(const Duration(minutes: 60));
      if (!now.isBefore(openAt) && !now.isAfter(closeAt)) {
        final candidateTs = (s.updatedAt ?? s.endsAt).toUtc();
        final currentTs =
            (recentlyCompletedShift?.updatedAt ?? recentlyCompletedShift?.endsAt)
                ?.toUtc();
        if (currentTs == null || candidateTs.isAfter(currentTs)) {
          recentlyCompletedShift = s;
        }
      }
    }
  }

  PatrolSchedule? nextUpcomingShift;
  for (final s in own) {
    if (s.status != ScheduleStatus.scheduled) continue;
    final openAt = s.startsAt.toUtc().subtract(const Duration(minutes: 30));
    if (openAt.isAfter(now)) {
      nextUpcomingShift = s;
      break;
    }
  }

  return OfficerShiftGateState(
    activeShift: activeShift,
    recentlyCompletedShift: recentlyCompletedShift,
    nextUpcomingShift: nextUpcomingShift,
  );
}

typedef UtcClock = DateTime Function();

/// Injectable UTC clock for deterministic shift gate evaluation in tests.
final scheduleClockProvider = Provider<UtcClock>(
  (ref) => () => DateTime.now().toUtc(),
);

/// Auto-disposing 30-second ticker cancelled synchronously when listeners detach or scope disposes.
final officerShiftGateTickerProvider = StreamProvider.autoDispose<int>((ref) {
  final controller = StreamController<int>();
  var tick = 0;
  Timer? timer;

  void startTimer() {
    timer?.cancel();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!controller.isClosed) {
        tick += 1;
        controller.add(tick);
      }
    });
  }

  controller.add(tick);
  startTimer();

  ref.onCancel(() {
    timer?.cancel();
    timer = null;
  });
  ref.onResume(() {
    if (!controller.isClosed) {
      startTimer();
    }
  });
  ref.onDispose(() {
    timer?.cancel();
    timer = null;
    unawaited(controller.close());
  });
  return controller.stream;
});

/// Strictly evaluates whether the signed-in Officer has an active shift for [siteId].
final officerShiftGateProvider =
    Provider.autoDispose.family<OfficerShiftGateState, String>((ref, siteId) {
      ref.watch(officerShiftGateTickerProvider);
      final nowUtc = ref.watch(scheduleClockProvider)().toUtc();
      final activeMembership = ref.watch(activeMembershipProvider);
      final sessionUser = ref.watch(authSessionProvider).asData?.value;
      final officerId =
          (activeMembership != null && activeMembership.site.id == siteId)
          ? activeMembership.membership.userId
          : (sessionUser?.id ?? activeMembership?.membership.userId ?? '');

      final monthKey = ScheduleMonthKey(
        siteId: siteId,
        year: nowUtc.year,
        month: nowUtc.month,
      );
      final schedules =
          ref.watch(siteMonthSchedulesProvider(monthKey)).asData?.value ??
          const <PatrolSchedule>[];

      return evaluateOfficerShiftGate(
        schedules: schedules,
        officerId: officerId,
        nowUtc: nowUtc,
      );
    });
