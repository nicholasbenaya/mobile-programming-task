import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/services/haversine_calculator.dart';

/// Live SOS map card owning a [MapController] that safely re-centers on coordinate updates
/// and displays distinct SOS reporter and responder GPS markers with a broadcast radius ring.
class SosTrackerMapCard extends StatefulWidget {
  const SosTrackerMapCard({
    super.key,
    required this.sosPoint,
    this.responderPoint,
    this.broadcastRadiusMeters = 200,
    this.isBroadcastToResidents = false,
    this.responderName,
    this.reporterName,
    this.enableTiles = true,
    this.mapController,
  });

  final LatLng sosPoint;
  final LatLng? responderPoint;
  final int broadcastRadiusMeters;
  final bool isBroadcastToResidents;
  final String? responderName;
  final String? reporterName;
  final bool enableTiles;
  final MapController? mapController;

  @override
  State<SosTrackerMapCard> createState() => _SosTrackerMapCardState();
}

class _SosTrackerMapCardState extends State<SosTrackerMapCard> {
  late final MapController _mapController =
      widget.mapController ?? MapController();
  late final bool _ownsController = widget.mapController == null;
  bool _isMapReady = false;
  LatLng? _pendingSosPoint;

  @override
  void dispose() {
    if (_ownsController) {
      _mapController.dispose();
    }
    super.dispose();
  }

  void _handleMapReady() {
    if (!mounted) return;
    _isMapReady = true;
    final pending = _pendingSosPoint;
    _pendingSosPoint = null;
    if (pending != null) {
      _mapController.move(pending, _mapController.camera.zoom);
    }
  }

  @override
  void didUpdateWidget(covariant SosTrackerMapCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sosPoint != widget.sosPoint) {
      if (_isMapReady) {
        _mapController.move(widget.sosPoint, _mapController.camera.zoom);
      } else {
        _pendingSosPoint = widget.sosPoint;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final responderPoint = widget.responderPoint;
    final dist = responderPoint == null
        ? null
        : HaversineCalculator.distanceMeters(
            lat1: responderPoint.latitude,
            lng1: responderPoint.longitude,
            lat2: widget.sosPoint.latitude,
            lng2: widget.sosPoint.longitude,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
          child: SizedBox(
            height: 204,
            child: ColoredBox(
              color: tokens.surfaceSubtle,
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: widget.sosPoint,
                  initialZoom: 16.2,
                  onMapReady: _handleMapReady,
                  interactionOptions: const InteractionOptions(
                    flags:
                        InteractiveFlag.pinchZoom |
                        InteractiveFlag.doubleTapZoom,
                  ),
                ),
                children: [
                  if (widget.enableTiles)
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'id.rondadigital.ronda_app',
                    ),
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: widget.sosPoint,
                        radius: widget.broadcastRadiusMeters.toDouble(),
                        useRadiusInMeter: true,
                        color: tokens.statusEmergency.withValues(
                          alpha: widget.isBroadcastToResidents ? 0.16 : 0.08,
                        ),
                        borderColor: tokens.statusEmergency,
                        borderStrokeWidth: 2,
                      ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        key: const ValueKey<String>('sos_tracker_sos_marker'),
                        point: widget.sosPoint,
                        width: 48,
                        height: 48,
                        child: Semantics(
                          label: 'Titik lokasi pelapor SOS',
                          child: Tooltip(
                            message:
                                'Lokasi SOS: ${widget.reporterName ?? 'Pelapor'}',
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
                                size: 26,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (responderPoint != null)
                        Marker(
                          key: const ValueKey<String>(
                            'sos_tracker_responder_marker',
                          ),
                          point: responderPoint,
                          width: 40,
                          height: 40,
                          child: Semantics(
                            label: 'Lokasi GPS Anda saat ini',
                            child: Tooltip(
                              message: 'Lokasi Anda (Petugas / Pemantau)',
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: tokens.brandPrimary.withValues(
                                    alpha: 0.20,
                                  ),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: tokens.brandPrimary,
                                    width: 1.5,
                                  ),
                                ),
                                child: Center(
                                  child: Container(
                                    width: 26,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: tokens.brandPrimary,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: tokens.surface,
                                        width: 2.5,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.my_location_rounded,
                                      color: tokens.onBrandPrimary,
                                      size: 14,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: CivicTokens.spaceSm),
        Material(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
          child: Padding(
            padding: const EdgeInsets.all(CivicTokens.spaceMd),
            child: Row(
              children: [
                Icon(
                  Icons.directions_run_rounded,
                  color: tokens.brandPrimary,
                  size: 20,
                ),
                const SizedBox(width: CivicTokens.spaceSm),
                Expanded(
                  child: Text(
                    dist != null
                        ? 'Jarak Anda ke lokasi darurat: ${dist.toStringAsFixed(0)} m (Ring ${widget.broadcastRadiusMeters} m)'
                        : 'Ring siaran warga ${widget.broadcastRadiusMeters} m · Petugas aktif: ${widget.responderName ?? 'Menunggu tanggapan'}',
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.inkSecondary,
                    ),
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
