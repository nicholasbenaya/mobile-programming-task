import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/config/env.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/local/offline_database.dart';
import 'package:ronda_app/data/local/offline_queue_dao.dart';
import 'package:ronda_app/data/remote/supabase_client_provider.dart';
import 'package:ronda_app/data/repositories/supabase_report_repository.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/repositories/report_repository.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/checkin_providers.dart';

/// Safe fallback repository when Supabase env is absent (headless widget tests).
class UnconfiguredReportRepository implements ReportRepository {
  const UnconfiguredReportRepository();

  static const ConfigurationFailure _notConfiguredFailure =
      ConfigurationFailure(
        message: 'Layanan laporan dan lapor mudik belum terhubung ke Supabase.',
        code: 'REPORT_BACKEND_NOT_WIRED',
      );

  @override
  Stream<List<IncidentReport>> watchIncidentReports({
    required String siteId,
    IncidentReportFilter filter = const IncidentReportFilter(),
  }) => Stream.value(const <IncidentReport>[]);

  @override
  Future<IncidentReport> submitIncidentReport({
    required String siteId,
    required IncidentCategory category,
    required String title,
    required String description,
    required String localPhotoPath,
    required double latitude,
    required double longitude,
    bool isAnonymous = false,
    String? clientEventId,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<IncidentReport> updateReportStatus({
    required String reportId,
    required IncidentStatus status,
    String? siteId,
    String? resolutionNote,
    Uint8List? resolutionPhotoBytes,
    String? localResolutionPhotoPath,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<String> createEvidenceSignedUrl(
    String storagePath, {
    int expiresInSeconds = 3600,
  }) => Future.error(_notConfiguredFailure);

  @override
  Stream<List<EmptyHouseWatch>> watchEmptyHouseWatches(String siteId) =>
      Stream.value(const <EmptyHouseWatch>[]);

  @override
  Future<EmptyHouseWatch> createEmptyHouseWatch({
    required String siteId,
    required String houseLabel,
    required double latitude,
    required double longitude,
    required DateTime startDate,
    required DateTime endDate,
    required String emergencyContact,
    String notes = '',
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<EmptyHouseWatch> markResidentReturned(String watchId) =>
      Future.error(_notConfiguredFailure);

  @override
  Future<EmptyHouseWatch> cancelEmptyHouseWatch(String watchId) =>
      Future.error(_notConfiguredFailure);

  @override
  Future<EmptyHouseWatch> reviewEmptyHouseWatch({
    required String watchId,
    required bool approve,
    String note = '',
  }) => Future.error(_notConfiguredFailure);
}

final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  if (!Env.isSupabaseConfigured) {
    return const UnconfiguredReportRepository();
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
    return SupabaseReportRepository(
      client: client,
      queueStore: dao,
      connectivityMonitor: monitor,
    );
  } on ConfigurationFailure {
    return const UnconfiguredReportRepository();
  }
});

/// Immutable value-equality query key for [incidentReportsProvider].
class ReportQueryKey {
  const ReportQueryKey({
    required this.siteId,
    this.status,
    this.category,
  });

  final String siteId;
  final IncidentStatus? status;
  final IncidentCategory? category;

  IncidentReportFilter toFilter() =>
      IncidentReportFilter(status: status, category: category);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportQueryKey &&
          other.siteId == siteId &&
          other.status == status &&
          other.category == category;

  @override
  int get hashCode => Object.hash(siteId, status, category);
}

final incidentReportsProvider =
    StreamProvider.family<List<IncidentReport>, ReportQueryKey>(
      (ref, key) => ref
          .watch(reportRepositoryProvider)
          .watchIncidentReports(siteId: key.siteId, filter: key.toFilter()),
    );

final emptyHouseWatchesProvider =
    StreamProvider.family<List<EmptyHouseWatch>, String>(
      (ref, siteId) =>
          ref.watch(reportRepositoryProvider).watchEmptyHouseWatches(siteId),
    );

final emptyHouseCheckinsProvider =
    FutureProvider.family<List<PatrolCheckin>, String>(
      (ref, watchId) => ref
          .watch(checkinRepositoryProvider)
          .fetchEmptyHouseCheckins(watchId),
    );

/// Cached signed URL resolver for private `patrol-evidence` report photos.
final reportEvidenceSignedUrlProvider =
    FutureProvider.family<String, String>((ref, storagePath) async {
      ref.keepAlive();
      return ref
          .watch(reportRepositoryProvider)
          .createEvidenceSignedUrl(storagePath);
    });

/// V3 5+1 categories shown in Laporan Lingkungan forms and filters.
const List<IncidentCategory> v3IncidentCategories = <IncidentCategory>[
  IncidentCategory.utilitas,
  IncidentCategory.gangguanKetertiban,
  IncidentCategory.orangMencurigakan,
  IncidentCategory.infrastrukturDrainase,
  IncidentCategory.kebersihan,
  IncidentCategory.lainnya,
];

/// Formats incident reporter identity respecting Anonymous mode for Residents vs Staff.
String formatIncidentReporterLabel(
  IncidentReport report, {
  required SiteRole viewerRole,
}) {
  final rawName = report.reporterName?.trim() ?? '';
  if (report.isAnonymous) {
    if (!viewerRole.isStaff) {
      return 'Warga (Anonim)';
    }
    if (rawName.isNotEmpty && rawName != 'Warga (Anonim)') {
      return '$rawName (Anonim ke Warga)';
    }
    return 'Warga (Anonim)';
  }
  return rawName.isNotEmpty ? rawName : 'Warga Wilayah';
}

class ReportActionController extends Notifier<AsyncValue<void>> {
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

  Future<IncidentReport> submitIncidentReport({
    required String siteId,
    required IncidentCategory category,
    required String title,
    required String description,
    required String localPhotoPath,
    required double latitude,
    required double longitude,
    bool isAnonymous = false,
  }) => _run(() async {
    final result = await ref
        .read(reportRepositoryProvider)
        .submitIncidentReport(
          siteId: siteId,
          category: category,
          title: title,
          description: description,
          localPhotoPath: localPhotoPath,
          latitude: latitude,
          longitude: longitude,
          isAnonymous: isAnonymous,
        );
    ref.invalidate(incidentReportsProvider);
    return result;
  });

  Future<IncidentReport> updateReportStatus({
    required String reportId,
    required IncidentStatus status,
    String? siteId,
    String? resolutionNote,
    Uint8List? resolutionPhotoBytes,
    String? localResolutionPhotoPath,
  }) => _run(() async {
    final result = await ref
        .read(reportRepositoryProvider)
        .updateReportStatus(
          reportId: reportId,
          status: status,
          siteId: siteId,
          resolutionNote: resolutionNote,
          resolutionPhotoBytes: resolutionPhotoBytes,
          localResolutionPhotoPath: localResolutionPhotoPath,
        );
    ref.invalidate(incidentReportsProvider);
    return result;
  });

  Future<EmptyHouseWatch> createEmptyHouseWatch({
    required String siteId,
    required String houseLabel,
    required double latitude,
    required double longitude,
    required DateTime startDate,
    required DateTime endDate,
    required String emergencyContact,
    String notes = '',
  }) => _run(() async {
    final result = await ref
        .read(reportRepositoryProvider)
        .createEmptyHouseWatch(
          siteId: siteId,
          houseLabel: houseLabel,
          latitude: latitude,
          longitude: longitude,
          startDate: startDate,
          endDate: endDate,
          emergencyContact: emergencyContact,
          notes: notes,
        );
    ref.invalidate(emptyHouseWatchesProvider(siteId));
    return result;
  });

  Future<EmptyHouseWatch> markResidentReturned({
    required String siteId,
    required String watchId,
  }) => _run(() async {
    final result = await ref
        .read(reportRepositoryProvider)
        .markResidentReturned(watchId);
    ref.invalidate(emptyHouseWatchesProvider(siteId));
    return result;
  });

  Future<EmptyHouseWatch> cancelEmptyHouseWatch({
    required String siteId,
    required String watchId,
  }) => _run(() async {
    final result = await ref
        .read(reportRepositoryProvider)
        .cancelEmptyHouseWatch(watchId);
    ref.invalidate(emptyHouseWatchesProvider(siteId));
    return result;
  });

  Future<EmptyHouseWatch> reviewEmptyHouseWatch({
    required String siteId,
    required String watchId,
    required bool approve,
    String note = '',
  }) => _run(() async {
    final result = await ref
        .read(reportRepositoryProvider)
        .reviewEmptyHouseWatch(watchId: watchId, approve: approve, note: note);
    ref.invalidate(emptyHouseWatchesProvider(siteId));
    return result;
  });
}

final reportActionControllerProvider =
    NotifierProvider<ReportActionController, AsyncValue<void>>(
      ReportActionController.new,
    );

extension IncidentCategoryMeta on IncidentCategory {
  String get labelId => switch (this) {
    IncidentCategory.utilitas => 'Lampu, Air & Internet',
    IncidentCategory.gangguanKetertiban => 'Kerumunan & Ketertiban',
    IncidentCategory.orangMencurigakan => 'Keamanan',
    IncidentCategory.infrastrukturDrainase => 'Jalan & Saluran Air',
    IncidentCategory.kebersihan => 'Kebersihan',
    IncidentCategory.lainnya => 'Lainnya',
    IncidentCategory.kerusakanFasilitas => 'Kerusakan Fasilitas',
    IncidentCategory.lampuMati => 'Lampu Jalan Mati',
    IncidentCategory.vandalisme => 'Vandalisme',
  };

  IconData get icon => switch (this) {
    IncidentCategory.utilitas => Icons.bolt_outlined,
    IncidentCategory.gangguanKetertiban => Icons.groups_outlined,
    IncidentCategory.orangMencurigakan => Icons.shield_outlined,
    IncidentCategory.infrastrukturDrainase => Icons.water_drop_outlined,
    IncidentCategory.kebersihan => Icons.cleaning_services_outlined,
    IncidentCategory.lainnya => Icons.more_horiz_rounded,
    IncidentCategory.kerusakanFasilitas => Icons.handyman_outlined,
    IncidentCategory.lampuMati => Icons.lightbulb_outline,
    IncidentCategory.vandalisme => Icons.report_outlined,
  };
}

extension IncidentStatusMeta on IncidentStatus {
  String get labelId => switch (this) {
    IncidentStatus.open => 'Baru',
    IncidentStatus.inProgress => 'Diproses',
    IncidentStatus.resolved => 'Selesai',
    IncidentStatus.rejected => 'Ditolak',
  };

  IconData get icon => switch (this) {
    IncidentStatus.open => Icons.fiber_new_outlined,
    IncidentStatus.inProgress => Icons.pending_actions_outlined,
    IncidentStatus.resolved => Icons.check_circle_outline,
    IncidentStatus.rejected => Icons.cancel_outlined,
  };

  StatusTone get tone => switch (this) {
    IncidentStatus.open => StatusTone.flagged,
    IncidentStatus.inProgress => StatusTone.flagged,
    IncidentStatus.resolved => StatusTone.verified,
    IncidentStatus.rejected => StatusTone.rejected,
  };
}

extension EmptyHouseStatusMeta on EmptyHouseStatus {
  String get labelId => switch (this) {
    EmptyHouseStatus.pendingApproval => 'Menunggu Persetujuan Pengurus',
    EmptyHouseStatus.active => 'Pos Sementara Aktif',
    EmptyHouseStatus.returned => 'Sudah Kembali ke Rumah',
    EmptyHouseStatus.cancelled => 'Dibatalkan',
    EmptyHouseStatus.rejected => 'Ditolak Pengurus',
  };

  IconData get icon => switch (this) {
    EmptyHouseStatus.pendingApproval => Icons.hourglass_top_outlined,
    EmptyHouseStatus.active => Icons.home_work_outlined,
    EmptyHouseStatus.returned => Icons.check_circle_outline,
    EmptyHouseStatus.cancelled => Icons.cancel_outlined,
    EmptyHouseStatus.rejected => Icons.block_outlined,
  };

  StatusTone get tone => switch (this) {
    EmptyHouseStatus.pendingApproval => StatusTone.flagged,
    EmptyHouseStatus.active => StatusTone.flagged,
    EmptyHouseStatus.returned => StatusTone.verified,
    EmptyHouseStatus.cancelled => StatusTone.offline,
    EmptyHouseStatus.rejected => StatusTone.rejected,
  };
}
