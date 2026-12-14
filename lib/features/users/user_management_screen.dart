import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbars.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/confirm_delete_dialog.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/selectable_chip.dart';
import '../../core/widgets/status_chip.dart';
import '../../models/app_user.dart';
import '../../models/enums.dart';
import '../auth/session_provider.dart';
import 'users_provider.dart';

/// Owner-only screen to create, edit, enable/disable, and remove staff or owner
/// accounts inside the owner's isolated cloud shop workspace.
class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  Future<void> _openForm([AppUser? existing]) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _UserFormSheet(existing: existing),
    );
    if (result != null && mounted) {
      showMessage(context, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usersProvider = context.read<UsersProvider>();
    final currentUid = context.watch<SessionProvider>().user?.uid;

    return PageScaffold(
      title: 'User management',
      trailing: SizedBox(
        height: 44,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: () => _openForm(),
          icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
          label: const Text('Add staff'),
        ),
      ),
      children: [
        const InfoBanner(
          kind: BannerKind.info,
          icon: Icons.admin_panel_settings_outlined,
          title: 'Owner only · Shop team accounts',
          text:
              'Staff accounts added here sign in to your private cloud shop on any phone using email/password or Google Sign-In.',
        ),
        const SizedBox(height: 16),
        StreamBuilder<List<AppUser>>(
          stream: usersProvider.stream,
          initialData: usersProvider.hasData ? usersProvider.users : null,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    friendlyError(snapshot.error!),
                    style: const TextStyle(color: AppColors.error),
                  ),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              );
            }

            final users = snapshot.data!;
            if (users.isEmpty) {
              return AppCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Icon(Icons.group_outlined,
                        size: 38, color: AppColors.muted),
                    const SizedBox(height: 10),
                    Text(
                      'No staff or owner accounts yet.',
                      style: GoogleFonts.dmSans(
                        fontSize: 15,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              );
            }

            return Column(
              children: [
                for (final u in users)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _UserTile(
                      user: u,
                      isSelf: u.uid == currentUid,
                      onTap: () => _openForm(u),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _UserTile extends StatelessWidget {
  const _UserTile({
    required this.user,
    required this.isSelf,
    required this.onTap,
  });

  final AppUser user;
  final bool isSelf;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isOwner = user.role == UserRole.owner;
    final authLabel = switch ((user.hasPassword, user.allowGoogle)) {
      (true, true) => 'Password & Google',
      (true, false) => 'Password only',
      (false, true) => 'Google Sign-In',
      (false, false) => 'No sign-in method',
    };

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor:
                user.active ? AppColors.primarySoft : AppColors.receivedBg,
            child: Text(
              initials(user.name),
              style: GoogleFonts.dmSans(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: user.active ? AppColors.navActive : AppColors.muted,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        isSelf ? '${user.name} (You)' : user.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dmSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  user.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 13.5,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    StatusChip(
                      label: isOwner ? 'Owner' : 'Staff',
                      background: isOwner
                          ? AppColors.primarySoft
                          : AppColors.washingBg,
                      foreground:
                          isOwner ? AppColors.navActive : AppColors.washingFg,
                    ),
                    StatusChip(
                      label: user.active ? 'Active' : 'Disabled',
                      background:
                          user.active ? AppColors.readyBg : AppColors.errorBg,
                      foreground:
                          user.active ? AppColors.readyFg : AppColors.errorFg,
                    ),
                    StatusChip(
                      label: authLabel,
                      background: AppColors.receivedBg,
                      foreground: AppColors.receivedFg,
                    ),
                    if (user.pendingInvite)
                      const StatusChip(
                        label: 'Pending Google sign-in',
                        background: AppColors.weatherBg,
                        foreground: AppColors.weatherFg,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right, size: 20, color: AppColors.muted),
        ],
      ),
    );
  }
}

class _UserFormSheet extends StatefulWidget {
  const _UserFormSheet({this.existing});

  final AppUser? existing;

  @override
  State<_UserFormSheet> createState() => _UserFormSheetState();
}

class _UserFormSheetState extends State<_UserFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  late UserRole _role;
  late bool _allowGoogle;
  late bool _active;
  String? _error;
  bool _busy = false;
  bool _sendingReset = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _email = TextEditingController(text: e?.email ?? '');
    _role = e?.role ?? UserRole.staff;
    _allowGoogle = e?.allowGoogle ?? false;
    _active = e?.active ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _sendResetEmail() async {
    final target = widget.existing;
    if (target == null || _sendingReset || _busy) return;
    setState(() {
      _sendingReset = true;
      _error = null;
    });
    final err =
        await context.read<SessionProvider>().sendPasswordReset(target.email);
    if (!mounted) return;
    setState(() => _sendingReset = false);
    if (err != null) {
      setState(() => _error = err);
    } else {
      Navigator.pop(
        context,
        'Password reset email sent to ${target.email}.',
      );
    }
  }

  Future<void> _save() async {
    if (_busy || _sendingReset || !_formKey.currentState!.validate()) return;

    final usersProvider = context.read<UsersProvider>();
    final showPasswordFields =
        !_isEdit || usersProvider.supportsDirectPasswordChange;
    final pw = showPasswordFields ? _password.text : '';
    final cpw = showPasswordFields ? _confirmPassword.text : '';

    if (pw.isNotEmpty && pw != cpw) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }
    if (!_isEdit && !_allowGoogle && pw.length < 6) {
      setState(() => _error =
          'Enter a password of at least 6 characters, or enable Google Sign-In.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final session = context.read<SessionProvider>();
    final actingUid = session.user?.uid ?? '';

    try {
      if (_isEdit) {
        final existing = widget.existing!;
        final updated = await usersProvider.updateUser(
          user: existing.copyWith(
            name: _name.text.trim(),
            email: usersProvider.supportsEmailEdit
                ? _email.text.trim()
                : existing.email,
            role: _role,
            allowGoogle: _allowGoogle,
            active: _active,
          ),
          newPassword: pw.isEmpty ? null : pw,
          actingUid: actingUid,
        );
        session.updateCurrentUser(updated);
        if (mounted) Navigator.pop(context, 'Account updated.');
      } else {
        await usersProvider.createUser(
          name: _name.text.trim(),
          email: _email.text.trim(),
          role: _role,
          password: pw,
          allowGoogle: _allowGoogle,
        );
        if (mounted) {
          Navigator.pop(
            context,
            pw.isEmpty && _allowGoogle
                ? 'Google staff invite created for ${_email.text.trim()}.'
                : 'Staff account created.',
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

  Future<void> _delete() async {
    if (_busy || _sendingReset || !_isEdit) return;
    final target = widget.existing!;
    final confirmed = await showConfirmDeleteDialog(
      context,
      title: 'Remove ${target.name}?',
      message:
          'They will immediately lose access to this shop workspace on all devices.',
      confirmLabel: 'Remove',
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final actingUid = context.read<SessionProvider>().user?.uid ?? '';
      await context.read<UsersProvider>().deleteUser(
            uid: target.uid,
            actingUid: actingUid,
          );
      if (mounted) Navigator.pop(context, 'Account removed.');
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
    final usersProvider = context.read<UsersProvider>();
    final currentUid = context.read<SessionProvider>().user?.uid;
    final isSelf = widget.existing?.uid == currentUid;
    final showPasswordFields =
        !_isEdit || usersProvider.supportsDirectPasswordChange;
    final canEditEmail = !_isEdit || usersProvider.supportsEmailEdit;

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
                _isEdit ? 'Edit account' : 'Add staff account',
                style: GoogleFonts.dmSans(
                    fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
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
                label: 'Full name',
                hint: 'e.g. Juan Dela Cruz',
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                validate: Validators.fullName,
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _email,
                label: canEditEmail
                    ? 'Email address'
                    : 'Email address (read-only)',
                hint: 'staff@myshop.com',
                readOnly: !canEditEmail,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validate: Validators.email,
              ),
              const SizedBox(height: 14),
              Text(
                'Role',
                style: GoogleFonts.dmSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  SelectableChip(
                    label: 'Staff',
                    selected: _role == UserRole.staff,
                    onTap: () => setState(() => _role = UserRole.staff),
                  ),
                  const SizedBox(width: 8),
                  SelectableChip(
                    label: 'Owner',
                    selected: _role == UserRole.owner,
                    onTap: () => setState(() => _role = UserRole.owner),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Allow Google Sign-In',
                  style: GoogleFonts.dmSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  'Add their Gmail before their first sign-in so Continue with Google joins your shop automatically.',
                  style:
                      GoogleFonts.dmSans(fontSize: 13, color: AppColors.muted),
                ),
                value: _allowGoogle,
                onChanged: (v) => setState(() => _allowGoogle = v),
              ),
              if (_isEdit)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Active account',
                    style: GoogleFonts.dmSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    isSelf
                        ? 'Currently signed-in account cannot be disabled.'
                        : 'Disabled accounts cannot sign in or access shop data.',
                    style: GoogleFonts.dmSans(
                        fontSize: 13, color: AppColors.muted),
                  ),
                  value: _active,
                  onChanged: isSelf ? null : (v) => setState(() => _active = v),
                ),
              if (showPasswordFields) ...[
                const SizedBox(height: 10),
                AppTextField(
                  controller: _password,
                  label: _isEdit
                      ? 'New password (optional)'
                      : _allowGoogle
                          ? 'Password (optional when Google enabled)'
                          : 'Password',
                  hint: 'At least 6 characters',
                  obscure: true,
                  showPasswordToggle: true,
                  textInputAction: TextInputAction.next,
                  validate: (v) {
                    final text = v ?? '';
                    if (!_isEdit && !_allowGoogle) {
                      return Validators.newPassword(text);
                    }
                    if (text.isNotEmpty && text.length < 6) {
                      return 'Password must be at least 6 characters.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _confirmPassword,
                  label: 'Confirm password',
                  hint: 'Re-enter password',
                  obscure: true,
                  showPasswordToggle: true,
                  textInputAction: TextInputAction.done,
                  validate: (v) {
                    if (_password.text.isNotEmpty && v != _password.text) {
                      return 'Passwords do not match.';
                    }
                    return null;
                  },
                ),
              ] else if (widget.existing?.hasPassword == true) ...[
                const SizedBox(height: 10),
                SecondaryButton(
                  label: _sendingReset
                      ? 'Sending reset email…'
                      : 'Send password reset email',
                  icon: Icons.lock_reset_outlined,
                  onPressed: (_busy || _sendingReset) ? null : _sendResetEmail,
                ),
              ],
              const SizedBox(height: 20),
              PrimaryButton(
                label: _busy
                    ? 'Saving…'
                    : _isEdit
                        ? 'Save changes'
                        : 'Create account',
                onPressed: (_busy || _sendingReset) ? null : _save,
              ),
              if (_isEdit && !isSelf) ...[
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'Remove account',
                  icon: Icons.delete_outline,
                  onPressed: (_busy || _sendingReset) ? null : _delete,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
