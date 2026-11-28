import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/services/shift_collision_rules.dart';

/// Unpersisted shift assignment produced by [AutoSchedulerService].
class GeneratedShiftDraft {
  const GeneratedShiftDraft({
    required this.siteId,
    required this.officerId,
    required this.templateId,
    required this.shiftName,
    required this.shiftDate,
    required this.startsAt,
    required this.endsAt,
  });

  final String siteId;
  final String officerId;
  final String templateId;
  final String shiftName;
  final DateTime shiftDate;
  final DateTime startsAt;
  final DateTime endsAt;

  Map<String, dynamic> toInsertMap() {
    final yyyy = shiftDate.year.toString().padLeft(4, '0');
    final mm = shiftDate.month.toString().padLeft(2, '0');
    final dd = shiftDate.day.toString().padLeft(2, '0');
    return <String, dynamic>{
      'site_id': siteId,
      'officer_id': officerId,
      'template_id': templateId,
      'shift_name': shiftName,
      'shift_date': '$yyyy-$mm-$dd',
      'starts_at': startsAt.toUtc().toIso8601String(),
      'ends_at': endsAt.toUtc().toIso8601String(),
      'status': ScheduleStatus.scheduled.value,
    };
  }
}

/// Fair, collision-safe patrol auto-scheduler supporting configurable active/rest cycles
/// (default 5 active + 1 rest) and overnight shift windows.
abstract final class AutoSchedulerService {
  /// Generates collision-free shift drafts across `[config.startDate..config.endDate]`.
  static List<GeneratedShiftDraft> generate({
    required String siteId,
    required AutoScheduleConfig config,
    Iterable<PatrolSchedule> existingSchedules = const <PatrolSchedule>[],
    Duration timezoneOffset = const Duration(hours: 7),
  }) {
    final officers = _deduplicateIds(config.officerIds);
    if (officers.isEmpty) {
      throw const ValidationFailure(
        message: 'Pilih minimal satu petugas patroli untuk membuat jadwal otomatis.',
        code: 'SCHED_NO_OFFICERS',
      );
    }

    final activeTemplates = config.templates
        .where((t) => t.isActive)
        .toList(growable: false);
    if (activeTemplates.isEmpty) {
      throw const ValidationFailure(
        message: 'Tambahkan minimal satu template shift aktif sebelum menjadwalkan.',
        code: 'SCHED_NO_TEMPLATES',
      );
    }

    final startDay = DateTime.utc(
      config.startDate.year,
      config.startDate.month,
      config.startDate.day,
    );
    final endDay = DateTime.utc(
      config.endDate.year,
      config.endDate.month,
      config.endDate.day,
    );
    if (endDay.isBefore(startDay)) {
      throw const ValidationFailure(
        message: 'Tanggal selesai harus sama atau setelah tanggal mulai.',
        code: 'SCHED_INVALID_RANGE',
      );
    }
    if (config.workDaysPerCycle < 1 || config.restDaysPerCycle < 0) {
      throw const ValidationFailure(
        message: 'Rasio hari kerja minimal 1 dan hari libur tidak boleh negatif.',
        code: 'SCHED_INVALID_CYCLE',
      );
    }
    if (config.officersPerShift < 1) {
      throw const ValidationFailure(
        message: 'Jumlah petugas per shift minimal 1.',
        code: 'SCHED_INVALID_SLOTS',
      );
    }

    final cycleLength = config.workDaysPerCycle + config.restDaysPerCycle;
    final assignedCounts = <String, int>{
      for (final officerId in officers) officerId: 0,
    };
    final occupiedSchedules = <PatrolSchedule>[...existingSchedules];
    final drafts = <GeneratedShiftDraft>[];

    final totalDays = endDay.difference(startDay).inDays + 1;
    var syntheticIdCounter = 0;

    for (var dayIndex = 0; dayIndex < totalDays; dayIndex++) {
      final shiftDate = startDay.add(Duration(days: dayIndex));
      final scheduledToday = <String>{
        for (final existing in occupiedSchedules)
          if (existing.siteId == siteId &&
              existing.status.countsForCollision &&
              existing.shiftDate.year == shiftDate.year &&
              existing.shiftDate.month == shiftDate.month &&
              existing.shiftDate.day == shiftDate.day)
            existing.officerId,
      };

      for (var templateIndex = 0;
          templateIndex < activeTemplates.length;
          templateIndex++) {
        final template = activeTemplates[templateIndex];
        final window = _resolveShiftWindow(
          shiftDate: shiftDate,
          template: template,
          timezoneOffset: timezoneOffset,
        );

        for (var slot = 0; slot < config.officersPerShift; slot++) {
          final chosenOfficer = _selectBestOfficer(
            siteId: siteId,
            officers: officers,
            assignedCounts: assignedCounts,
            scheduledToday: scheduledToday,
            dayIndex: dayIndex,
            templateIndex: templateIndex,
            slot: slot,
            cycleLength: cycleLength,
            workDaysPerCycle: config.workDaysPerCycle,
            startsAt: window.startsAt,
            endsAt: window.endsAt,
            occupiedSchedules: occupiedSchedules,
          );

          if (chosenOfficer == null) {
            continue;
          }

          final draft = GeneratedShiftDraft(
            siteId: siteId,
            officerId: chosenOfficer,
            templateId: template.id,
            shiftName: template.name,
            shiftDate: shiftDate,
            startsAt: window.startsAt,
            endsAt: window.endsAt,
          );
          drafts.add(draft);
          scheduledToday.add(chosenOfficer);
          assignedCounts[chosenOfficer] =
              (assignedCounts[chosenOfficer] ?? 0) + 1;

          occupiedSchedules.add(
            PatrolSchedule(
              id: 'draft-${syntheticIdCounter++}',
              siteId: siteId,
              officerId: chosenOfficer,
              templateId: template.id,
              shiftName: template.name,
              shiftDate: shiftDate,
              startsAt: window.startsAt,
              endsAt: window.endsAt,
              status: ScheduleStatus.scheduled,
              createdAt: shiftDate,
            ),
          );
        }
      }
    }

    return List<GeneratedShiftDraft>.unmodifiable(drafts);
  }

