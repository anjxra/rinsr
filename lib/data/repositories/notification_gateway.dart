import 'package:flutter/services.dart';

class NotificationSendResult {
  const NotificationSendResult({
    required this.success,
    required this.provider,
    this.error = '',
  });

  final bool success;
  final String provider;
  final String error;
}

/// Provider boundary for SMS and email delivery.
/// In simulated mode this validates inputs without charging a real provider.
/// Android SIM, Semaphore, Twilio, or Cloud Functions adapters implement this same interface.
abstract class NotificationGateway {
  Future<bool> ensureSmsPermission() async => true;

  Future<NotificationSendResult> sendSms({
    required String mobile,
    required String message,
  });

  Future<NotificationSendResult> sendEmail({
    required String email,
    required String subject,
    required String body,
  });
}

class SimulatedNotificationGateway implements NotificationGateway {
  @override
  Future<bool> ensureSmsPermission() async => true;

  @override
  Future<NotificationSendResult> sendSms({
    required String mobile,
    required String message,
  }) async {
    final digits = mobile.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^\d{11}$').hasMatch(digits)) {
      return const NotificationSendResult(
        success: false,
        provider: 'simulated',
        error: 'Enter a valid 11-digit mobile number.',
      );
    }
    return const NotificationSendResult(success: true, provider: 'simulated');
  }

  @override
  Future<NotificationSendResult> sendEmail({
    required String email,
    required String subject,
    required String body,
  }) async {
    final trimmed = email.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
      return const NotificationSendResult(
        success: false,
        provider: 'simulated',
        error: 'Enter a valid email address.',
      );
    }
    return const NotificationSendResult(success: true, provider: 'simulated');
  }
}

/// Sends real SMS through the Android device's SIM card via [MethodChannel].
/// Email receipts remain simulated when no backend email provider is connected.
class AndroidSmsNotificationGateway implements NotificationGateway {
  static const _channel = MethodChannel('com.rinsr.rinsr/sms');
  final _fallbackEmail = SimulatedNotificationGateway();

  @override
  Future<bool> ensureSmsPermission() async {
    try {
      final granted = await _channel.invokeMethod<bool>('ensurePermission');
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<NotificationSendResult> sendSms({
    required String mobile,
    required String message,
  }) async {
    final digits = mobile.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^\d{11}$').hasMatch(digits)) {
      return const NotificationSendResult(
        success: false,
        provider: 'android_sms',
        error: 'Enter a valid 11-digit mobile number.',
      );
    }

    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'sendSms',
        {'mobile': digits, 'message': message},
      );
      final ok = (res?['success'] as bool?) ?? false;
      final error = (res?['error'] as String?) ?? '';
      return NotificationSendResult(
        success: ok,
        provider: 'android_sms',
        error: ok
            ? ''
            : (error.isEmpty ? 'SMS could not be sent via SIM.' : error),
      );
    } on MissingPluginException {
      return const NotificationSendResult(
        success: false,
        provider: 'android_sms',
        error: 'SIM SMS is only supported on Android devices.',
      );
    } on PlatformException catch (e) {
      return NotificationSendResult(
        success: false,
        provider: 'android_sms',
        error: e.message ?? 'Could not send SMS via SIM.',
      );
    }
  }

  @override
  Future<NotificationSendResult> sendEmail({
    required String email,
    required String subject,
    required String body,
  }) =>
      _fallbackEmail.sendEmail(email: email, subject: subject, body: body);
}
