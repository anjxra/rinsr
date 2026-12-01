import 'package:cloud_firestore/cloud_firestore.dart';

import '../../data/repositories/repositories.dart';

/// Turns any failure into a message that is safe to show on screen.
String friendlyError(Object error) {
  if (error is SlotFullException) {
    return 'That time slot is full. Please choose another one.';
  }
  if (error is BookingAlreadyOrderedException) {
    return 'Order #${error.orderNo} was already created for this booking.';
  }
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return 'You do not have permission to do that.';
      case 'unavailable':
      case 'network-request-failed':
      case 'deadline-exceeded':
        return 'No internet connection. Please check it and try again.';
      case 'not-found':
        return 'That item no longer exists.';
    }
  }
  return 'Something went wrong. Please try again.';
}
