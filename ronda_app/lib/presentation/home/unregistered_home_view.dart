import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/presentation/shared/v3_ambient_hero_card.dart';
import 'package:ronda_app/presentation/sos/sos_hold_button.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

const LatLng _kDefaultCenter = LatLng(-7.25747, 112.75209);

Widget _box(CivicTokens t, {required Widget child, Color? color, EdgeInsetsGeometry? pad}) => DecoratedBox(
  decoration: BoxDecoration(color: color ?? t.surface, borderRadius: BorderRadius.circular(CivicTokens.radiusCard)),
  child: Padding(padding: pad ?? const EdgeInsets.all(CivicTokens.spaceLg), child: child),
);

/// Base Warga home screen for authenticated users without an active site membership.
class UnregisteredHomeView extends ConsumerStatefulWidget {
  const UnregisteredHomeView({super.key, required this.onOpenJoinSheet, required this.onOpenCreateSite});

  final VoidCallback onOpenJoinSheet;
  final VoidCallback onOpenCreateSite;

  @override
  ConsumerState<UnregisteredHomeView> createState() => _UnregisteredHomeViewState();
}

class _UnregisteredHomeViewState extends ConsumerState<UnregisteredHomeView> {
  bool _isTriggeringSos = false;

  Future<void> _triggerNearbySos(LatLng origin) async {
    setState(() => _isTriggeringSos = true);
    try {
      final resolved = await resolveReliableSosCoordinates(
        ref,
        fallbackLatitude: origin.latitude,
        fallbackLongitude: origin.longitude,
      );
      if (!mounted) return;
      final addressNote = LocationService.formatSosAddressNoteWithGpsStatus(
        baseAddressNote: '',
        usedFallbackWithoutGps: resolved.usedFallbackWithoutGps,
      );
      await ref.read(sosRepositoryProvider).triggerNearbySos(
        latitude: resolved.latitude,
        longitude: resolved.longitude,
        addressNote: addressNote,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sinyal darurat terkirim ke regu patroli aktif dalam radius 1 km.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${AppFailure.fromException(error).message} Untuk darurat segera, hubungi 110 atau 112.')),
      );
    } finally {
      if (mounted) setState(() => _isTriggeringSos = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final profile = ref.watch(myProfileProvider).asData?.value;
    final user = ref.watch(authSessionProvider).asData?.value;
    final pendingSites = ref.watch(pendingMembershipsProvider);
    final loc =
        ref.watch(liveLocationProvider).asData?.value ??
        ref.watch(lastKnownLocationProvider);
    final enableTiles = ref.watch(mapNetworkTilesEnabledProvider);
    final center = loc != null ? LatLng(loc.latitude, loc.longitude) : _kDefaultCenter;
    final nearbySites = ref
        .watch(nearbyActiveSitesProvider((latitude: center.latitude, longitude: center.longitude, radiusMeters: 1000)))
        .asData
        ?.value ?? const <NearbySiteSummary>[];
    final displayName = (profile?.fullName.trim().isNotEmpty ?? false)
        ? profile!.fullName.trim()
        : (user?.email.split('@').first ?? 'Warga');

    return ListView(
      padding: const EdgeInsets.fromLTRB(CivicTokens.spaceLg, CivicTokens.spaceMd, CivicTokens.spaceLg, CivicTokens.spaceSection),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Halo, $displayName', style: textTheme.headlineMedium),
                  Text('Mode Warga Umum (Belum Gabung Wilayah)', style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
                ],
              ),
            ),
            const StatusBadge.custom(label: 'Belum Gabung', icon: Icons.explore_outlined, tone: StatusTone.offline, compact: true),
          ],
        ),
        if (pendingSites.isNotEmpty) ...[
          const SizedBox(height: CivicTokens.spaceLg),
          _box(
            tokens,
            color: tokens.statusFlaggedTint,
            child: Row(
              children: [
                Icon(Icons.hourglass_top_rounded, color: tokens.statusFlagged),
                const SizedBox(width: CivicTokens.spaceMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Menunggu Persetujuan Pengurus', style: textTheme.titleMedium?.copyWith(color: tokens.statusFlagged)),
                      Text(
                        pendingSites.length > 1
                            ? 'Permohonan bergabung ke ${pendingSites.first.site.name} (+${pendingSites.length - 1} lainnya) sedang ditinjau pengurus.'
                            : 'Permohonan bergabung ke ${pendingSites.first.site.name} sedang ditinjau pengurus.',
                        style: textTheme.bodySmall?.copyWith(color: tokens.statusFlagged),
                      ),
                    ],
                  ),
                ),
                TextButton(onPressed: () => ref.read(mySitesProvider.notifier).refresh(), child: const Text('Segarkan')),
              ],
            ),
          ),
        ],
        const SizedBox(height: CivicTokens.spaceLg),
        V3AmbientHeroCard(
          mood: V3HeroMood.daytimeSky,
          eyebrowLabel: 'PANTAUAN SEKITAR 1 KM',
          eyebrowIcon: Icons.radar_rounded,
          trailingBadgeLabel: nearbySites.isEmpty ? 'Radius 1 km' : '${nearbySites.length} Wilayah Aktif',
          title: nearbySites.isEmpty
              ? 'Pantau keamanan lingkungan sekitar Anda'
              : '${nearbySites.length} wilayah ronda aktif dalam radius 1 km',
          subtitle: 'Titik pos ronda dan data rumah warga tetap terlindungi hingga Anda tergabung resmi.',
          bodySlot: ClipRRect(
            borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
            child: SizedBox(height: 136, child: _NearbyPublicMapCanvas(center: center, nearbySites: nearbySites, enableTiles: enableTiles)),
          ),
        ),
        const SizedBox(height: CivicTokens.spaceLg),
        Row(
          children: [
            Expanded(
              child: _ActionTile(
                icon: Icons.vpn_key_outlined,
                title: 'Gabung Wilayah',
                description: 'Masukkan kode undangan dari pengurus lingkungan.',
                onTap: widget.onOpenJoinSheet,
              ),
            ),
            const SizedBox(width: CivicTokens.spaceMd),
            Expanded(
              child: _ActionTile(
                icon: Icons.add_location_alt_outlined,
                title: 'Buat Wilayah Baru',
                description: 'Daftarkan lingkungan dengan titik pusat & radius.',
                onTap: widget.onOpenCreateSite,
              ),
            ),
          ],
        ),
        const SizedBox(height: CivicTokens.spaceLg),
        _box(
          tokens,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Panggilan Darurat Terdekat (Tahan 3 Detik)', textAlign: TextAlign.center, style: textTheme.titleLarge),
              const SizedBox(height: CivicTokens.spaceXs),
              Text(
                'Kirim sinyal bantuan ke petugas patroli aktif dalam radius 1 km atau hubungi 110 / 112 saat mendesak.',
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
              ),
              const SizedBox(height: CivicTokens.spaceLg),
              Center(
                child: SosHoldButton(
                  showCategoryChips: false,
                  isSubmitting: _isTriggeringSos,
                  onActivated: () => _triggerNearbySos(center),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tab 1 (`Peta`) public map view for authenticated users without an active site.
class UnregisteredNearbyMapPanel extends ConsumerWidget {
  const UnregisteredNearbyMapPanel({super.key, required this.onOpenJoinSheet, required this.onOpenCreateSite});

  final VoidCallback onOpenJoinSheet;
  final VoidCallback onOpenCreateSite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final loc =
        ref.watch(liveLocationProvider).asData?.value ??
        ref.watch(lastKnownLocationProvider);
    final enableTiles = ref.watch(mapNetworkTilesEnabledProvider);
    final center = loc != null ? LatLng(loc.latitude, loc.longitude) : _kDefaultCenter;
    final nearbySites = ref
        .watch(nearbyActiveSitesProvider((latitude: center.latitude, longitude: center.longitude, radiusMeters: 1000)))
        .asData
        ?.value ?? const <NearbySiteSummary>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _NearbyPublicMapCanvas(center: center, nearbySites: nearbySites, enableTiles: enableTiles)),
        _box(
          tokens,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Peta Sekitar 1 km', style: textTheme.titleLarge),
              const SizedBox(height: CivicTokens.spaceXs),
              Text(
                nearbySites.isEmpty
                    ? 'Gabung wilayah dengan kode undangan untuk melihat rute patroli resmi.'
                    : '${nearbySites.length} wilayah aktif terdeteksi di sekitar Anda. Gabung untuk akses penuh.',
                style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              Row(
                children: [
                  Expanded(child: FilledButton(onPressed: onOpenJoinSheet, child: const Text('Gabung Wilayah'))),
                  const SizedBox(width: CivicTokens.spaceSm),
                  Expanded(child: OutlinedButton(onPressed: onOpenCreateSite, child: const Text('Buat Wilayah'))),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.title, required this.description, required this.onTap});

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(CivicTokens.radiusCard);
    return Material(
      color: tokens.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.all(CivicTokens.spaceLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 22, color: tokens.brandPrimary),
              const SizedBox(height: CivicTokens.spaceSm),
              Text(title, style: textTheme.titleMedium),
              const SizedBox(height: CivicTokens.spaceXs),
              Text(description, style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}

class _NearbyPublicMapCanvas extends StatelessWidget {
  const _NearbyPublicMapCanvas({required this.center, required this.nearbySites, required this.enableTiles});

  final LatLng center;
  final List<NearbySiteSummary> nearbySites;
  final bool enableTiles;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    return ColoredBox(
      color: tokens.surfaceSubtle,
      child: FlutterMap(
        options: MapOptions(initialCenter: center, initialZoom: 14.2),
        children: [
          if (enableTiles)
            TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'id.rondadigital.ronda_app'),
          CircleLayer(
            circles: [
              CircleMarker(
                point: center,
                radius: 1000,
                useRadiusInMeter: true,
                color: tokens.brandPrimary.withValues(alpha: 0.08),
                borderColor: tokens.brandPrimary.withValues(alpha: 0.3),
                borderStrokeWidth: 1.5,
              ),
              for (final site in nearbySites)
                CircleMarker(
                  point: LatLng(site.centerLat, site.centerLng),
                  radius: 160,
                  useRadiusInMeter: true,
                  color: tokens.statusVerified.withValues(alpha: 0.2),
                  borderColor: tokens.statusVerified,
                  borderStrokeWidth: 2,
                ),
            ],
          ),
          MarkerLayer(
            markers: [
              Marker(
                point: center,
                width: 24,
                height: 24,
                child: Icon(Icons.my_location_rounded, size: 20, color: tokens.brandPrimary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
