import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Persistent OS-native SQLite database (`rondadigital_offline.db`) storing offline queues.
class OfflineDatabase {
  OfflineDatabase({
    this._customDatabasePath,
    this._databaseFactory,
  });

  OfflineDatabase.forTest(Database database)
      : _customDatabasePath = null,
        _databaseFactory = null,
        _database = database;

  static const String databaseFileName = 'rondadigital_offline.db';
  static const int schemaVersion = 3;

  static const String checkinQueueTable = 'offline_checkin_queue';
  static const String reportQueueTable = 'offline_report_queue';
  static const String handoverQueueTable = 'offline_handover_queue';
  static const String userSitePreferencesTable = 'user_site_preferences';

  static const Map<String, String> _v2CheckinColumns = <String, String>{
    'empty_house_watch_id': 'TEXT',
    'is_qr_damaged_bypass': 'INTEGER NOT NULL DEFAULT 0',
    'qr_scanned_lat': 'REAL',
    'qr_scanned_lng': 'REAL',
    'qr_scanned_at': 'TEXT',
    'qr_to_photo_distance_m': 'REAL',
    'qr_to_photo_seconds': 'INTEGER',
    'captured_monotonic_ms': 'INTEGER',
    'monotonic_session_id': 'TEXT',
    'device_rebooted': 'INTEGER NOT NULL DEFAULT 0',
    'exif_captured_at': 'TEXT',
    'exif_lat': 'REAL',
    'exif_lng': 'REAL',
  };

  final String? _customDatabasePath;
  final DatabaseFactory? _databaseFactory;
  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }
    final opened = await _open();
    _database = opened;
    return opened;
  }

  Future<Database> _open() async {
    final dbPath = _customDatabasePath ??
        p.join(await getDatabasesPath(), databaseFileName);
    final factory = _databaseFactory;
    if (factory != null) {
      return factory.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: schemaVersion,
          onCreate: createSchema,
          onUpgrade: upgradeSchema,
        ),
      );
    }
    return openDatabase(
      dbPath,
      version: schemaVersion,
      onCreate: createSchema,
      onUpgrade: upgradeSchema,
    );
  }

  static Future<void> createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $checkinQueueTable (
        client_event_id TEXT PRIMARY KEY,
        site_id TEXT NOT NULL,
        checkpoint_id TEXT NOT NULL DEFAULT '',
        empty_house_watch_id TEXT,
        schedule_id TEXT,
        officer_id TEXT NOT NULL,
        qr_raw_payload TEXT NOT NULL DEFAULT '',
        is_qr_damaged_bypass INTEGER NOT NULL DEFAULT 0,
        qr_scanned_lat REAL,
        qr_scanned_lng REAL,
        qr_scanned_at TEXT,
        qr_to_photo_distance_m REAL,
        qr_to_photo_seconds INTEGER,
        local_photo_path TEXT NOT NULL,
        photo_sha256 TEXT NOT NULL,
        captured_at_client TEXT NOT NULL,
        monotonic_ms INTEGER NOT NULL,
        captured_monotonic_ms INTEGER,
        monotonic_session_id TEXT,
        device_rebooted INTEGER NOT NULL DEFAULT 0,
        exif_captured_at TEXT,
        exif_lat REAL,
        exif_lng REAL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        accuracy_m REAL NOT NULL,
        is_mocked INTEGER NOT NULL DEFAULT 0,
        device_model TEXT,
        officer_note TEXT NOT NULL DEFAULT '',
        checkpoint_name TEXT,
        sync_state TEXT NOT NULL DEFAULT 'pending',
        retry_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at TEXT,
        last_error TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_offline_checkin_site_state
      ON $checkinQueueTable (site_id, sync_state, created_at)
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $reportQueueTable (
        client_event_id TEXT PRIMARY KEY,
        site_id TEXT NOT NULL,
        reporter_id TEXT NOT NULL,
        category TEXT NOT NULL,
        title TEXT NOT NULL,
        description TEXT NOT NULL,
        local_photo_path TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        sync_state TEXT NOT NULL DEFAULT 'pending',
        retry_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at TEXT,
        last_error TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_offline_report_site_state
      ON $reportQueueTable (site_id, sync_state, created_at)
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $handoverQueueTable (
        client_event_id TEXT PRIMARY KEY,
        site_id TEXT NOT NULL,
        from_schedule_id TEXT,
        author_id TEXT NOT NULL,
        summary TEXT NOT NULL,
        asset_status TEXT NOT NULL DEFAULT '',
        local_photo_path TEXT,
        sync_state TEXT NOT NULL DEFAULT 'pending',
        retry_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at TEXT,
        last_error TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_offline_handover_site_state
      ON $handoverQueueTable (site_id, sync_state, created_at)
    ''');

    await _createUserSitePreferencesTable(db);
  }

  static Future<void> _createUserSitePreferencesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $userSitePreferencesTable (
        user_id TEXT PRIMARY KEY,
        default_site_id TEXT,
        last_active_site_id TEXT,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  /// Idempotent SQLite migration using `PRAGMA table_info` so older OS SQLite builds
  /// without `ADD COLUMN IF NOT EXISTS` upgrade cleanly.
  static Future<void> upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      final infoRows = await db.rawQuery('PRAGMA table_info($checkinQueueTable)');
      final existingColumns = <String>{
        for (final row in infoRows)
          if (row['name'] is String) (row['name'] as String).toLowerCase(),
      };

      for (final entry in _v2CheckinColumns.entries) {
        if (!existingColumns.contains(entry.key.toLowerCase())) {
          await db.execute(
            'ALTER TABLE $checkinQueueTable ADD COLUMN ${entry.key} ${entry.value}',
          );
        }
      }

      await db.execute(
        'UPDATE $checkinQueueTable '
        'SET captured_monotonic_ms = monotonic_ms '
        'WHERE captured_monotonic_ms IS NULL',
      );
    }

    if (oldVersion < 3) {
      await _createUserSitePreferencesTable(db);
    }
  }

  Future<void> close() async {
    final existing = _database;
    _database = null;
    if (existing != null && existing.isOpen) {
      await existing.close();
    }
  }
}
