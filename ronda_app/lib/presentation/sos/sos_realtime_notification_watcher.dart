import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/data/services/push_notification_service.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/providers/sos_providers.dart';

typedef _SosNotifyCallback = void Function({
  required String dedupeKey,
  required String title,
  required String body,
  bool playSiren,
  bool stopSiren,
});

/// Watches site-scoped active and historical SOS streams to trigger Firebase-independent
/// local alarm notifications with initial-snapshot anti-spam and transition deduplication.
class SosRealtimeNotificationWatcher extends ConsumerStatefulWidget {
  const SosRealtimeNotificationWatcher({
    super.key,
    required this.activeMembership,
  });

  final SiteMembershipWithSite activeMembership;

  @override
  ConsumerState<SosRealtimeNotificationWatcher> createState() =>
      _SosRealtimeNotificationWatcherState();
}

class _SosRealtimeNotificationWatcherState
    extends ConsumerState<SosRealtimeNotificationWatcher> {
  @override
  void initState() {
    super.initState();
    _bindNotificationRouting();
  }

  @override
  void didUpdateWidget(covariant SosRealtimeNotificationWatcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeMembership.site.id != widget.activeMembership.site.id ||
        oldWidget.activeMembership.membership.userId !=
            widget.activeMembership.membership.userId) {
      _bindNotificationRouting();
    }
  }

  void _bindNotificationRouting() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref
            .read(pushNotificationServiceProvider)
            .initialize(
              sosRepository: ref.read(sosRepositoryProvider),
              onOpenSosRoute: (route) {
                if (!mounted) return;
                GoRouter.maybeOf(context)?.go(route);
              },
            ),
      );
    });
  }

  SosSnapshotState _toSnapshot(SosEvent sos) => (
    status: sos.status,
    isEscalated: sos.isEscalated,
    broadcastAt: sos.broadcastToResidentsAt,
  );

  void _ingestEvents({
    required List<SosEvent> events,
    required bool isInitialEmission,
    required SosNotificationSessionStore store,
    required PushNotificationService pushService,
    required String siteName,
    required String currentUserId,
    required SiteRole role,
  }) {
    for (final sos in events) {
      final current = _toSnapshot(sos);
      final previous = store.snapshot[sos.id];

      if (isInitialEmission && previous == null) {
        store.snapshot[sos.id] = current;
        continue;
      }

      store.snapshot[sos.id] = current;
      _evaluateTransition(
        sos: sos,
        previous: previous,
        current: current,
        store: store,
        pushService: pushService,
        siteName: siteName,
        currentUserId: currentUserId,
        role: role,
      );
    }
  }

  void _evaluateTransition({
    required SosEvent sos,
    required SosSnapshotState? previous,
    required SosSnapshotState current,
    required SosNotificationSessionStore store,
    required PushNotificationService pushService,
    required String siteName,
    required String currentUserId,
    required SiteRole role,
  }) {
    final reporter = (sos.reporterName?.trim().isNotEmpty ?? false)
        ? sos.reporterName!.trim()
        : 'Warga Wilayah';
    final loc = sos.addressNote.trim().isNotEmpty
        ? ' (${sos.addressNote.trim()})'
        : '';
    final responder = (sos.responderName?.trim().isNotEmpty ?? false)
        ? sos.responderName!.trim()
        : 'Petugas Jaga';
    final isUpdateAudience =
        role.isStaff ||
        sos.reporterId == currentUserId ||
        sos.isBroadcastToResidents;

    void notify({
      required String dedupeKey,
      required String title,
      required String body,
      bool playSiren = false,
      bool stopSiren = false,
    }) {
      if (!store.deliveredTransitions.add(dedupeKey)) return;
      if (stopSiren) {
        unawaited(pushService.stopNativeSosSiren());
      }
      unawaited(
        pushService.showLocalSosNotification(
          sosId: sos.id,
          dedupeKey: dedupeKey,
          title: title,
          body: body,
          playSiren: playSiren,
        ),
      );
    }

    if (previous == null) {
      // Ignore previously unseen rows that arrive already terminal from history.
      if (!sos.isActive) return;
      if (sos.status == SosStatus.open) {
        if (sos.reporterId == currentUserId) return;
        if (!role.isStaff && !sos.isBroadcastToResidents) return;
        final key = PushNotificationService.buildSosDedupeKey(
          sosId: sos.id,
          statusValue: sos.status.value,
          isEscalated: sos.isEscalated,
        );
        if (sos.isEscalated) {
          notify(
            dedupeKey: key,
            title: 'ESKALASI DARURAT SOS: ${sos.category.labelId}',
            body:
                '$reporter$loc di $siteName membutuhkan bantuan segera (siaran radius ${sos.broadcastRadiusMeters} m).',
            playSiren: true,
          );
        } else if (sos.isBroadcastToResidents) {
          notify(
            dedupeKey: key,
            title: 'DARURAT MASSAL: ${sos.category.labelId}',
            body:
                '$reporter$loc di $siteName memicu alarm darurat massal (radius ${sos.broadcastRadiusMeters} m).',
            playSiren: true,
          );
        } else {
          notify(
            dedupeKey: key,
            title: 'DARURAT SOS BARU: ${sos.category.labelId}',
            body:
                '$reporter$loc di $siteName memicu panggilan darurat petugas jaga.',
            playSiren: true,
          );
        }
        return;
      }

      if (isUpdateAudience) {
        _notifyHandlingStatus(sos: sos, reporter: reporter, loc: loc, responder: responder, notify: notify);
      }
      return;
    }

    if (sos.isActive) {
      final becameEscalated = !previous.isEscalated && current.isEscalated;
      final becameBroadcast = previous.broadcastAt == null && current.broadcastAt != null;
      if (becameEscalated) {
        final broadcastKey = PushNotificationService.buildSosDedupeKey(
          sosId: sos.id,
          statusValue: sos.status.value,
          isEscalated: true,
          isBroadcastTransition: true,
        );
        store.deliveredTransitions.add(broadcastKey);
        notify(
          dedupeKey: PushNotificationService.buildSosDedupeKey(
            sosId: sos.id,
            statusValue: sos.status.value,
            isEscalated: true,
          ),
          title: 'ESKALASI DARURAT SOS: ${sos.category.labelId}',
          body:
              'Panggilan darurat dari $reporter$loc belum tertangani penuh dan disiarkan ke radius ${sos.broadcastRadiusMeters} m.',
          playSiren: true,
        );
      } else if (becameBroadcast) {
        notify(
          dedupeKey: PushNotificationService.buildSosDedupeKey(
            sosId: sos.id,
            statusValue: sos.status.value,
            isEscalated: sos.isEscalated,
            isBroadcastTransition: true,
          ),
          title: 'SIARAN DARURAT WARGA ${sos.broadcastRadiusMeters} M: ${sos.category.labelId}',
          body:
              'Petugas menyiarkan peringatan darurat untuk lokasi $reporter$loc dalam radius ${sos.broadcastRadiusMeters} m.',
          playSiren: true,
        );
      }
    }

    if (previous.status == current.status || !isUpdateAudience) return;

    if (current.status == SosStatus.acknowledged || current.status == SosStatus.onScene) {
      _notifyHandlingStatus(sos: sos, reporter: reporter, loc: loc, responder: responder, notify: notify);
      return;
    }

    final closureKey = PushNotificationService.buildSosDedupeKey(
      sosId: sos.id,
      statusValue: sos.status.value,
      isEscalated: sos.isEscalated,
    );
    if (current.status == SosStatus.resolved) {
      final note = sos.resolutionNote?.trim() ?? '';
      notify(
        dedupeKey: closureKey,
        title: 'INSIDEN SOS SELESAI: ${sos.category.labelId}',
        body: note.isNotEmpty
            ? 'Penanganan darurat di lokasi $reporter$loc dinyatakan Selesai. Catatan: $note'
            : 'Penanganan darurat di lokasi $reporter$loc dinyatakan Selesai.',
        stopSiren: true,
      );
    } else if (current.status == SosStatus.cancelledFalseAlarm) {
      final reason = sos.cancelReason?.trim() ?? '';
      notify(
        dedupeKey: closureKey,
        title: 'INSIDEN SOS DIBATALKAN: ${sos.category.labelId}',
        body: reason.isNotEmpty
            ? 'Panggilan darurat dari $reporter$loc telah Dibatalkan. Alasan: $reason'
            : 'Panggilan darurat dari $reporter$loc telah Dibatalkan.',
        stopSiren: true,
      );
    }
  }

  void _notifyHandlingStatus({
    required SosEvent sos,
    required String reporter,
    required String loc,
    required String responder,
    required _SosNotifyCallback notify,
  }) {
    final key = PushNotificationService.buildSosDedupeKey(
      sosId: sos.id,
      statusValue: sos.status.value,
      isEscalated: sos.isEscalated,
    );
    if (sos.status == SosStatus.acknowledged) {
      notify(
        dedupeKey: key,
        title: 'STATUS SOS: Menuju Lokasi (${sos.category.labelId})',
        body: '$responder sedang menuju lokasi darurat $reporter$loc.',
        stopSiren: true,
      );
    } else if (sos.status == SosStatus.onScene) {
      notify(
        dedupeKey: key,
        title: 'STATUS SOS: Di Lokasi (${sos.category.labelId})',
        body: '$responder sudah tiba di lokasi darurat $reporter$loc.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final site = widget.activeMembership.site;
    final membership = widget.activeMembership.membership;
    final store = ref.watch(sosNotificationSessionStoreProvider);
    final pushService = ref.watch(pushNotificationServiceProvider);
    final activeAsync = ref.watch(activeSosEventsProvider(site.id));
    final historyAsync = ref.watch(sosHistoryProvider(site.id));

    store.ensureScope(siteId: site.id, userId: membership.userId);

    if (!activeAsync.isLoading && activeAsync.hasValue) {
      final isInitial = !store.activeSeeded;
      store.activeSeeded = true;
      _ingestEvents(
        events: activeAsync.requireValue,
        isInitialEmission: isInitial,
        store: store,
        pushService: pushService,
        siteName: site.name,
        currentUserId: membership.userId,
        role: membership.role,
      );
    }

    if (!historyAsync.isLoading && historyAsync.hasValue) {
      final isInitial = !store.historySeeded;
      store.historySeeded = true;
      _ingestEvents(
        events: historyAsync.requireValue,
        isInitialEmission: isInitial,
        store: store,
        pushService: pushService,
        siteName: site.name,
        currentUserId: membership.userId,
        role: membership.role,
      );
    }

    return const SizedBox.shrink();
  }
}
