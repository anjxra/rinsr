import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_provider.dart';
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
        ? 'My Laundry Shop'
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
    final c = AppColors.of(context);
    final decimal = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];
    final digits = [FilteringTextInputFormatter.digitsOnly];
    ShopProvider? shop;
    try {
      shop = context.watch<ShopProvider>();
    } on ProviderNotFoundException {
      shop = null;
    }
    ThemeProvider? theme;
    try {
      theme = context.watch<ThemeProvider>();
    } on ProviderNotFoundException {
      theme = null;
    }

    return PageScaffold(
      title: 'Settings',
      bottom: PrimaryButton(
        label: _saving ? 'Saving…' : 'Save settings',
        onPressed: _saving ? null : _save,
      ),
      children: [
        if (theme != null) ...[
          _SettingsSectionCard(
            icon: theme.isDark
                ? Icons.dark_mode_outlined
                : Icons.light_mode_outlined,
            title: 'Appearance',
            helper: 'Switch between Light Mode and Dark Mode anytime.',
            child: SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Dark mode',
                style: GoogleFonts.dmSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                ),
              ),
              subtitle: Text(
                theme.isDark ? 'Dark theme enabled' : 'Light theme enabled',
                style: GoogleFonts.dmSans(fontSize: 12, color: c.muted),
              ),
              value: theme.isDark,
              onChanged: theme.setDark,
            ),
          ),
          const SizedBox(height: 14),
        ],
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SettingsSectionCard(
                icon: Icons.storefront_outlined,
                title: 'Shop workspace',
                helper: shop != null && shop.hasShop
                    ? 'Your shop name appears on receipts, SMS notifications, and emails. Your Shop Code is kept here for owner reference.'
                    : 'Your shop name appears on receipts, SMS notifications, and emails.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (shop != null && shop.hasShop) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: c.primarySoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: c.infoBorder),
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
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: c.muted,
                                    ),
                                  ),
                                  Text(
                                    shop.activeShopCode,
                                    style: GoogleFonts.dmSans(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.2,
                                      color: c.navActive,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(44, 38),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                textStyle: GoogleFonts.dmSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onPressed: () =>
                                  _copyShopCode(shop!.activeShopCode),
                              icon: const Icon(Icons.copy_rounded, size: 15),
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
                      hint: 'e.g. Fresh Spin Laundry',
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
    final c = AppColors.of(context);
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: c.primary),
              const SizedBox(width: 8),
              Text(title,
                  style: GoogleFonts.dmSans(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: c.text)),
            ],
          ),
          const SizedBox(height: 10),
          child,
          const SizedBox(height: 8),
          Text(helper,
              style: GoogleFonts.dmSans(fontSize: 12, color: c.muted)),
        ],
      ),
    );
  }
}
