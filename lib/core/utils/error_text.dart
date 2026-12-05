import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sqflite/sqflite.dart';

import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/repositories.dart';

/// Turns any failure into a message that is safe to show on screen.
String friendlyError(Object error) {
  if (error is AuthFailure) {
    return error.message;
  }
  if (error is DomainException) {
    return error.message;
  }
  if (error is SlotFullException) {
    return 'That time slot is full. Please choose another one.';
  }
  if (error is BookingAlreadyOrderedException) {
    return 'Order #${error.orderNo} was already created for this booking.';
  }
  if (error is FormatException || error is ArgumentError) {
    return 'Please check the values you entered and try again.';
  }
  if (error is SocketException || error is TimeoutException) {
    return 'Network connection error. Please check your internet and try again.';
  }
  if (error is DatabaseException) {
    if (error.isUniqueConstraintError()) {
      return 'A record with those unique details already exists.';
    }
    return 'Could not save to the device database. Please try again.';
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
