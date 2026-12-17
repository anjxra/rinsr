import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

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
/// Android SIM, Brevo, EmailJS, Semaphore, Twilio, or Cloud Functions adapters
/// implement this same interface.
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
    String? senderName,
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
    String? senderName,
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

/// Sends real transactional receipt emails directly inside the app without
/// leaving the app, configured via `--dart-define` (never hard-coded in source):
///
/// 1) **Brevo** (recommended, free 300/day to any recipient):
///    `--dart-define=BREVO_API_KEY=...`
///    `--dart-define=BREVO_SENDER_EMAIL=you@gmail.com`
///    `--dart-define=BREVO_SENDER_NAME="My Laundry Shop"` (optional fallback;
///    overridden at runtime by the owner's configured Shop Name)
///
/// 2) **EmailJS** (free 200/month via connected Gmail):
///    `--dart-define=EMAILJS_SERVICE_ID=...`
///    `--dart-define=EMAILJS_TEMPLATE_ID=...`
///    `--dart-define=EMAILJS_PUBLIC_KEY=...`
///    `--dart-define=EMAILJS_PRIVATE_KEY=...` (optional)
///
/// Falls back cleanly to [SimulatedNotificationGateway] when no email provider
/// keys are passed at build time.
class LiveEmailSender {
  LiveEmailSender({
    String? brevoApiKey,
    String? brevoSenderEmail,
    String? brevoSenderName,
    String? emailJsServiceId,
    String? emailJsTemplateId,
    String? emailJsPublicKey,
    String? emailJsPrivateKey,
    http.Client? client,
  })  : _brevoApiKey =
            (brevoApiKey ?? const String.fromEnvironment('BREVO_API_KEY')).trim(),
        _brevoSenderEmail = (brevoSenderEmail ??
                const String.fromEnvironment('BREVO_SENDER_EMAIL'))
            .trim(),
        _brevoSenderName = (brevoSenderName ??
                const String.fromEnvironment(
                  'BREVO_SENDER_NAME',
                  defaultValue: 'My Laundry Shop',
                ))
            .trim(),
        _emailJsServiceId = (emailJsServiceId ??
                const String.fromEnvironment('EMAILJS_SERVICE_ID'))
            .trim(),
        _emailJsTemplateId = (emailJsTemplateId ??
                const String.fromEnvironment('EMAILJS_TEMPLATE_ID'))
            .trim(),
        _emailJsPublicKey = (emailJsPublicKey ??
                const String.fromEnvironment('EMAILJS_PUBLIC_KEY'))
            .trim(),
        _emailJsPrivateKey = (emailJsPrivateKey ??
                const String.fromEnvironment('EMAILJS_PRIVATE_KEY'))
            .trim(),
        _client = client ?? http.Client();

  final String _brevoApiKey;
  final String _brevoSenderEmail;
  final String _brevoSenderName;
  final String _emailJsServiceId;
  final String _emailJsTemplateId;
  final String _emailJsPublicKey;
  final String _emailJsPrivateKey;
  final http.Client _client;
  final _fallback = SimulatedNotificationGateway();

  bool get hasBrevo =>
      _brevoApiKey.isNotEmpty && _brevoSenderEmail.isNotEmpty;

  bool get hasEmailJs =>
      _emailJsServiceId.isNotEmpty &&
      _emailJsTemplateId.isNotEmpty &&
      _emailJsPublicKey.isNotEmpty;

  bool get isConfigured => hasBrevo || hasEmailJs;

  Future<NotificationSendResult> send({
    required String email,
    required String subject,
    required String body,
    String? senderName,
  }) async {
    final trimmed = email.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
      return NotificationSendResult(
        success: false,
        provider: hasBrevo ? 'brevo' : (hasEmailJs ? 'emailjs' : 'simulated'),
        error: 'Enter a valid email address.',
      );
    }
    final resolvedShop = (senderName != null && senderName.trim().isNotEmpty)
        ? senderName.trim()
        : (_brevoSenderName.isNotEmpty ? _brevoSenderName : 'My Laundry Shop');

