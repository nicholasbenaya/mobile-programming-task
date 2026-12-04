import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';

/// Permission scope presented in Google Play Prominent Disclosure dialogs.
enum PermissionDisclosureKind { location, camera, cameraAndLocation }

/// Persistence contract recording whether the user has acknowledged a Prominent Disclosure.
abstract interface class PermissionDisclosureStore {
  Future<bool> hasAccepted(PermissionDisclosureKind kind);
  Future<void> markAccepted(PermissionDisclosureKind kind);
}

/// Deterministic in-memory store for widget tests and isolated verification.
class InMemoryPermissionDisclosureStore implements PermissionDisclosureStore {
  InMemoryPermissionDisclosureStore({
    this.locationAccepted = false,
    this.cameraAccepted = false,
  });

  bool locationAccepted;
  bool cameraAccepted;

  @override
  Future<bool> hasAccepted(PermissionDisclosureKind kind) async => switch (kind) {
    PermissionDisclosureKind.location => locationAccepted,
    PermissionDisclosureKind.camera => cameraAccepted,
    PermissionDisclosureKind.cameraAndLocation =>
      locationAccepted && cameraAccepted,
  };

  @override
  Future<void> markAccepted(PermissionDisclosureKind kind) async {
    switch (kind) {
      case PermissionDisclosureKind.location:
        locationAccepted = true;
      case PermissionDisclosureKind.camera:
        cameraAccepted = true;
      case PermissionDisclosureKind.cameraAndLocation:
        locationAccepted = true;
        cameraAccepted = true;
    }
  }
}

/// Durable file-backed disclosure store using `path_provider` with safe fallback in headless tests.
class FilePermissionDisclosureStore implements PermissionDisclosureStore {
  FilePermissionDisclosureStore({Future<Directory> Function()? directoryProvider})
    : _hasCustomDirectory = directoryProvider != null,
      _directoryProvider = directoryProvider ?? getApplicationDocumentsDirectory;

  static const String _fileName = 'ronda_permission_disclosures.json';
  final bool _hasCustomDirectory;
  final Future<Directory> Function() _directoryProvider;

  Future<File?> _resolveFile() async {
    // Avoid reading/writing the host machine's Documents folder during headless `flutter test`
    // unless a test explicitly injects a temporary [directoryProvider].
    if (!_hasCustomDirectory &&
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }
    try {
      final dir = await _directoryProvider();
      return File(p.join(dir.path, _fileName));
    } on MissingPluginException {
      return null;
    }
  }

  Future<Map<String, bool>> _readFlags(File file) async {
    if (!await file.exists()) return <String, bool>{};
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) {
        return <String, bool>{
          'location': decoded['location'] == true,
          'camera': decoded['camera'] == true,
        };
      }
    } catch (_) {}
    return <String, bool>{};
  }

  @override
  Future<bool> hasAccepted(PermissionDisclosureKind kind) async {
    final file = await _resolveFile();
    if (file == null) return true;
    final flags = await _readFlags(file);
    final hasLoc = flags['location'] ?? false;
    final hasCam = flags['camera'] ?? false;
    return switch (kind) {
      PermissionDisclosureKind.location => hasLoc,
      PermissionDisclosureKind.camera => hasCam,
      PermissionDisclosureKind.cameraAndLocation => hasLoc && hasCam,
    };
  }

  @override
  Future<void> markAccepted(PermissionDisclosureKind kind) async {
    final file = await _resolveFile();
    if (file == null) return;
    final flags = await _readFlags(file);
    if (kind == PermissionDisclosureKind.location ||
        kind == PermissionDisclosureKind.cameraAndLocation) {
      flags['location'] = true;
    }
    if (kind == PermissionDisclosureKind.camera ||
        kind == PermissionDisclosureKind.cameraAndLocation) {
      flags['camera'] = true;
    }
    await file.writeAsString(jsonEncode(flags), flush: true);
  }
}

final permissionDisclosureStoreProvider = Provider<PermissionDisclosureStore>(
  (ref) => FilePermissionDisclosureStore(),
);

/// Shows a Google Play Prominent Disclosure dialog if not yet accepted for [kind].
/// Returns `true` when accepted so the caller may proceed to OS Location / Camera prompts.
Future<bool> ensurePermissionDisclosureAccepted(
  BuildContext context,
  WidgetRef ref, {
  required PermissionDisclosureKind kind,
}) async {
  final store = ref.read(permissionDisclosureStoreProvider);
  if (await store.hasAccepted(kind)) return true;
  if (!context.mounted) return false;

  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PermissionDisclosureDialog(kind: kind),
  );
  if (accepted == true) {
    await store.markAccepted(kind);
    return true;
  }
  return false;
}

/// Borderless V3 Prominent Disclosure dialog shown prior to Android/iOS Location & Camera prompts.
class PermissionDisclosureDialog extends StatelessWidget {
  const PermissionDisclosureDialog({super.key, required this.kind});

  final PermissionDisclosureKind kind;

  bool get _includesLocation =>
      kind == PermissionDisclosureKind.location ||
      kind == PermissionDisclosureKind.cameraAndLocation;

  bool get _includesCamera =>
      kind == PermissionDisclosureKind.camera ||
      kind == PermissionDisclosureKind.cameraAndLocation;

  String get _title => switch (kind) {
    PermissionDisclosureKind.location => 'Izin Lokasi Saat Aplikasi Digunakan',
    PermissionDisclosureKind.camera => 'Izin Kamera Pemeriksaan',
    PermissionDisclosureKind.cameraAndLocation => 'Izin Kamera & Lokasi Patroli',
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
      ),
      title: Row(
        children: [
          Icon(
            _includesCamera
                ? Icons.verified_user_outlined
                : Icons.my_location_rounded,
            color: tokens.brandPrimary,
          ),
          const SizedBox(width: CivicTokens.spaceSm),
          Expanded(child: Text(_title, style: textTheme.titleLarge)),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sebelum sistem meminta izin perangkat, berikut penjelasan singkat penggunaan data oleh RondaDigital:',
              style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
            ),
            if (_includesLocation) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              _DisclosureRow(
                icon: Icons.location_on_outlined,
                title: 'Lokasi Presisi (Hanya Saat Aplikasi Digunakan)',
                description:
                    'RondaDigital mengakses koordinat GPS perangkat Anda hanya ketika aplikasi sedang dibuka untuk memverifikasi jarak ke pos patroli, rumah kosong dalam pantauan, titik laporan lingkungan, serta lokasi panggilan darurat SOS. Aplikasi tidak pernah melacak atau mengumpulkan lokasi Anda di latar belakang saat aplikasi ditutup.',
                tokens: tokens,
              ),
            ],
            if (_includesCamera) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              _DisclosureRow(
                icon: Icons.photo_camera_outlined,
                title: 'Kamera Langsung',
                description:
                    'RondaDigital menggunakan kamera perangkat untuk memindai stiker QR pos patroli serta mengambil foto bukti pemeriksaan langsung di lapangan tanpa meminta akses galeri foto massal.',
                tokens: tokens,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Nanti Saja'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Saya Mengerti & Lanjutkan'),
        ),
      ],
    );
  }
}

class _DisclosureRow extends StatelessWidget {
  const _DisclosureRow({
    required this.icon,
    required this.title,
    required this.description,
    required this.tokens,
  });

  final IconData icon;
  final String title;
  final String description;
  final CivicTokens tokens;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surfaceSubtle,
        borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
      ),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceMd),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: tokens.brandPrimary),
            const SizedBox(width: CivicTokens.spaceSm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
