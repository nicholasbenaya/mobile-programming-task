import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Borderless V3 crew roster card supporting single or multi-officer shifts (`officersPerShift >= 2`).
class ScheduleRosterCard extends StatelessWidget {
  const ScheduleRosterCard({
    super.key,
    required this.schedule,
    required this.role,
    required this.isOwnShift,
    this.crewAssignments,
    this.currentUserId,
    this.onRequestSwap,
    this.onMarkCompleted,
    this.onMarkAbsent,
    this.onDelete,
    this.onRequestSwapFor,
    this.onMarkCompletedFor,
    this.onMarkAbsentFor,
    this.onDeleteFor,
  });

  final PatrolSchedule schedule;
  final List<PatrolSchedule>? crewAssignments;
  final SiteRole role;
  final bool isOwnShift;
  final String? currentUserId;
  final VoidCallback? onRequestSwap;
  final VoidCallback? onMarkCompleted;
  final VoidCallback? onMarkAbsent;
  final VoidCallback? onDelete;
  final ValueChanged<PatrolSchedule>? onRequestSwapFor;
  final ValueChanged<PatrolSchedule>? onMarkCompletedFor;
  final ValueChanged<PatrolSchedule>? onMarkAbsentFor;
  final ValueChanged<PatrolSchedule>? onDeleteFor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final items = (crewAssignments != null && crewAssignments!.isNotEmpty)
        ? crewAssignments!
        : <PatrolSchedule>[schedule];

    return Padding(
      padding: const EdgeInsets.only(bottom: CivicTokens.spaceSm),
      child: Material(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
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
                        Text(schedule.shiftName, style: textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          formatWibTimeRange(schedule.startsAt, schedule.endsAt),
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.inkSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge.custom(
                    label: items.length > 1
                        ? 'Regu ${items.length} Petugas'
                        : schedule.status.labelId,
                    icon: items.length > 1 ? Icons.groups_outlined : schedule.status.icon,
                    tone: items.length > 1 ? StatusTone.verified : schedule.status.tone,
                    compact: true,
                  ),
                ],
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              for (var i = 0; i < items.length; i++) ...[
                _buildOfficerRow(context, tokens, textTheme, items[i], showDivider: i > 0),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOfficerRow(
    BuildContext context,
    CivicTokens tokens,
    TextTheme textTheme,
    PatrolSchedule item, {
    required bool showDivider,
  }) {
    final ownsItem = currentUserId != null ? item.officerId == currentUserId : isOwnShift;
    final swapCb = onRequestSwapFor != null ? () => onRequestSwapFor!(item) : onRequestSwap;
    final doneCb = onMarkCompletedFor != null ? () => onMarkCompletedFor!(item) : onMarkCompleted;
    final absentCb = onMarkAbsentFor != null ? () => onMarkAbsentFor!(item) : onMarkAbsent;
    final deleteCb = onDeleteFor != null ? () => onDeleteFor!(item) : onDelete;

    return Padding(
      padding: EdgeInsets.only(top: showDivider ? CivicTokens.spaceSm : 0),
      child: Material(
        color: tokens.surfaceSubtle,
        borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
        child: Padding(
          padding: const EdgeInsets.all(CivicTokens.spaceMd),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.person_outline_rounded, size: 18, color: tokens.brandPrimary),
                  const SizedBox(width: CivicTokens.spaceSm),
                  Expanded(
                    child: Text(
                      item.officerName ?? 'Petugas Patroli',
                      style: textTheme.titleSmall,
                    ),
                  ),
                  StatusBadge.custom(
                    label: item.status.labelId,
                    icon: item.status.icon,
                    tone: item.status.tone,
                    compact: true,
                  ),
                ],
              ),
              if (role == SiteRole.officer &&
                  ownsItem &&
                  item.status == ScheduleStatus.scheduled &&
                  swapCb != null) ...[
                const SizedBox(height: CivicTokens.spaceSm),
                OutlinedButton.icon(
                  onPressed: swapCb,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('Ajukan Tukar Jaga'),
                ),
              ] else if (role == SiteRole.admin) ...[
                const SizedBox(height: CivicTokens.spaceXs),
                Wrap(
                  spacing: CivicTokens.spaceSm,
                  runSpacing: CivicTokens.spaceXs,
                  children: [
                    if (item.status != ScheduleStatus.completed && doneCb != null)
                      TextButton.icon(
                        onPressed: doneCb,
                        icon: const Icon(Icons.check_circle_outline, size: 18),
                        label: const Text('Tandai Selesai'),
                      ),
                    if (item.status != ScheduleStatus.absent && absentCb != null)
                      TextButton.icon(
                        onPressed: absentCb,
                        icon: const Icon(Icons.person_off_outlined, size: 18),
                        label: const Text('Tandai Absen'),
                      ),
                    if (deleteCb != null)
                      TextButton.icon(
                        onPressed: deleteCb,
                        icon: Icon(Icons.delete_outline, size: 18, color: tokens.statusEmergencyText),
                        label: Text('Hapus', style: TextStyle(color: tokens.statusEmergencyText)),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