  static String? _selectBestOfficer({
    required String siteId,
    required List<String> officers,
    required Map<String, int> assignedCounts,
    required Set<String> scheduledToday,
    required int dayIndex,
    required int templateIndex,
    required int slot,
    required int cycleLength,
    required int workDaysPerCycle,
    required DateTime startsAt,
    required DateTime endsAt,
    required List<PatrolSchedule> occupiedSchedules,
  }) {
    final eligible = <int>[];

    for (var i = 0; i < officers.length; i++) {
      // Stagger each officer's rest day across the cycle so coverage stays continuous.
      final dayInCycle = (dayIndex + i) % cycleLength;
      if (dayInCycle >= workDaysPerCycle) {
        continue;
      }

      final officerId = officers[i];
      if (ShiftCollisionRules.hasOfficerCollision(
        siteId: siteId,
        officerId: officerId,
        startsAt: startsAt,
        endsAt: endsAt,
        existingSchedules: occupiedSchedules,
      )) {
        continue;
      }
      eligible.add(i);
    }

    if (eligible.isEmpty) {
      return null;
    }

    final rotationOffset = (dayIndex + templateIndex + slot) % officers.length;
    eligible.sort((a, b) {
      final aBusyToday = scheduledToday.contains(officers[a]) ? 1 : 0;
      final bBusyToday = scheduledToday.contains(officers[b]) ? 1 : 0;
      if (aBusyToday != bBusyToday) {
        return aBusyToday.compareTo(bBusyToday);
      }
      final countDiff =
          (assignedCounts[officers[a]] ?? 0).compareTo(assignedCounts[officers[b]] ?? 0);
      if (countDiff != 0) {
        return countDiff;
      }
      final rotA = (a - rotationOffset + officers.length) % officers.length;
      final rotB = (b - rotationOffset + officers.length) % officers.length;
      return rotA.compareTo(rotB);
    });

    return officers[eligible.first];
  }

  static ({DateTime startsAt, DateTime endsAt}) _resolveShiftWindow({
    required DateTime shiftDate,
    required ShiftTemplate template,
    required Duration timezoneOffset,
  }) {
    final startParts = _parseTimeOfDay(template.startTime);
    final endParts = _parseTimeOfDay(template.endTime);

    final localStartAsUtc = DateTime.utc(
      shiftDate.year,
      shiftDate.month,
      shiftDate.day,
      startParts.hour,
      startParts.minute,
    );
    var localEndAsUtc = DateTime.utc(
      shiftDate.year,
      shiftDate.month,
      shiftDate.day,
      endParts.hour,
      endParts.minute,
    );

    if (template.isOvernight || !localEndAsUtc.isAfter(localStartAsUtc)) {
      localEndAsUtc = localEndAsUtc.add(const Duration(days: 1));
    }

    return (
      startsAt: localStartAsUtc.subtract(timezoneOffset),
      endsAt: localEndAsUtc.subtract(timezoneOffset),
    );
  }

  static ({int hour, int minute}) _parseTimeOfDay(String raw) {
    final parts = raw.trim().split(':');
    if (parts.length < 2) {
      throw ValidationFailure(
        message: 'Format jam shift tidak valid: $raw',
        code: 'SCHED_INVALID_TIME',
      );
    }
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      throw ValidationFailure(
        message: 'Format jam shift tidak valid: $raw',
        code: 'SCHED_INVALID_TIME',
      );
    }
    return (hour: hour, minute: minute);
  }

  static List<String> _deduplicateIds(List<String> ids) {
    final seen = <String>{};
    final result = <String>[];
    for (final raw in ids) {
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) {
        result.add(trimmed);
      }
    }
    return result;
  }
}
