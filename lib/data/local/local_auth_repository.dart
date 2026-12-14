import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../../models/app_user.dart';
import '../../models/enums.dart';
import '../auth/google_auth_service.dart';
import '../repositories/auth_repository.dart';
import 'local_database.dart';

/// Per-device local authentication & user directory stored in SQLite.
class LocalAuthRepository implements AuthRepository, UserRepository {
  LocalAuthRepository(this._localDb, this._google);

  static const _sessionUidKey = 'current_user_uid';

  final LocalDatabase _localDb;
  final GoogleSignInGateway _google;
  final Random _rng = Random.secure();

  Database get _db => _localDb.db;

  String _normEmail(String email) => email.trim().toLowerCase();

  String _newId(String prefix) {
    final ts = DateTime.now().microsecondsSinceEpoch;
    final salt = _rng.nextInt(900000) + 100000;
    return '${prefix}_${ts}_$salt';
  }

  String _newSalt() {
    final bytes = List<int>.generate(16, (_) => _rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  String _hashPassword(String password, String salt) {
    final bytes = utf8.encode('$salt:$password');
    return sha256.convert(bytes).toString();
  }

  AppUser _mapUser(Map<String, Object?> row) {
    final roleStr = row['role'] as String?;
    final role = roleStr == 'owner' ? UserRole.owner : UserRole.staff;
    return AppUser(
      uid: row['uid'] as String,
      email: row['email'] as String,
      name: row['name'] as String,
      role: role,
      allowGoogle: (row['allow_google'] as int? ?? 0) == 1,
      active: (row['active'] as int? ?? 1) == 1,
      hasPassword: ((row['password_hash'] as String?) ?? '').isNotEmpty,
      createdAt:
          DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int? ?? 0),
    );
  }

  Future<Map<String, Object?>?> _rowByEmail(
    DatabaseExecutor exec,
    String email,
  ) async {
    final rows = await exec.query(
      'users',
      where: 'LOWER(email) = ?',
      whereArgs: [_normEmail(email)],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<Map<String, Object?>?> _rowByUid(
    DatabaseExecutor exec,
    String uid,
  ) async {
    final rows = await exec.query(
      'users',
      where: 'uid = ?',
      whereArgs: [uid],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> _setSessionUid(DatabaseExecutor exec, String? uid) async {
    if (uid == null) {
      await exec.delete(
        'app_state',
        where: 'key = ?',
        whereArgs: [_sessionUidKey],
      );
      return;
    }
    await exec.insert(
      'app_state',
      {'key': _sessionUidKey, 'value': uid},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  bool get supportsDirectPasswordChange => true;

  @override
  bool get supportsEmailEdit => true;

  @override
  Future<bool> hasAnyUser() async {
    final rows = await _db.rawQuery('SELECT COUNT(*) AS cnt FROM users');
    final cnt = (rows.first['cnt'] as num?)?.toInt() ?? 0;
    return cnt > 0;
  }

  @override
  Future<AppUser?> restore() async {
    final state = await _db.query(
      'app_state',
      where: 'key = ?',
      whereArgs: [_sessionUidKey],
      limit: 1,
    );
    if (state.isEmpty) return null;
    final uid = state.first['value'] as String;
    final row = await _rowByUid(_db, uid);
    if (row == null || (row['active'] as int? ?? 1) != 1) {
      await _setSessionUid(_db, null);
      return null;
    }
    return _mapUser(row);
  }

  @override
  Future<AppUser> createInitialOwner({
    required String name,
    required String email,
    required String password,
    bool allowGoogle = true,
    String shopName = '',
  }) async {
    final cleanName = name.trim();
    final cleanEmail = _normEmail(email);
    if (cleanName.isEmpty) {
      throw const AuthFailure('Please enter the owner name.');
    }
    if (cleanEmail.isEmpty) {
      throw const AuthFailure('Please enter a valid email address.');
    }
    if (password.length < 6) {
      throw const AuthFailure('Password must be at least 6 characters.');
    }

    final created = await _db.transaction((tx) async {
      final countRows = await tx.rawQuery('SELECT COUNT(*) AS cnt FROM users');
      final existing = (countRows.first['cnt'] as num?)?.toInt() ?? 0;
      if (existing > 0) {
        throw const AuthFailure(
          'An owner account already exists on this device. Please sign in instead.',
        );
      }
      final uid = _newId('usr');
      final salt = _newSalt();
      final hash = _hashPassword(password, salt);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final row = {
        'uid': uid,
        'email': cleanEmail,
        'name': cleanName,
        'role': UserRole.owner.name,
        'password_hash': hash,
        'password_salt': salt,
        'allow_google': allowGoogle ? 1 : 0,
        'active': 1,
        'created_at': nowMs,
      };
      await tx.insert('users', row);
      await _setSessionUid(tx, uid);
      return _mapUser(row);
    });
    _localDb.notifyUsers();
    return created;
  }

  @override
  Future<AppUser> signIn(String email, String password) async {
    if (!await hasAnyUser()) {
      throw const AuthFailure(
        'No accounts exist on this device yet. Tap "Set up owner account" or continue with Google.',
      );
    }
    final row = await _rowByEmail(_db, email);
    if (row == null) {
      throw const AuthFailure('Wrong email or password. Please try again.');
    }
    if ((row['active'] as int? ?? 1) != 1) {
      throw const AuthFailure(
        'This account has been disabled. Please ask the owner for help.',
      );
    }
    final storedHash = (row['password_hash'] as String?) ?? '';
    final storedSalt = (row['password_salt'] as String?) ?? '';
    if (storedHash.isEmpty) {
      throw const AuthFailure(
        'This account uses Google Sign-In. Tap "Continue with Google" or ask the owner to set a password.',
      );
    }
    if (_hashPassword(password, storedSalt) != storedHash) {
      throw const AuthFailure('Wrong email or password. Please try again.');
    }
    final user = _mapUser(row);
    await _setSessionUid(_db, user.uid);
    return user;
  }

  @override
  Future<AppUser?> signInWithGoogle() async {
    final googleUser = await _google.authenticate();
    if (googleUser == null) return null;

    final cleanEmail = _normEmail(googleUser.email);
    if (cleanEmail.isEmpty) {
      throw const AuthFailure('Could not read your Google email address.');
    }

    final hasUsers = await hasAnyUser();
    if (!hasUsers) {
      final displayName = googleUser.displayName.isNotEmpty
          ? googleUser.displayName
          : cleanEmail.split('@').first;
      final uid = _newId('usr');
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final row = {
        'uid': uid,
        'email': cleanEmail,
        'name': displayName,
        'role': UserRole.owner.name,
        'password_hash': '',
        'password_salt': '',
        'allow_google': 1,
        'active': 1,
        'created_at': nowMs,
      };
      await _db.transaction((tx) async {
        await tx.insert('users', row);
        await _setSessionUid(tx, uid);
      });
      _localDb.notifyUsers();
      return _mapUser(row);
    }

    final row = await _rowByEmail(_db, cleanEmail);
    if (row == null) {
      await _google.signOut();
      throw AuthFailure(
        'No account for $cleanEmail exists on this device. Ask the shop owner to add it in User management.',
      );
    }
    if ((row['active'] as int? ?? 1) != 1) {
      await _google.signOut();
      throw const AuthFailure(
        'This account has been disabled. Please ask the shop owner for help.',
      );
    }
    if ((row['allow_google'] as int? ?? 0) != 1) {
      await _google.signOut();
      throw AuthFailure(
        'Google Sign-In is not enabled for $cleanEmail. Sign in with your password or ask the owner to allow Google Sign-In.',
      );
    }

    final user = _mapUser(row);
    await _setSessionUid(_db, user.uid);
    return user;
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    throw const AuthFailure(
      'Accounts on this device are managed locally. Ask the shop owner to update your password in User management.',
    );
  }

  @override
  Future<void> signOut() async {
    await _setSessionUid(_db, null);
    await _google.signOut();
  }

  @override
  Stream<List<AppUser>> watchAll() =>
      _localDb.watchQuery(_localDb.usersTick, listAll);

  @override
  Future<List<AppUser>> listAll() async {
    final rows = await _db.query(
      'users',
      orderBy: 'CASE role WHEN "owner" THEN 0 ELSE 1 END, LOWER(name) ASC',
    );
    return rows.map(_mapUser).toList();
  }

  @override
  Future<AppUser?> findByUid(String uid) async {
    final row = await _rowByUid(_db, uid);
    return row == null ? null : _mapUser(row);
  }

  @override
  Future<AppUser> createUser({
    required String name,
    required String email,
    required UserRole role,
    String password = '',
    bool allowGoogle = false,
  }) async {
    final cleanName = name.trim();
    final cleanEmail = _normEmail(email);
    if (cleanName.isEmpty) {
      throw const AuthFailure('Please enter the full name.');
    }
    if (cleanEmail.isEmpty) {
      throw const AuthFailure('Please enter a valid email address.');
    }
    if (!allowGoogle && password.length < 6) {
      throw const AuthFailure(
        'Enter a password of at least 6 characters (or allow Google Sign-In).',
      );
    }
    if (password.isNotEmpty && password.length < 6) {
      throw const AuthFailure('Password must be at least 6 characters.');
    }

    final created = await _db.transaction((tx) async {
      final dup = await _rowByEmail(tx, cleanEmail);
      if (dup != null) {
        throw const AuthFailure('An account with this email already exists.');
      }
      final uid = _newId('usr');
      final salt = password.isNotEmpty ? _newSalt() : '';
      final hash = password.isNotEmpty ? _hashPassword(password, salt) : '';
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final row = {
        'uid': uid,
        'email': cleanEmail,
        'name': cleanName,
        'role': role.name,
        'password_hash': hash,
        'password_salt': salt,
        'allow_google': allowGoogle ? 1 : 0,
        'active': 1,
        'created_at': nowMs,
      };
      await tx.insert('users', row);
      return _mapUser(row);
    });
    _localDb.notifyUsers();
    return created;
  }

  @override
  Future<AppUser> updateUser({
    required AppUser user,
    String? newPassword,
    String? actingUid,
  }) async {
    final cleanName = user.name.trim();
    final cleanEmail = _normEmail(user.email);
    if (cleanName.isEmpty) {
      throw const AuthFailure('Please enter the full name.');
    }
    if (cleanEmail.isEmpty) {
      throw const AuthFailure('Please enter a valid email address.');
    }
    if (newPassword != null &&
        newPassword.isNotEmpty &&
        newPassword.length < 6) {
      throw const AuthFailure('Password must be at least 6 characters.');
    }
    if (actingUid != null && actingUid == user.uid && !user.active) {
      throw const AuthFailure(
        'You cannot disable the account currently signed in.',
      );
    }

    final updated = await _db.transaction((tx) async {
      final existing = await _rowByUid(tx, user.uid);
      if (existing == null) {
        throw const AuthFailure('That user account no longer exists.');
      }
      final emailOwner = await _rowByEmail(tx, cleanEmail);
      if (emailOwner != null && emailOwner['uid'] != user.uid) {
        throw const AuthFailure('Another account already uses this email.');
      }

      final willBeActiveOwner = user.role == UserRole.owner && user.active;
      if (!willBeActiveOwner) {
        final otherOwners = await tx.rawQuery(
          'SELECT COUNT(*) AS cnt FROM users WHERE role = ? AND active = 1 AND uid != ?',
          ['owner', user.uid],
        );
        final cnt = (otherOwners.first['cnt'] as num?)?.toInt() ?? 0;
        if (cnt == 0) {
          throw const AuthFailure(
            'At least one active owner account is required.',
          );
        }
      }

      var salt = (existing['password_salt'] as String?) ?? '';
      var hash = (existing['password_hash'] as String?) ?? '';
      if (newPassword != null && newPassword.isNotEmpty) {
        salt = _newSalt();
        hash = _hashPassword(newPassword, salt);
      }

      if (!user.allowGoogle && hash.isEmpty) {
        throw const AuthFailure(
          'Set a password before disabling Google Sign-In for this user.',
        );
      }

      await tx.update(
        'users',
        {
          'email': cleanEmail,
          'name': cleanName,
          'role': user.role.name,
          'password_hash': hash,
          'password_salt': salt,
          'allow_google': user.allowGoogle ? 1 : 0,
          'active': user.active ? 1 : 0,
        },
        where: 'uid = ?',
        whereArgs: [user.uid],
      );
      final fresh = await _rowByUid(tx, user.uid);
      return _mapUser(fresh!);
    });
    _localDb.notifyUsers();
    return updated;
  }

  @override
  Future<void> deleteUser({
    required String uid,
    required String actingUid,
  }) async {
    if (uid == actingUid) {
      throw const AuthFailure(
        'You cannot delete the account currently signed in.',
      );
    }
    await _db.transaction((tx) async {
      final existing = await _rowByUid(tx, uid);
      if (existing == null) return;
      final otherOwners = await tx.rawQuery(
        'SELECT COUNT(*) AS cnt FROM users WHERE role = ? AND active = 1 AND uid != ?',
        ['owner', uid],
      );
      final cnt = (otherOwners.first['cnt'] as num?)?.toInt() ?? 0;
      if (cnt == 0) {
        throw const AuthFailure(
          'At least one active owner account is required.',
        );
      }
      await tx.delete('users', where: 'uid = ?', whereArgs: [uid]);
    });
    _localDb.notifyUsers();
  }
}
