import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/presentation/shared/v3_ambient_hero_card.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Concise user-facing Indonesian message explaining why an Officer check-in is blocked.
String officerShiftBlockedMessage(OfficerShiftGateState gate) {
  if (gate.recentlyCompletedShift != null) {
    return 'Shift jaga Anda telah diselesaikan pengurus. Akses check-in pos ditutup.';
  }
  return 'Anda sedang di luar jam tugas shift aktif. Akses check-in pos belum dibuka.';
}

/// Read-only Officer hero card rendered when there is no active SOS and no active shift.
Widget buildOfficerOffDutyHeroCard({
  required V3HeroMood mood,
  required OfficerShiftGateState shiftGate,
}) {
  final isCompleted = shiftGate.recentlyCompletedShift != null;
  return V3AmbientHeroCard(
    mood: mood,
    eyebrowLabel: 'STATUS TUGAS JAGA',
    eyebrowIcon: isCompleted ? Icons.task_alt_rounded : Icons.schedule_outlined,
    trailingBadgeLabel: isCompleted ? 'Shift Selesai' : 'Di Luar Shift',
    title: isCompleted
        ? 'Shift jaga Anda telah ditutup pengurus'
        : 'Anda sedang di luar jam shift aktif',
    subtitle: isCompleted
        ? 'Akses pindai pos ditutup. Pantau wilayah atau isi Buku Mutasi bila diperlukan.'
        : 'Pindai pos patroli aktif otomatis 30 menit sebelum jadwal jaga Anda dimulai.',
  );
}

/// Replaces Officer scan prompts on Home when no active shift is open,
/// while preserving access to unsynced offline check-in queues.
class OfficerOffDutyStatusCard extends StatelessWidget {
  const OfficerOffDutyStatusCard({
    super.key,
    required this.shiftGate,
    required this.pendingOfflineCount,
    required this.onOpenOfflineQueue,
    required this.onOpenSchedule,
  });

  final OfficerShiftGateState shiftGate;
  final int pendingOfflineCount;
  final VoidCallback onOpenOfflineQueue;
  final VoidCallback onOpenSchedule;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final completed = shiftGate.recentlyCompletedShift;
    final nextShift = shiftGate.nextUpcomingShift;
    final isCompleted = completed != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pendingOfflineCount > 0) ...[
          Material(
            color: tokens.statusFlaggedTint,
            borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onOpenOfflineQueue,
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceMd),
                child: Row(
                  children: [
                    Icon(
                      Icons.cloud_off_outlined,
                      size: 18,
                      color: tokens.statusFlagged,
                    ),
                    const SizedBox(width: CivicTokens.spaceSm),
                    Expanded(
                      child: Text(
                        '$pendingOfflineCount check-in tersimpan tanpa sinyal. Ketuk untuk lihat antrean.',
                        style: textTheme.bodySmall?.copyWith(
                          color: tokens.statusFlagged,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: tokens.statusFlagged,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: CivicTokens.spaceMd),
        ],
        Material(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
          child: Padding(
            padding: const EdgeInsets.all(CivicTokens.spaceXl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: StatusBadge.custom(
                    label: isCompleted ? 'Shift Selesai' : 'Di Luar Shift',
                    icon: isCompleted
                        ? Icons.check_circle_outline
                        : Icons.schedule_outlined,
                    tone: isCompleted
                        ? StatusTone.verified
                        : StatusTone.offline,
                    compact: true,
                  ),
                ),
                const SizedBox(height: CivicTokens.spaceMd),
                Text(
                  isCompleted
                      ? 'Shift Jaga Telah Diselesaikan'
                      : 'Di Luar Jam Tugas Shift',
                  style: textTheme.titleLarge,
                ),
                const SizedBox(height: CivicTokens.spaceXs),
                Text(
                  isCompleted
                      ? 'Pengurus wilayah telah menandai ${completed.shiftName} (${formatWibTimeRange(completed.startsAt, completed.endsAt)}) selesai sehingga akses check-in pos ditutup.'
                      : 'Akses pindai pos patroli dibuka 30 menit sebelum jadwal jaga dimulai hingga 30 menit setelah shift berakhir.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: tokens.inkSecondary,
                  ),
                ),
                const SizedBox(height: CivicTokens.spaceMd),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.surfaceSubtle,
                    borderRadius: BorderRadius.circular(
                      CivicTokens.radiusControl,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(CivicTokens.spaceMd),
                    child: nextShift != null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Jadwal Shift Berikutnya',
                                style: textTheme.labelSmall?.copyWith(
                                  color: tokens.inkSecondary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${nextShift.shiftName} · ${formatIndonesianDate(nextShift.shiftDate)}',
                                style: textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                formatWibTimeRange(
                                  nextShift.startsAt,
                                  nextShift.endsAt,
                                ),
                                style: textTheme.bodySmall?.copyWith(
                                  color: tokens.inkSecondary,
                                ),
                              ),
                            ],
                          )
                        : Text(
                            isCompleted
                                ? 'Belum ada jadwal shift berikutnya yang ditetapkan untuk akun Anda.'
                                : 'Belum ada jadwal shift aktif untuk akun Anda saat ini. Periksa kalender regu atau hubungi pengurus wilayah.',
                            style: textTheme.bodySmall?.copyWith(
                              color: tokens.inkSecondary,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: CivicTokens.spaceLg),
                FilledButton.icon(
                  onPressed: onOpenSchedule,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(
                      CivicTokens.minTapTarget,
                      CivicTokens.minTapTarget,
                    ),
                  ),
                  icon: Icon(
                    isCompleted
                        ? Icons.menu_book_outlined
                        : Icons.calendar_month_outlined,
                  ),
                  label: Text(
                    isCompleted
                        ? 'Lihat Jadwal & Buku Mutasi'
                        : 'Lihat Jadwal Regu',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