    if (hasBrevo) {
      return _sendViaBrevo(
        toEmail: trimmed,
        subject: subject,
        body: body,
        shopName: resolvedShop,
      );
    }
    if (hasEmailJs) {
      return _sendViaEmailJs(
        toEmail: trimmed,
        subject: subject,
        body: body,
        shopName: resolvedShop,
      );
    }
    return _fallback.sendEmail(
      email: trimmed,
      subject: subject,
      body: body,
      senderName: resolvedShop,
    );
  }

  Future<NotificationSendResult> _sendViaBrevo({
    required String toEmail,
    required String subject,
    required String body,
    required String shopName,
  }) async {
    try {
      final htmlBody = _buildHtmlReceipt(subject, body, shopName: shopName);
      final response = await _client
          .post(
            Uri.https('api.brevo.com', '/v3/smtp/email'),
            headers: {
              'api-key': _brevoApiKey,
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'sender': {
                'name': shopName,
                'email': _brevoSenderEmail,
              },
              'to': [
                {'email': toEmail},
              ],
              'subject': subject,
              'textContent': body,
              'htmlContent': htmlBody,
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return const NotificationSendResult(
          success: true,
          provider: 'brevo',
        );
      }
      final errorMsg = _extractApiError(
        response.body,
        fallback: 'Email service returned HTTP ${response.statusCode}.',
      );
      return NotificationSendResult(
        success: false,
        provider: 'brevo',
        error: errorMsg,
      );
    } catch (_) {
      return const NotificationSendResult(
        success: false,
        provider: 'brevo',
        error:
            'Could not reach the email server. Check your internet connection and try again.',
      );
    }
  }

  Future<NotificationSendResult> _sendViaEmailJs({
    required String toEmail,
    required String subject,
    required String body,
    required String shopName,
  }) async {
    try {
      final payload = <String, dynamic>{
        'service_id': _emailJsServiceId,
        'template_id': _emailJsTemplateId,
        'user_id': _emailJsPublicKey,
        if (_emailJsPrivateKey.isNotEmpty) 'accessToken': _emailJsPrivateKey,
        'template_params': {
          'to_email': toEmail,
          'email': toEmail,
          'shop_name': shopName,
          'subject': subject,
          'message': body,
        },
      };
      final response = await _client
          .post(
            Uri.https('api.emailjs.com', '/api/v1.0/email/send'),
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return const NotificationSendResult(
          success: true,
          provider: 'emailjs',
        );
      }
      return NotificationSendResult(
        success: false,
        provider: 'emailjs',
        error: response.body.trim().isNotEmpty
            ? 'EmailJS error: ${response.body.trim()}'
            : 'EmailJS returned HTTP ${response.statusCode}.',
      );
    } catch (_) {
      return const NotificationSendResult(
        success: false,
        provider: 'emailjs',
        error:
            'Could not reach EmailJS. Check your internet connection and try again.',
      );
    }
  }

  static String _extractApiError(String body, {required String fallback}) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final msg = decoded['message'];
        if (msg is String && msg.trim().isNotEmpty) {
          return msg.trim();
        }
      }
    } catch (_) {}
    return fallback;
  }

  static String _escapeHtml(String input) => input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _buildHtmlReceipt(
    String subject,
    String body, {
    required String shopName,
  }) {
    final escapedShop = _escapeHtml(shopName);
    final escapedTitle = _escapeHtml(subject);
    final lines = body
        .split('\n')
        .map((line) => _escapeHtml(line))
        .join('<br/>');
    return '''
<!DOCTYPE html>
<html>
  <body style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; background:#F1F7F7; padding:24px; color:#10242B;">
    <div style="max-width:520px; margin:0 auto; background:#FFFFFF; border:1px solid #D3E2E4; border-radius:16px; padding:24px;">
      <div style="font-size:20px; font-weight:800; color:#0E7490; margin-bottom:6px;">$escapedShop</div>
      <div style="font-size:15px; font-weight:700; margin-bottom:14px;">$escapedTitle</div>
      <div style="font-size:14px; line-height:1.6; color:#10242B; border-top:1px dashed #D3E2E4; padding-top:14px;">
        $lines
      </div>
      <div style="font-size:12px; color:#44606A; margin-top:18px; border-top:1px solid #EEF4F5; padding-top:12px;">
        Thank you for choosing $escapedShop!
      </div>
    </div>
  </body>
</html>
''';
  }
}

/// Sends real SMS through the Android device's SIM card via [MethodChannel],
/// and real receipt emails via [LiveEmailSender] (Brevo or EmailJS via
/// `--dart-define`, falling back to simulated mode when unconfigured).
class AndroidSmsNotificationGateway implements NotificationGateway {
  AndroidSmsNotificationGateway({LiveEmailSender? emailSender})
      : _emailSender = emailSender ?? LiveEmailSender();

  static const _channel = MethodChannel('com.rinsr.rinsr/sms');
  final LiveEmailSender _emailSender;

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
    String? senderName,
  }) =>
      _emailSender.send(
        email: email,
        subject: subject,
        body: body,
        senderName: senderName,
      );
}
