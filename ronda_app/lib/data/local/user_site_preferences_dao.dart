import 'dart:async';

import 'package:flutter/services.dart';
import 'package:ronda_app/data/local/offline_database.dart';
import 'package:sqflite/sqflite.dart';

/// Cached per-user site preference row for instant startup site resolution.
class UserSitePreferences {
  const UserSitePreferences({
    required this.userId,
    this.defaultSiteId,
    this.lastActiveSiteId,
    required this.updatedAt,
  });

  final String userId;
  final String? defaultSiteId;
  final String? lastActiveSiteId;
  final DateTime updatedAt;

  /// Preferred site on cold start: explicit default site first, then last active site.
  String? get preferredStartupSiteId => defaultSiteId ?? lastActiveSiteId;

  UserSitePreferences copyWith({
    String? defaultSiteId,
    bool clearDefaultSite = false,
    String? lastActiveSiteId,
    bool clearLastActiveSite = false,
    DateTime? updatedAt,
  }) {
    return UserSitePreferences(
      userId: userId,
      defaultSiteId:
          clearDefaultSite ? null : (defaultSiteId ?? this.defaultSiteId),
      lastActiveSiteId: clearLastActiveSite
          ? null
          : (lastActiveSiteId ?? this.lastActiveSiteId),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'user_id': userId,
        'default_site_id': defaultSiteId,
        'last_active_site_id': lastActiveSiteId,
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  factory UserSitePreferences.fromMap(Map<String, Object?> map) {
    final rawDefault = (map['default_site_id'] as String?)?.trim();
    final rawLastActive = (map['last_active_site_id'] as String?)?.trim();
    final rawUpdated = map['updated_at'] as String?;
    return UserSitePreferences(
      userId: (map['user_id'] as String).trim(),
      defaultSiteId:
          rawDefault != null && rawDefault.isNotEmpty ? rawDefault : null,
      lastActiveSiteId: rawLastActive != null && rawLastActive.isNotEmpty
          ? rawLastActive
          : null,
      updatedAt: rawUpdated != null
          ? DateTime.parse(rawUpdated).toUtc()
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserSitePreferences &&
          other.userId == userId &&
          other.defaultSiteId == defaultSiteId &&
          other.lastActiveSiteId == lastActiveSiteId &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(userId, defaultSiteId, lastActiveSiteId, updatedAt);
}

/// SQLite-backed DAO for per-user default and last-active site preferences.
class UserSitePreferencesDao {
  UserSitePreferencesDao([
    OfflineDatabase? offlineDatabase,
    DateTime Function()? clock,
  ])  : _offlineDatabase = offlineDatabase ?? OfflineDatabase(),
        _clock = clock ?? _defaultUtcClock,
        _forceInMemory = false;

  UserSitePreferencesDao.inMemory({
    DateTime Function()? clock,
  })  : _offlineDatabase = null,
        _clock = clock ?? _defaultUtcClock,
        _forceInMemory = true;

  final OfflineDatabase? _offlineDatabase;
  final DateTime Function() _clock;
  final bool _forceInMemory;
  final Map<String, UserSitePreferences> _memoryFallback =
      <String, UserSitePreferences>{};
  Future<void> _serialQueue = Future<void>.value();

  static DateTime _defaultUtcClock() => DateTime.now().toUtc();

  static String? _normalizeSiteId(String? siteId) {
    final trimmed = siteId?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  static String _requireUserId(String userId) {
    final trimmed = userId.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(userId, 'userId', 'userId must not be empty');
    }
    return trimmed;
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _serialQueue = _serialQueue.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<Database?> _tryOpenDatabase() async {
    if (_forceInMemory || _offlineDatabase == null) {
      return null;
    }
    try {
      return await _offlineDatabase.database;
    } on MissingPluginException {
      return null;
    } on StateError catch (error) {
      // Headless widget tests do not initialize sqflite's platform databaseFactory.
      if (error.message.contains('databaseFactory')) {
        return null;
      }
      rethrow;
    }
  }

  Future<UserSitePreferences?> _readLocked(
    Database? db,
    String normalizedUserId,
  ) async {
    if (db == null) {
      return _memoryFallback[normalizedUserId];
    }
    final rows = await db.query(
      OfflineDatabase.userSitePreferencesTable,
      where: 'user_id = ?',
      whereArgs: <Object?>[normalizedUserId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return UserSitePreferences.fromMap(rows.first);
  }

  Future<UserSitePreferences> _writeLocked(
    Database? db,
    UserSitePreferences preferences,
  ) async {
    if (db == null) {
      _memoryFallback[preferences.userId] = preferences;
      return preferences;
    }
    await db.insert(
      OfflineDatabase.userSitePreferencesTable,
      preferences.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return preferences;
  }

  Future<UserSitePreferences?> getPreferences(String userId) {
    final normalizedUserId = userId.trim();
    if (normalizedUserId.isEmpty) {
      return Future<UserSitePreferences?>.value(null);
    }
    return _serialize(() async {
      final db = await _tryOpenDatabase();
      return _readLocked(db, normalizedUserId);
    });
  }

  Future<UserSitePreferences> saveLastActiveSite({
    required String userId,
    required String? siteId,
  }) {
    final normalizedUserId = _requireUserId(userId);
    final normalizedSiteId = _normalizeSiteId(siteId);
    return _serialize(() async {
      final db = await _tryOpenDatabase();
      final existing = await _readLocked(db, normalizedUserId);
      final updated = UserSitePreferences(
        userId: normalizedUserId,
        defaultSiteId: existing?.defaultSiteId,
        lastActiveSiteId: normalizedSiteId,
        updatedAt: _clock().toUtc(),
      );
      return _writeLocked(db, updated);
    });
  }

  Future<UserSitePreferences> saveDefaultSite({
    required String userId,
    required String? siteId,
  }) {
    final normalizedUserId = _requireUserId(userId);
    final normalizedSiteId = _normalizeSiteId(siteId);
    return _serialize(() async {
      final db = await _tryOpenDatabase();
      final existing = await _readLocked(db, normalizedUserId);
      final updated = UserSitePreferences(
        userId: normalizedUserId,
        defaultSiteId: normalizedSiteId,
        lastActiveSiteId: existing?.lastActiveSiteId,
        updatedAt: _clock().toUtc(),
      );
      return _writeLocked(db, updated);
    });
  }

  /// Syncs remote `profiles.default_site_id` into SQLite while preserving `last_active_site_id`.
  Future<UserSitePreferences> syncRemoteDefaultSite({
    required String userId,
    required String? remoteDefaultSiteId,
  }) {
    final normalizedUserId = _requireUserId(userId);
    final normalizedRemote = _normalizeSiteId(remoteDefaultSiteId);
    return _serialize(() async {
      final db = await _tryOpenDatabase();
      final existing = await _readLocked(db, normalizedUserId);
      final updated = UserSitePreferences(
        userId: normalizedUserId,
        defaultSiteId: normalizedRemote,
        lastActiveSiteId: existing?.lastActiveSiteId,
        updatedAt: _clock().toUtc(),
      );
      return _writeLocked(db, updated);
    });
  }
}
