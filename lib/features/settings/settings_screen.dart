import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/snackbars.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../shop/shop_provider.dart';
import 'settings_provider.dart';

/// Screen 14 (owner only).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _shopName;
  late final TextEditingController _price;
  late final TextEditingController _rush;
  late final TextEditingController _slots;
  late final TextEditingController _stamps;
  late final TextEditingController _location;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<SettingsProvider>().settings;
    String initialShopName = s.shopName;
    try {
      final activeName = context.read<ShopProvider>().activeShopName;
      if (activeName.isNotEmpty) initialShopName = activeName;
    } on ProviderNotFoundException {
      // Optional in isolated widget tests.
    }
    _shopName = TextEditingController(text: initialShopName);
    _price = TextEditingController(text: _num(s.pricePerKg));
    _rush = TextEditingController(text: _num(s.rushFee));
    _slots = TextEditingController(text: '${s.bookingsPerSlot}');
    _stamps = TextEditingController(text: '${s.stampsForDiscount}');
    _location = TextEditingController(text: s.shopLocation);
  }

  static String _num(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  void dispose() {
    _shopName.dispose();
    _price.dispose();
    _rush.dispose();
    _slots.dispose();
    _stamps.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _copyShopCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      showMessage(context, 'Shop Code $code copied to clipboard.');
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final provider = context.read<SettingsProvider>();
    ShopProvider? shop;
    try {
      shop = context.read<ShopProvider>();
    } on ProviderNotFoundException {
      shop = null;
    }
    final cleanShopName = _shopName.text.trim().isEmpty
        ? 'Rinsr Laundry'
        : _shopName.text.trim();
    try {
      await provider.save(
        provider.settings.copyWith(
          shopName: cleanShopName,
          pricePerKg: double.parse(_price.text.trim()),
          rushFee: double.parse(_rush.text.trim()),
          bookingsPerSlot: int.parse(_slots.text.trim()),
          stampsForDiscount: int.parse(_stamps.text.trim()),
          shopLocation: _location.text.trim(),
        ),
      );
      if (shop != null && shop.hasShop) {
        await shop.renameShop(cleanShopName);
      }
      if (mounted) showMessage(context, 'Settings saved.');
    } catch (e) {
      if (mounted) showMessage(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final decimal = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];
    final digits = [FilteringTextInputFormatter.digitsOnly];
    ShopProvider? shop;
    try {
      shop = context.watch<ShopProvider>();
    } on ProviderNotFoundException {
      shop = null;
    }

    return PageScaffold(
      title: 'Settings',
      bottom: PrimaryButton(
        label: _saving ? 'Saving…' : 'Save settings',
        onPressed: _saving ? null : _save,
      ),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            'Owner only',
            style: GoogleFonts.dmSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.navActive,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SettingsSectionCard(
                icon: Icons.storefront_outlined,
                title: 'Shop workspace',
                helper: shop != null && shop.hasShop
                    ? 'Share your Shop Code with customers so they can check orders, book slots, and view reviews for your shop.'
                    : 'Your shop name appears on receipts and customer screens.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (shop != null && shop.hasShop) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.infoBorder),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Shop Code',
                                    style: GoogleFonts.dmSans(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                  Text(
                                    shop.activeShopCode,
                                    style: GoogleFonts.dmSans(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.4,
                                      color: AppColors.navActive,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _copyShopCode(shop!.activeShopCode),
                              icon: const Icon(Icons.copy_rounded, size: 17),
                              label: const Text('Copy'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    AppTextField(
                      controller: _shopName,
                      label: 'Shop name',
                      hint: 'e.g. Rinsr Laundry',
                      textCapitalization: TextCapitalization.words,
                      validate: (v) =>
                          Validators.required(v, 'Please enter your shop name.'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _SettingsSectionCard(
                icon: Icons.payments_outlined,
                title: 'Pricing',
                helper:
                    'The price per kilo is used to compute every order total.',
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _price,
                        label: 'Price per kilo (₱)',
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: decimal,
                        validate: Validators.positiveNumber,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppTextField(
                        controller: _rush,
                        label: 'Rush fee (₱)',
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: decimal,
                        validate: Validators.nonNegativeNumber,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _SettingsSectionCard(
                icon: Icons.event_available_outlined,
                title: 'Bookings & loyalty',
                helper:
                    'A time slot that reaches its limit is shown as full to customers.',
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _slots,
                        label: 'Bookings per slot',
                        keyboardType: TextInputType.number,
                        inputFormatters: digits,
                        validate: Validators.positiveInt,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppTextField(
                        controller: _stamps,
                        label: 'Stamps for discount',
                        keyboardType: TextInputType.number,
                        inputFormatters: digits,
                        validate: Validators.positiveInt,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _SettingsSectionCard(
                icon: Icons.wb_sunny_outlined,
                title: 'Weather forecast',
                helper:
                    'Used to get the weather forecast for the estimated ready date.',
                child: AppTextField(
                  controller: _location,
                  label: 'Shop location',
                  hint: 'City or barangay',
                  validate: (v) =>
                      Validators.required(v, 'Please enter the shop location.'),
                ),
              ),
              const SizedBox(height: 14),
              AppCard(
                onTap: () => Navigator.pushNamed(context, Routes.users),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.manage_accounts_outlined,
                          color: AppColors.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'User management',
                            style: GoogleFonts.dmSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Add staff accounts, roles, and Google sign-in access',
                            style: GoogleFonts.dmSans(
                              fontSize: 13,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: AppColors.muted),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({
    required this.icon,
    required this.title,
    required this.helper,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String helper;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(title,
                  style: GoogleFonts.dmSans(
                      fontSize: 16, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 12),
          child,
          const SizedBox(height: 8),
          Text(helper,
              style: GoogleFonts.dmSans(fontSize: 13, color: AppColors.muted)),
        ],
      ),
    );
  }
}
