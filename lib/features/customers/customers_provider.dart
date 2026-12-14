import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/repositories/repositories.dart';
import '../../models/customer.dart';

class CustomersProvider extends ChangeNotifier {
  CustomersProvider(this._repo);

  final CustomerRepository _repo;
  final _controller = StreamController<List<Customer>>.broadcast();
  StreamSubscription<List<Customer>>? _sub;

  List<Customer> _customers = [];
  bool _hasData = false;

  List<Customer> get customers => List.unmodifiable(_customers);
  bool get hasData => _hasData;

  Stream<List<Customer>> get stream {
    if (_sub == null) startWatching();
    return _controller.stream;
  }

  void startWatching() {
    if (_sub != null) return;
    _sub = _repo.watchAll().listen(
      (list) {
        _customers = list;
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
    _customers = [];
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

  static List<Customer> search(
    List<Customer> list,
    String query, {
    bool archivedOnly = false,
  }) {
    final scoped =
        list.where((c) => c.archived == archivedOnly).toList();
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return scoped;
    return scoped
        .where((c) =>
            c.name.toLowerCase().contains(q) ||
            c.mobile.replaceAll(' ', '').contains(q.replaceAll(' ', '')))
        .toList();
  }

  Customer? byMobile(String mobile) {
    final clean = mobile.replaceAll(RegExp(r'\s'), '');
    for (final c in _customers) {
      if (c.mobile == clean) return c;
    }
    return null;
  }

  /// Returns an error message, or null when saved.
  Future<String?> add(String name, String mobile, String email) async {
    final clean = mobile.replaceAll(RegExp(r'\s'), '');
    if (byMobile(clean) != null || await _repo.exists(clean)) {
      return 'A customer with this mobile number already exists or is archived.';
    }
    await _repo.save(
      Customer(name: name.trim(), mobile: clean, email: email.trim()),
    );
    return null;
  }

  Future<void> update(Customer customer) => _repo.save(customer);

  Future<void> updateProfile(String previousMobile, Customer updated) =>
      _repo.updateProfile(previousMobile, updated);

  Future<void> archive(String mobile) =>
      _repo.setArchived(mobile, archived: true);

  Future<void> restore(String mobile) =>
      _repo.setArchived(mobile, archived: false);

  /// Makes sure an order's customer exists and returns their stamp count.
  Future<int> ensure(String name, String mobile, String email) async {
    final clean = mobile.replaceAll(RegExp(r'\s'), '');
    return _repo.ensure(
      Customer(name: name.trim(), mobile: clean, email: email.trim()),
    );
  }

  /// Each completed order adds a stamp and returns the new total.
  Future<int> addStamp(String mobile) =>
      _repo.addStamp(mobile.replaceAll(RegExp(r'\s'), ''));
}
