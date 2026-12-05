class Validators {
  Validators._();

  static String? name(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter the customer’s name.';
    }
    return null;
  }

  static String? yourName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your name.';
    }
    return null;
  }

  static String? mobile(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^\d{11}$').hasMatch(digits)) {
      return 'Enter a valid 11-digit mobile number.';
    }
    return null;
  }

  static String? weight(String? value) {
    final parsed = double.tryParse((value ?? '').trim());
    if (parsed == null || parsed <= 0) return 'Must be above zero.';
    return null;
  }

  /// Optional email: empty is fine, otherwise it must look like an email.
  static String? optionalEmail(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  static String? email(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return 'Please enter your email.';
    return optionalEmail(text);
  }

  static String? password(String? value) {
    if (value == null || value.isEmpty) return 'Please enter your password.';
    return null;
  }

  static String? newPassword(String? value) {
    if (value == null || value.isEmpty) return 'Please enter a password.';
    if (value.length < 6) return 'Password must be at least 6 characters.';
    return null;
  }

  static String? fullName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter the full name.';
    }
    return null;
  }

  static String? required(String? value, String message) {
    if (value == null || value.trim().isEmpty) return message;
    return null;
  }

  static String? positiveNumber(String? value) {
    final parsed = double.tryParse((value ?? '').trim());
    if (parsed == null || parsed <= 0) return 'Enter a number above zero.';
    return null;
  }

  static String? nonNegativeNumber(String? value) {
    final parsed = double.tryParse((value ?? '').trim());
    if (parsed == null || parsed < 0) return 'Enter zero or more.';
    return null;
  }

  static String? positiveInt(String? value) {
    final parsed = int.tryParse((value ?? '').trim());
    if (parsed == null || parsed <= 0) return 'Enter a whole number above zero.';
    return null;
  }
}

