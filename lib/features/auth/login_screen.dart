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
import '../../core/widgets/theme_mode_button.dart';
import '../../models/feedback_entry.dart';
import '../feedback/feedback_provider.dart';
import '../shop/shop_provider.dart';
import 'session_provider.dart';

enum _PortalTab { owner, customer }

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

  _PortalTab _tab = _PortalTab.owner;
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
    final c = AppColors.of(context);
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
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              const Align(
                alignment: Alignment.centerRight,
                child: ThemeModeButton(bordered: true),
              ),
              const Center(child: RinsrLogo(markSize: 52)),
              const SizedBox(height: 6),
              Text(
                _tab == _PortalTab.customer
                    ? 'Track your laundry, book a slot, or read reviews'
                    : (showOwnerSetup
                        ? 'Create your laundry shop account'
                        : 'Sign in to manage your laundry shop'),
                textAlign: TextAlign.center,
                style: GoogleFonts.dmSans(
                  fontSize: 13,
                  color: c.muted,
                ),
              ),
              const SizedBox(height: 14),
              _RoleTabBar(
                value: _tab,
                onChanged: (next) => setState(() {
                  _tab = next;
                  _error = null;
                }),
              ),
              const SizedBox(height: 14),
              if (_tab == _PortalTab.owner)
                _buildOwnerTab(
                  c: c,
                  isFirstSetup: isFirstSetup,
                  showOwnerSetup: showOwnerSetup,
                  busyAny: busyAny,
                )
              else
                _buildCustomerTab(
                  feedbackProvider: feedbackProvider,
                  shopProvider: shopProvider,
                ),
              const SizedBox(height: 22),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOwnerTab({
    required AppPalette c,
    required bool isFirstSetup,
    required bool showOwnerSetup,
    required bool busyAny,
  }) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isFirstSetup && !showOwnerSetup) ...[
            AppCard(
              color: c.weatherBg,
              borderColor: c.weatherBorder,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.storefront_outlined,
                          size: 18, color: c.weatherFg),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'New shop setup',
                          style: GoogleFonts.dmSans(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: c.weatherFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Create your owner account or continue with Google to get started.',
                    style: GoogleFonts.dmSans(
                      fontSize: 12.5,
                      color: c.weatherFg,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 8),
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
            const SizedBox(height: 12),
          ],
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.errorBg,
                      border: Border.all(color: c.errorBorder),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline,
                            size: 18, color: c.errorFg),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: GoogleFonts.dmSans(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: c.errorFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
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
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _shopName,
                    label: 'Laundry shop name (optional)',
                    hint: 'e.g. Fresh Spin Laundry',
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: 12),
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
                const SizedBox(height: 12),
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
                  onSubmitted: showOwnerSetup ? null : (_) => _submitForm(),
                  validate: showOwnerSetup
                      ? Validators.newPassword
                      : Validators.password,
                ),
                if (showOwnerSetup) ...[
                  const SizedBox(height: 12),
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
                const SizedBox(height: 14),
                PrimaryButton(
                  label: _busy
                      ? (showOwnerSetup ? 'Creating shop…' : 'Signing in…')
                      : (showOwnerSetup ? 'Create owner account' : 'Sign in'),
                  onPressed: busyAny ? null : _submitForm,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: Divider(color: c.cardBorder)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        'or',
                        style: GoogleFonts.dmSans(
                          fontSize: 12,
                          color: c.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Expanded(child: Divider(color: c.cardBorder)),
                  ],
                ),
                const SizedBox(height: 12),
                _GoogleSignInButton(
                  busy: _googleBusy,
                  onPressed: busyAny ? null : _signInWithGoogle,
                ),
                const SizedBox(height: 6),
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
                      child:
                          const Text('New shop owner? Create owner account'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerTab({
    required FeedbackProvider? feedbackProvider,
    required ShopProvider? shopProvider,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CustomerActionCard(
          icon: Icons.search_rounded,
          title: 'Check my order',
          subtitle: 'Track laundry status with your unique order # & mobile',
          highlighted: true,
          onTap: () => Navigator.pushNamed(context, Routes.checkOrder),
        ),
        const SizedBox(height: 10),
        _CustomerActionCard(
          icon: Icons.calendar_today_outlined,
          title: 'Book a drop-off or pickup',
          subtitle: 'Choose a date and time slot in advance',
          onTap: () => Navigator.pushNamed(context, Routes.book),
        ),
        if (feedbackProvider != null) ...[
          const SizedBox(height: 18),
          _PublicReviewsSection(
            provider: feedbackProvider,
            connectedToShop: shopProvider?.hasShop ?? true,
          ),
        ],
      ],
    );
  }
}

