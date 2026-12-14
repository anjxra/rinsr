import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/snackbars.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/primary_button.dart';
import '../../models/shop_profile.dart';
import 'shop_provider.dart';

/// Opens a dialog where a customer can enter a 6-character Shop Code to connect
/// to a specific laundry shop's cloud workspace.
Future<ShopProfile?> showShopCodeDialog(BuildContext context) {
  return showDialog<ShopProfile>(
    context: context,
    builder: (_) => const _ShopCodeDialog(),
  );
}

class _ShopCodeDialog extends StatefulWidget {
  const _ShopCodeDialog();

  @override
  State<_ShopCodeDialog> createState() => _ShopCodeDialogState();
}

class _ShopCodeDialogState extends State<_ShopCodeDialog> {
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    try {
      final current = context.read<ShopProvider>().activeShopCode;
      if (current.isNotEmpty) _code.text = current;
    } on ProviderNotFoundException {
      // Optional in isolated widget tests.
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_busy) return;
    final raw = _code.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = 'Please enter the shop’s 6-character Shop Code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final shop = await context.read<ShopProvider>().connectByCode(raw);
      if (!mounted) return;
      Navigator.pop(context, shop);
      showMessage(context, 'Connected to ${shop.shopName} (${shop.shopCode}).');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Connect to a shop',
        style: GoogleFonts.dmSans(fontSize: 20, fontWeight: FontWeight.w800),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter the Shop Code shown on the laundry shop’s Rinsr dashboard.',
              style: GoogleFonts.dmSans(fontSize: 13.5, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            if (_error != null) ...[
              InfoBanner(
                kind: BannerKind.error,
                icon: Icons.error_outline,
                text: _error,
              ),
              const SizedBox(height: 12),
            ],
            AppTextField(
              controller: _code,
              label: 'Shop Code',
              hint: 'e.g. K7M4P2',
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _connect(),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]')),
                LengthLimitingTextInputFormatter(10),
              ],
            ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      actions: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 46),
                ),
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(44, 46),
                ),
                onPressed: _busy ? null : _connect,
                child: Text(_busy ? 'Connecting…' : 'Connect'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Customer-facing Shop Code status bar with a one-tap Change / Connect button.
/// Renders nothing when [ShopProvider] is not in the widget tree (isolated tests).
class ShopConnectCard extends StatelessWidget {
  const ShopConnectCard({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    ShopProvider? shop;
    try {
      shop = context.watch<ShopProvider>();
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }

    if (shop.hasShop) {
      return AppCard(
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: compact ? 10 : 12,
        ),
        child: Row(
          children: [
            const Icon(Icons.storefront_outlined,
                size: 20, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shop.activeShopName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dmSans(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                  Text(
                    'Shop Code: ${shop.activeShopCode}',
                    style: GoogleFonts.dmSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => showShopCodeDialog(context),
              child: const Text('Change'),
            ),
          ],
        ),
      );
    }

    return AppCard(
      color: AppColors.weatherBg,
      borderColor: AppColors.weatherBorder,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.qr_code_2_rounded, color: AppColors.weatherFg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Connect with a Shop Code',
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
            'Enter your laundry shop’s 6-character code to check orders, book a slot, or read reviews.',
            style: GoogleFonts.dmSans(
              fontSize: 13,
              color: AppColors.weatherFg,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          SecondaryButton(
            label: 'Enter Shop Code',
            icon: Icons.storefront_outlined,
            onPressed: () => showShopCodeDialog(context),
          ),
        ],
      ),
    );
  }
}

/// Owner/staff workspace badge displaying the active Shop Name and a one-tap
/// copyable Shop Code pill.
class ShopWorkspaceBanner extends StatelessWidget {
  const ShopWorkspaceBanner({super.key});

  Future<void> _copyCode(BuildContext context, String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (context.mounted) {
      showMessage(context, 'Shop Code $code copied to clipboard.');
    }
  }

  @override
  Widget build(BuildContext context) {
    ShopProvider? shop;
    try {
      shop = context.watch<ShopProvider>();
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    if (!shop.hasShop) return const SizedBox.shrink();

    final code = shop.activeShopCode;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.cloud_done_outlined,
              size: 19,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  shop.activeShopName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
                Text(
                  'Private cloud shop · Code $code',
                  style: GoogleFonts.dmSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(44, 38),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              textStyle: GoogleFonts.dmSans(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: () => _copyCode(context, code),
            icon: const Icon(Icons.copy_rounded, size: 15),
            label: Text(code),
          ),
        ],
      ),
    );
  }
}
