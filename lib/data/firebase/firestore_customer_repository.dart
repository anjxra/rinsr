import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/customer.dart';
import '../repositories/repositories.dart';
import 'firestore_helpers.dart';

/// `customers/{mobile}` with name, mobile, email, stamps and archive state.
class FirestoreCustomerRepository implements CustomerRepository {
  FirestoreCustomerRepository([FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _customers =>
      _db.collection('customers');

  @override
  Stream<List<Customer>> watchAll() => _customers.orderBy('name').snapshots().map(
        (snap) => snap.docs
            .map((d) => Customer(
                  name: (d.data()['name'] as String?) ?? '',
                  mobile: (d.data()['mobile'] as String?) ?? d.id,
                  email: (d.data()['email'] as String?) ?? '',
                  stamps: toInt(d.data()['stamps']),
                  archived: (d.data()['archived'] as bool?) ?? false,
                  archivedAt: toDateOrNull(d.data()['archivedAt']),
                ))
            .toList(),
      );

  @override
  Future<bool> exists(String mobile) async {
    final doc = await _customers.doc(mobile).get();
    return doc.exists;
  }

  @override
  Future<int> ensure(Customer c) async {
    final ref = _customers.doc(c.mobile);
    final doc = await ref.get();
    if (doc.exists) {
      final data = doc.data();
      if ((data?['archived'] as bool?) == true) {
        await ref.update({'archived': false, 'archivedAt': null});
      }
      return toInt(data?['stamps']);
    }
    await ref.set({
      'name': c.name,
      'mobile': c.mobile,
      'email': c.email,
      'stamps': c.stamps,
      'archived': false,
      'archivedAt': null,
    });
    return c.stamps;
  }

  @override
  Future<void> save(Customer c) => _customers.doc(c.mobile).set({
        'name': c.name,
        'mobile': c.mobile,
        'email': c.email,
        'stamps': c.stamps,
        'archived': c.archived,
        'archivedAt': c.archivedAt == null ? null : fromDate(c.archivedAt!),
      });

  @override
  Future<void> setArchived(String mobile, {required bool archived}) =>
      _customers.doc(mobile).update({
        'archived': archived,
        'archivedAt': archived ? fromDate(DateTime.now()) : null,
      });

  @override
  Future<int> addStamp(String mobile) async {
    final ref = _customers.doc(mobile);
    await ref.set({'stamps': FieldValue.increment(1)}, SetOptions(merge: true));
    final doc = await ref.get();
    return toInt(doc.data()?['stamps']);
  }
}