class _RoleTabBar extends StatelessWidget {
  const _RoleTabBar({
    required this.value,
    required this.onChanged,
  });

  final _PortalTab value;
  final ValueChanged<_PortalTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.primarySoft,
        border: Border.all(color: c.cardBorder),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: _RoleTabButton(
              icon: Icons.storefront_outlined,
              label: 'Owner',
              selected: value == _PortalTab.owner,
              onTap: () => onChanged(_PortalTab.owner),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _RoleTabButton(
              icon: Icons.local_laundry_service_outlined,
              label: 'Customer',
              selected: value == _PortalTab.customer,
              onTap: () => onChanged(_PortalTab.customer),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleTabButton extends StatelessWidget {
  const _RoleTabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: selected ? c.surface : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      elevation: selected ? 0.5 : 0,
      shadowColor: c.primary.withValues(alpha: 0.12),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: 40,
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 17,
                color: selected ? c.navActive : c.muted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.dmSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? c.navActive : c.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerActionCard extends StatelessWidget {
  const _CustomerActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AppCard(
      color: highlighted ? c.primarySoft : c.surface,
      borderColor: highlighted ? c.infoBorder : c.cardBorder,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: highlighted ? c.primary : c.primarySoft,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              icon,
              size: 19,
              color: highlighted ? c.onPrimary : c.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.dmSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: c.text,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  style: GoogleFonts.dmSans(
                    fontSize: 12,
                    color: c.muted,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, size: 20, color: c.navActive),
        ],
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
    final c = AppColors.of(context);
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: c.surface,
          foregroundColor: c.text,
          side: BorderSide(color: c.inputBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: GoogleFonts.dmSans(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        onPressed: onPressed,
        child: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.primarySoft,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      'G',
                      style: GoogleFonts.dmSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: c.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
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
    final c = AppColors.of(context);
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
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: c.text,
                  ),
                ),
                const Spacer(),
                if (entries.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.weatherBg,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: c.weatherBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.star_rounded, size: 14, color: c.star),
                        const SizedBox(width: 3),
                        Text(
                          '${avg.toStringAsFixed(1)} (${entries.length})',
                          style: GoogleFonts.dmSans(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: c.weatherFg,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (shown.isEmpty)
              AppCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(Icons.rate_review_outlined, size: 19, color: c.muted),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        widget.connectedToShop
                            ? 'Customer ratings and reviews will appear here after orders are rated.'
                            : 'Check your order above to view customer reviews for your laundry shop.',
                        style: GoogleFonts.dmSans(
                          fontSize: 12.5,
                          color: c.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final entry in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                maskCustomerName(entry.customerName),
                                style: GoogleFonts.dmSans(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: c.text,
                                ),
                              ),
                            ),
                            StarRating(rating: entry.rating, size: 15),
                          ],
                        ),
                        if (entry.comment.trim().isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            entry.comment,
                            style: GoogleFonts.dmSans(
                              fontSize: 12.5,
                              height: 1.4,
                              color: c.text,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          shortDate(entry.createdAt),
                          style: GoogleFonts.dmSans(
                            fontSize: 11,
                            color: c.muted,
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
