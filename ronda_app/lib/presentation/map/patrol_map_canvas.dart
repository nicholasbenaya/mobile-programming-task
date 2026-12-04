import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/presentation/map/patrol_map_widgets.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

const Color _kEmptyHousePriorityPurpleLight = Color(0xFF7C3AED);
const Color _kEmptyHousePriorityPurpleDark = Color(0xFFA78BFA);

/// Interactive V3 OpenStreetMap canvas supporting progressive privacy across all 4 roles.
class PatrolMapCanvas extends StatelessWidget {
  const PatrolMapCanvas({
    super.key,
    required this.siteId,
    required this.role,
    required this.mapController,
    required this.initialCenter,
    required this.enableTiles,
    required this.checkpoints,
    required this.summaryById,
    required this.isAdminPlacing,
    required this.onTapMap,
    required this.onTapCheckpoint,
    required this.onRecenter,
    required this.onAdminAddAction,
    this.userLocation,
    this.activeSosEvents = const <SosEvent>[],
    this.onTapSos,
    this.activeEmptyHouses = const <EmptyHouseWatch>[],
    this.onTapEmptyHouse,
    this.ownEmptyHouse,
    this.roundVerifiedCheckpointIds = const <String>{},
    this.publicNearbySites = const <NearbySiteSummary>[],
  });

  final String siteId;
  final SiteRole role;
  final MapController mapController;
  final LatLng initialCenter;
  final bool enableTiles;
  final List<Checkpoint> checkpoints;
  final Map<String, CheckpointPatrolSummary> summaryById;
  final bool isAdminPlacing;
  final ValueChanged<LatLng> onTapMap;
  final ValueChanged<Checkpoint> onTapCheckpoint;
  final VoidCallback onRecenter;
  final VoidCallback onAdminAddAction;
  final LocationReading? userLocation;
  final List<SosEvent> activeSosEvents;
  final ValueChanged<SosEvent>? onTapSos;
  final List<EmptyHouseWatch> activeEmptyHouses;
  final ValueChanged<EmptyHouseWatch>? onTapEmptyHouse;
  final EmptyHouseWatch? ownEmptyHouse;
  final Set<String> roundVerifiedCheckpointIds;
  final List<NearbySiteSummary> publicNearbySites;

