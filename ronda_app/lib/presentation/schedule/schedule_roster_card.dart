import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Role-scoped roster card displaying a single shift's officer, WIB time window, status, and actions.
class ScheduleRosterCard extends StatelessWidget {
  const ScheduleRosterCard({
    super.key,
    required this.schedule,
    required this.role,
    required this.isOwnShift,
    required this.onRequestSwap,
    required this.onMarkCompleted,
    required this.onMarkAbsent,
    required this.onDelete,
  });

  final PatrolSchedule schedule;
  final SiteRole role;
  final bool isOwnShift;
  final VoidCallback onRequestSwap;
  final VoidCallback onMarkCompleted;
  final VoidCallback onMarkAbsent;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: CivicTokens.spaceSm),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceMd),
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
                      Text(schedule.shiftName, style: textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        schedule.officerName ?? 'Petugas Patroli',
                        style: textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatWibTimeRange(schedule.startsAt, schedule.endsAt),
                        style: tokens.forensicMono.copyWith(
                          fontSize: 12,
                          color: tokens.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusBadge.custom(
                  label: schedule.status.labelId,
                  icon: schedule.status.icon,
                  tone: schedule.status.tone,
                  compact: true,
                ),
              ],
            ),
            if (role == SiteRole.officer &&
                isOwnShift &&
                schedule.status == ScheduleStatus.scheduled) ...[
              const SizedBox(height: CivicTokens.spaceSm),
              OutlinedButton.icon(
                onPressed: onRequestSwap,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Ajukan Tukar Shift'),
              ),
            ] else if (role == SiteRole.admin) ...[
              const SizedBox(height: CivicTokens.spaceSm),
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceXs,
                children: [
                  if (schedule.status != ScheduleStatus.completed)
                    TextButton.icon(
                      onPressed: onMarkCompleted,
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: const Text('Tandai Selesai'),
                    ),
                  if (schedule.status != ScheduleStatus.absent)
                    TextButton.icon(
                      onPressed: onMarkAbsent,
                      icon: const Icon(Icons.person_off_outlined, size: 18),
                      label: const Text('Tandai Absen'),
                    ),
                  TextButton.icon(
                    onPressed: onDelete,
                    icon: Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: tokens.statusEmergencyText,
                    ),
                    label: Text(
                      'Hapus',
                      style: TextStyle(color: tokens.statusEmergencyText),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
