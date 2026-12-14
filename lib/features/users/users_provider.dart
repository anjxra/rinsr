import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository.dart';
import '../../models/app_user.dart';
import '../../models/enums.dart';

class UsersProvider extends ChangeNotifier {
  UsersProvider(this._repo);

  final UserRepository _repo;
  final _controller = StreamController<List<AppUser>>.broadcast();
  StreamSubscription<List<AppUser>>? _sub;

  List<AppUser> _users = [];
  bool _hasData = false;

  List<AppUser> get users => List.unmodifiable(_users);
  bool get hasData => _hasData;
  bool get supportsDirectPasswordChange => _repo.supportsDirectPasswordChange;
  bool get supportsEmailEdit => _repo.supportsEmailEdit;

  Stream<List<AppUser>> get stream {
    if (_sub == null) startWatching();
    return _controller.stream;
  }

  void startWatching() {
    if (_sub != null) return;
    _sub = _repo.watchAll().listen(
      (list) {
        _users = list;
        _hasData = true;
        if (!_controller.isClosed) _controller.add(list);
        notifyListeners();
      },
      onError: (Object error, StackTrace stack) {
        if (!_controller.isClosed) _controller.addError(error, stack);
      },
    );
  }

  void stopWatching() {
    _sub?.cancel();
    _sub = null;
    _users = [];
    _hasData = false;
    notifyListeners();
  }

  void restartWatching() {
    stopWatching();
    startWatching();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _controller.close();
    super.dispose();
  }

  Future<AppUser> createUser({
    required String name,
    required String email,
    required UserRole role,
    String password = '',
    bool allowGoogle = false,
  }) =>
      _repo.createUser(
        name: name,
        email: email,
        role: role,
        password: password,
        allowGoogle: allowGoogle,
      );

  Future<AppUser> updateUser({
    required AppUser user,
    String? newPassword,
    required String actingUid,
  }) =>
      _repo.updateUser(
        user: user,
        newPassword: newPassword,
        actingUid: actingUid,
      );

  Future<void> deleteUser({
    required String uid,
    required String actingUid,
  }) =>
      _repo.deleteUser(uid: uid, actingUid: actingUid);
}