  Color _circleColor(CivicTokens tokens, CheckpointVisualStatus status) {
    return switch (status) {
      CheckpointVisualStatus.verified => tokens.statusVerified,
      CheckpointVisualStatus.activeWindow => tokens.accentFill,
      CheckpointVisualStatus.missed => tokens.statusEmergency,
      CheckpointVisualStatus.upcoming => tokens.brandPrimary,
      CheckpointVisualStatus.inactive => tokens.borderInteractive,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final emptyHousePinColor = isDark
        ? _kEmptyHousePriorityPurpleDark
        : _kEmptyHousePriorityPurpleLight;
    final emptyHouseIconColor = isDark ? const Color(0xFF0F172A) : Colors.white;

    return Stack(
      children: [
        ColoredBox(
          color: tokens.surfaceSubtle,
          child: FlutterMap(
            mapController: mapController,
            options: MapOptions(
              initialCenter: initialCenter,
              initialZoom: publicNearbySites.isNotEmpty ? 14.2 : 16,
              onTap: (_, point) => onTapMap(point),
            ),
            children: [
              if (enableTiles)
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'id.rondadigital.ronda_app',
                ),
              CircleLayer(
                circles: [
                  for (final near in publicNearbySites)
                    CircleMarker(
                      point: LatLng(near.centerLat, near.centerLng),
                      radius: 160,
                      useRadiusInMeter: true,
                      color: tokens.statusVerified.withValues(alpha: 0.18),
                      borderColor: tokens.statusVerified,
                      borderStrokeWidth: 2,
                    ),
                  for (final cp in checkpoints)
                    if (cp.isActive)
                      CircleMarker(
                        point: LatLng(cp.latitude, cp.longitude),
                        radius: cp.radiusMeters.toDouble(),
                        useRadiusInMeter: true,
                        color: _circleColor(
                          tokens,
                          resolveCheckpointVisualStatus(
                            checkpoint: cp,
                            summary: summaryById[cp.id],
                            isVerifiedInCurrentRound:
                                roundVerifiedCheckpointIds.contains(cp.id),
                          ),
                        ).withValues(alpha: 0.16),
                        borderColor: _circleColor(
                          tokens,
                          resolveCheckpointVisualStatus(
                            checkpoint: cp,
                            summary: summaryById[cp.id],
                            isVerifiedInCurrentRound:
                                roundVerifiedCheckpointIds.contains(cp.id),
                          ),
                        ),
                        borderStrokeWidth: 1.5,
                      ),
                  for (final sos in activeSosEvents)
                    CircleMarker(
                      point: LatLng(sos.latitude, sos.longitude),
                      radius: 25,
                      useRadiusInMeter: true,
                      color: tokens.statusEmergency.withValues(alpha: 0.22),
                      borderColor: tokens.statusEmergency,
                      borderStrokeWidth: 2,
                    ),
                  if (userLocation != null)
                    CircleMarker(
                      point: LatLng(
                        userLocation!.latitude,
                        userLocation!.longitude,
                      ),
                      radius: userLocation!.accuracyMeters.clamp(5, 100),
                      useRadiusInMeter: true,
                      color: tokens.brandPrimary.withValues(alpha: 0.14),
                      borderColor: tokens.brandPrimary,
                      borderStrokeWidth: 1,
                    ),
                ],
              ),
              MarkerLayer(
                markers: [
                  for (final cp in checkpoints)
                    Marker(
                      point: LatLng(cp.latitude, cp.longitude),
                      width: 72,
                      height: 48,
                      child: CheckpointMapMarker(
                        checkpoint: cp,
                        status: resolveCheckpointVisualStatus(
                          checkpoint: cp,
                          summary: summaryById[cp.id],
                          isVerifiedInCurrentRound:
                              roundVerifiedCheckpointIds.contains(cp.id),
                        ),
                        onTap: () => onTapCheckpoint(cp),
                      ),
                    ),
                  // Privacy guard: site-wide Empty House purple priority pins are strictly Staff-only.
                  if (role.isStaff)
                    for (final watch in activeEmptyHouses)
                      Marker(
                        point: LatLng(watch.latitude, watch.longitude),
                        width: 46,
                        height: 46,
                        child: Tooltip(
                          message: 'Prioritas Rumah Kosong: ${watch.houseLabel}',
                          child: GestureDetector(
                            onTap: onTapEmptyHouse == null
                                ? null
                                : () => onTapEmptyHouse!(watch),
                            child: Container(
                              decoration: BoxDecoration(
                                color: emptyHousePinColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: tokens.surface,
                                  width: 2.5,
                                ),
                              ),
                              child: Icon(
                                Icons.home_work_outlined,
                                color: emptyHouseIconColor,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ),
                  // Active Resident sees ONLY their own monitored home pin.
                  if (role == SiteRole.resident && ownEmptyHouse != null)
                    Marker(
                      point: LatLng(
                        ownEmptyHouse!.latitude,
                        ownEmptyHouse!.longitude,
                      ),
                      width: 44,
                      height: 44,
                      child: Tooltip(
                        message: 'Rumah Saya: ${ownEmptyHouse!.houseLabel}',
                        child: Container(
                          decoration: BoxDecoration(
                            color: tokens.brandPrimary,
                            shape: BoxShape.circle,
                            border: Border.all(color: tokens.surface, width: 2.5),
                          ),
                          child: Icon(
                            Icons.cottage_outlined,
                            color: tokens.onBrandPrimary,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  for (final sos in activeSosEvents)
                    Marker(
                      point: LatLng(sos.latitude, sos.longitude),
                      width: 48,
                      height: 48,
                      child: Tooltip(
                        message: 'SOS Aktif: ${sos.reporterName ?? 'Warga'}',
                        child: GestureDetector(
                          onTap: onTapSos == null ? null : () => onTapSos!(sos),
                          child: Container(
                            decoration: BoxDecoration(
                              color: tokens.statusEmergency,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: tokens.onStatusEmergency,
                                width: 2.5,
                              ),
                            ),
                            child: Icon(
                              Icons.emergency_rounded,
                              color: tokens.onStatusEmergency,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (userLocation != null)
                    Marker(
                      point: LatLng(
                        userLocation!.latitude,
                        userLocation!.longitude,
                      ),
                      width: 22,
                      height: 22,
                      child: Semantics(
                        label: 'Lokasi GPS Anda saat ini',
                        child: Container(
                          decoration: BoxDecoration(
                            color: tokens.brandPrimary,
                            shape: BoxShape.circle,
                            border: Border.all(color: tokens.surface, width: 3),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        Positioned(
          right: CivicTokens.spaceLg,
          bottom: CivicTokens.spaceLg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton.small(
                heroTag: 'recenter_${siteId}_${role.value}',
                tooltip: 'Pusatkan peta ke lokasi',
                shape: const CircleBorder(),
                backgroundColor: tokens.surfaceElevated,
                foregroundColor: tokens.inkPrimary,
                onPressed: onRecenter,
                child: const Icon(Icons.my_location_rounded),
              ),
              if (role == SiteRole.admin) ...[
                const SizedBox(height: CivicTokens.spaceSm),
                FilledButton.icon(
                  onPressed: onAdminAddAction,
                  icon: Icon(
                    isAdminPlacing
                        ? Icons.my_location_rounded
                        : Icons.add_location_alt_outlined,
                  ),
                  label: Text(
                    isAdminPlacing ? 'Pakai Lokasi Saya' : 'Tambah Pos Patroli',
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
