import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/confirm_delete_dialog.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/primary_button.dart';
import '../../models/customer.dart';
import 'customers_provider.dart';

class CustomerFormResult {
  const CustomerFormResult({
    required this.message,
    this.mobile,
    this.archivedStateChanged = false,
  });

  final String message;
  final String? mobile;
  final bool archivedStateChanged;
}

Future<CustomerFormResult?> showCustomerFormSheet(
  BuildContext context, {
  Customer? existing,
}) {
  return showModalBottomSheet<CustomerFormResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _CustomerFormSheet(existing: existing),
  );
}

class _CustomerFormSheet extends StatefulWidget {
  const _CustomerFormSheet({this.existing});

  final Customer? existing;

  @override
  State<_CustomerFormSheet> createState() => _CustomerFormSheetState();
}

class _CustomerFormSheetState extends State<_CustomerFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _mobile;
  late final TextEditingController _email;
  String? _error;
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.existing?.name ?? '');
    _mobile = TextEditingController(text: widget.existing?.mobile ?? '');
    _email = TextEditingController(text: widget.existing?.email ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final provider = context.read<CustomersProvider>();
    final cleanMobile = _mobile.text.replaceAll(RegExp(r'\s'), '');
    try {
      if (_isEdit) {
        final existing = widget.existing!;
        final updated = existing.copyWith(
          name: _name.text.trim(),
          mobile: cleanMobile,
          email: _email.text.trim(),
        );
        await provider.updateProfile(existing.mobile, updated);
        if (mounted) {
          Navigator.pop(
            context,
            CustomerFormResult(
              message: 'Customer updated across all records.',
              mobile: cleanMobile,
            ),
          );
        }
        return;
      }

      final duplicate =
          await provider.add(_name.text, cleanMobile, _email.text);
      if (!mounted) return;
      if (duplicate != null) {
        setState(() {
          _busy = false;
          _error = duplicate;
        });
        return;
      }
      Navigator.pop(
        context,
        CustomerFormResult(message: 'Customer added.', mobile: cleanMobile),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = friendlyError(e);
        });
      }
    }
  }

  Future<void> _toggleArchive() async {
    if (_busy || !_isEdit) return;
    final customer = widget.existing!;
    if (!customer.archived) {
      final confirmed = await showConfirmDeleteDialog(
        context,
        title: 'Archive ${customer.name}?',
        message:
            'This hides ${customer.name} from the active list while keeping their order history and stamps. You can restore them anytime.',
        confirmLabel: 'Archive',
        confirmColor: AppColors.primary,
      );
      if (!confirmed || !mounted) return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final provider = context.read<CustomersProvider>();
      if (customer.archived) {
        await provider.restore(customer.mobile);
        if (mounted) {
          Navigator.pop(
            context,
            CustomerFormResult(
              message: 'Customer restored.',
              mobile: customer.mobile,
              archivedStateChanged: true,
            ),
          );
        }
      } else {
        await provider.archive(customer.mobile);
        if (mounted) {
          Navigator.pop(
            context,
            CustomerFormResult(
              message: 'Customer archived.',
              mobile: customer.mobile,
              archivedStateChanged: true,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = friendlyError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final archived = widget.existing?.archived ?? false;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isEdit ? 'Edit customer' : 'Add customer',
                style: GoogleFonts.dmSans(
                    fontSize: 18, fontWeight: FontWeight.w800, color: c.text),
              ),
              if (_isEdit) ...[
                const SizedBox(height: 5),
                Text(
                  'Changes sync to this customer’s orders, bookings, and reviews.',
                  style: GoogleFonts.dmSans(fontSize: 12.5, color: c.muted),
                ),
              ],
              const SizedBox(height: 16),
              if (_error != null) ...[
                InfoBanner(
                  kind: BannerKind.error,
                  icon: Icons.error_outline,
                  text: _error,
                ),
                const SizedBox(height: 14),
              ],
              AppTextField(
                controller: _name,
                label: 'Customer name',
                hint: 'e.g. Maria Santos',
                textInputAction: TextInputAction.next,
                validate: Validators.name,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _mobile,
                label: 'Mobile number',
                hint: '09XX XXX XXXX',
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                validate: Validators.mobile,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
                  LengthLimitingTextInputFormatter(14),
                ],
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _email,
                label: 'Email (optional)',
                hint: 'name@example.com',
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                validate: Validators.optionalEmail,
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                label: _busy ? 'Saving…' : 'Save customer',
                onPressed: _busy ? null : _save,
              ),
              if (_isEdit) ...[
                const SizedBox(height: 10),
                SecondaryButton(
                  label: archived ? 'Restore customer' : 'Archive customer',
                  icon: archived
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                  onPressed: _busy ? null : _toggleArchive,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
