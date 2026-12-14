import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbars.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/rinsr_logo.dart';
import '../../core/widgets/star_rating.dart';
import '../../models/feedback_entry.dart';
import '../feedback/feedback_provider.dart';
import '../shop/shop_code_banner.dart';
import '../shop/shop_provider.dart';
import 'session_provider.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _ownerName = TextEditingController();
  final _shopName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _googleBusy = false;
  bool _setupMode = false;

  @override
  void dispose() {
    _ownerName.dispose();
    _shopName.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _submitForm() async {
    if (_busy || _googleBusy || !_formKey.currentState!.validate()) return;
    final session = context.read<SessionProvider>();
    final creatingOwner = _setupMode;

    setState(() {
      _busy = true;
      _error = null;
    });

    final String? error;
    if (creatingOwner) {
      error = await session.createInitialOwner(
        name: _ownerName.text,
        email: _email.text,
        password: _password.text,
        allowGoogle: true,
        shopName: _shopName.text,
      );
    } else {
      error = await session.signIn(_email.text, _password.text);
    }

    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _signInWithGoogle() async {
    if (_busy || _googleBusy) return;
    setState(() {
      _googleBusy = true;
      _error = null;
    });

    final outcome = await context.read<SessionProvider>().signInWithGoogle();
    if (!mounted) return;

    setState(() {
      _googleBusy = false;
      if (outcome.error != null) {
        _error = outcome.error;
      }
    });
    if (outcome.cancelled) {
      showMessage(context, 'Google sign-in was cancelled.');
    }
  }

  Future<void> _forgotPassword() async {
    final problem = Validators.email(_email.text);
    if (problem != null) {
      showMessage(context, 'Enter your email above first.', error: true);
      return;
    }
    final error =
        await context.read<SessionProvider>().sendPasswordReset(_email.text);
    if (!mounted) return;
    if (error != null) {
      showMessage(context, error, error: true);
    } else {
      showMessage(
        context,
        'Password reset email sent to ${_email.text.trim()}. Check your inbox.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    final isFirstSetup = !session.hasAnyUser;
    final showOwnerSetup = _setupMode;
    final busyAny = _busy || _googleBusy;

    FeedbackProvider? feedbackProvider;
    try {
      feedbackProvider = context.read<FeedbackProvider>();
    } on ProviderNotFoundException {
      feedbackProvider = null;
    }

    ShopProvider? shopProvider;
    try {
      shopProvider = context.watch<ShopProvider>();
    } on ProviderNotFoundException {
      shopProvider = null;
    }

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 28),
                const Center(child: RinsrLogo(markSize: 74)),
                const SizedBox(height: 8),
                Text(
                  showOwnerSetup
                      ? 'Create your private laundry shop workspace'
                      : 'Sign in to manage orders',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dmSans(
                    fontSize: 15,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 20),
                if (isFirstSetup && !showOwnerSetup) ...[
                  AppCard(
                    color: AppColors.weatherBg,
                    borderColor: AppColors.weatherBorder,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.storefront_outlined,
                                color: AppColors.weatherFg),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'New shop setup',
                                style: GoogleFonts.dmSans(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.weatherFg,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Create your own private owner shop workspace or continue with Google to get started.',
                          style: GoogleFonts.dmSans(
                            fontSize: 13.5,
                            color: AppColors.weatherFg,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SecondaryButton(
                          label: 'Create owner account',
                          icon: Icons.person_add_alt_1_outlined,
                          onPressed: busyAny
                              ? null
                              : () => setState(() {
                                    _setupMode = true;
                                    _error = null;
                                  }),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                AppCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.errorBg,
                            border: Border.all(color: AppColors.errorBorder),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline,
                                  size: 20, color: AppColors.errorFg),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: GoogleFonts.dmSans(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.errorFg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (showOwnerSetup) ...[
                        AppTextField(
                          controller: _ownerName,
                          label: 'Owner name',
                          hint: 'e.g. Gabrielle Lacman',
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.words,
                          validate: Validators.fullName,
                        ),
                        const SizedBox(height: 14),
                        AppTextField(
                          controller: _shopName,
                          label: 'Laundry shop name (optional)',
                          hint: 'e.g. Fresh Spin Laundry',
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.words,
                        ),
                        const SizedBox(height: 14),
                      ],
                      AppTextField(
                        controller: _email,
                        label: 'Email',
                        hint: 'you@example.com',
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        validate: Validators.email,
                      ),
                      const SizedBox(height: 14),
                      AppTextField(
                        controller: _password,
                        label: 'Password',
                        hint: showOwnerSetup
                            ? 'At least 6 characters'
                            : 'Enter your password',
                        obscure: true,
                        showPasswordToggle: true,
                        textInputAction: showOwnerSetup
                            ? TextInputAction.next
                            : TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted:
                            showOwnerSetup ? null : (_) => _submitForm(),
                        validate: showOwnerSetup
                            ? Validators.newPassword
                            : Validators.password,
                      ),
                      if (showOwnerSetup) ...[
                        const SizedBox(height: 14),
                        AppTextField(
                          controller: _confirmPassword,
                          label: 'Confirm password',
                          hint: 'Re-enter password',
                          obscure: true,
                          showPasswordToggle: true,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submitForm(),
                          validate: (v) {
                            if (v != _password.text) {
                              return 'Passwords do not match.';
                            }
                            return null;
                          },
                        ),
                      ],
                      const SizedBox(height: 18),
                      PrimaryButton(
                        label: _busy
                            ? (showOwnerSetup
                                ? 'Creating shop…'
                                : 'Signing in…')
                            : (showOwnerSetup
                                ? 'Create owner account'
                                : 'Sign in'),
                        onPressed: busyAny ? null : _submitForm,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const Expanded(
                              child: Divider(color: AppColors.cardBorder)),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              'or',
                              style: GoogleFonts.dmSans(
                                fontSize: 13,
                                color: AppColors.muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const Expanded(
                              child: Divider(color: AppColors.cardBorder)),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _GoogleSignInButton(
                        busy: _googleBusy,
                        onPressed: busyAny ? null : _signInWithGoogle,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Each new owner gets their own private cloud shop.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.dmSans(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (showOwnerSetup)
                        Center(
                          child: TextButton(
                            onPressed: busyAny
                                ? null
                                : () => setState(() {
                                      _setupMode = false;
                                      _error = null;
                                    }),
                            child: const Text('Back to Sign in'),
                          ),
                        )
                      else ...[
                        Center(
                          child: TextButton(
                            onPressed: busyAny ? null : _forgotPassword,
                            child: const Text('Forgot password?'),
                          ),
                        ),
                        Center(
                          child: TextButton(
                            onPressed: busyAny
                                ? null
                                : () => setState(() {
                                      _setupMode = true;
                                      _error = null;
                                    }),
                            child: const Text(
                                'New shop owner? Create owner account'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (shopProvider != null) ...[
                  const ShopConnectCard(compact: true),
                  const SizedBox(height: 12),
                ],
                AppCard(
                  color: AppColors.primarySoft,
                  borderColor: AppColors.infoBorder,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 14),
                  onTap: () =>
                      Navigator.pushNamed(context, Routes.checkOrder),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.local_laundry_service_outlined,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Customer? Check your order status',
                              style: GoogleFonts.dmSans(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppColors.text,
                              ),
                            ),
                            Text(
                              'Track laundry, book a pickup, or rate us',
                              style: GoogleFonts.dmSans(
                                fontSize: 13,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right,
                          color: AppColors.navActive),
                    ],
                  ),
                ),
                if (feedbackProvider != null) ...[
                  const SizedBox(height: 22),
                  _PublicReviewsSection(
                    provider: feedbackProvider,
                    connectedToShop: shopProvider?.hasShop ?? true,
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GoogleSignInButton extends StatelessWidget {
  const _GoogleSignInButton({
    required this.busy,
    required this.onPressed,
  });

  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.text,
          side: const BorderSide(color: AppColors.inputBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: GoogleFonts.dmSans(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        onPressed: onPressed,
        child: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'G',
                      style: GoogleFonts.dmSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text('Continue with Google'),
                ],
              ),
      ),
    );
  }
}

class _PublicReviewsSection extends StatefulWidget {
  const _PublicReviewsSection({
    required this.provider,
    required this.connectedToShop,
  });

  final FeedbackProvider provider;
  final bool connectedToShop;

  @override
  State<_PublicReviewsSection> createState() => _PublicReviewsSectionState();
}

class _PublicReviewsSectionState extends State<_PublicReviewsSection> {
  late final Stream<List<FeedbackEntry>> _stream =
      widget.provider.watchPublicReviews();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FeedbackEntry>>(
      stream: _stream,
      builder: (context, snapshot) {
        final entries = snapshot.data ?? const <FeedbackEntry>[];
        final avg = FeedbackProvider.average(entries);
        final shown = entries.take(5).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Customer reviews',
                  style: GoogleFonts.dmSans(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
                const Spacer(),
                if (entries.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.weatherBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.weatherBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star_rounded,
                            size: 16, color: AppColors.star),
                        const SizedBox(width: 4),
                        Text(
                          '${avg.toStringAsFixed(1)} (${entries.length})',
                          style: GoogleFonts.dmSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.weatherFg,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (shown.isEmpty)
              AppCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(Icons.rate_review_outlined,
                        color: AppColors.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.connectedToShop
                            ? 'Customer ratings and reviews will appear here after orders are rated.'
                            : 'Connect a Shop Code above to see customer reviews for your laundry shop.',
                        style: GoogleFonts.dmSans(
                          fontSize: 13.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final entry in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                maskCustomerName(entry.customerName),
                                style: GoogleFonts.dmSans(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            StarRating(rating: entry.rating, size: 17),
                          ],
                        ),
                        if (entry.comment.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            entry.comment,
                            style: GoogleFonts.dmSans(
                              fontSize: 13.5,
                              height: 1.4,
                              color: AppColors.text,
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          shortDate(entry.createdAt),
                          style: GoogleFonts.dmSans(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}
