import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// Pinned emergency banner rendered across Admin and Officer shells only when an SOS is active.
class ActiveSosBanner extends ConsumerWidget {
  const ActiveSosBanner({
    super.key,
    required this.siteId,
    required this.role,
  });

  final String siteId;
  final SiteRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!role.isStaff) {
      return const SizedBox.shrink();
    }

    final activeList = ref.watch(activeSosEventsProvider(siteId)).asData?.value;
    if (activeList == null || activeList.isEmpty) {
      return const SizedBox.shrink();
    }

    final primarySos = activeList.first;
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: tokens.statusEmergency,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: CivicTokens.spaceLg,
          vertical: CivicTokens.spaceSm,
        ),
        child: Row(
          children: [
            Icon(
              Icons.emergency_rounded,
              color: tokens.onStatusEmergency,
              size: 22,
            ),
            const SizedBox(width: CivicTokens.spaceSm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    primarySos.isEscalated
                        ? 'ESKALASI SOS: ${primarySos.category.labelId}'
                        : 'DARURAT SOS AKTIF: ${primarySos.category.labelId}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelLarge?.copyWith(
                      color: tokens.onStatusEmergency,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${primarySos.reporterName ?? 'Warga'} · ${primarySos.status.labelId}${activeList.length > 1 ? ' (+${activeList.length - 1} lainnya)' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.onStatusEmergency.withValues(alpha: 0.92),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: CivicTokens.spaceSm),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: tokens.onStatusEmergency,
                side: BorderSide(color: tokens.onStatusEmergency),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              ),
              onPressed: () => context.go(AppRoutes.sosDetail(primarySos.id)),
              child: const Text('Buka Pelacak'),
            ),
          ],
        ),
      ),
    );
  }
}
