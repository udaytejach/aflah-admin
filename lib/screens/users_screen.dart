import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/company.dart';
import '../data/user_repository.dart';
import '../models/app_user.dart';
import '../state/user_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Customers (who sign up on the store) and business owners (created here).
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key, this.initialRole});

  /// `customer` or `business` from `?type=`.
  final String? initialRole;

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  /// `all`, `customer` or `business`.
  late String _type = switch (widget.initialRole) {
    'customer' || 'business' => widget.initialRole!,
    _ => 'all',
  };
  String _query = '';

  Future<void> _addBusinessOwner() async {
    final created = await showDialog<(AppUser, String)>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _BusinessOwnerDialog(),
    );
    if (created == null || !mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _CredentialsDialog(user: created.$1, password: created.$2),
    );
  }

  Future<void> _setActive(AppUser u, bool active) async {
    if (!active) {
      final ok = await confirmDialog(
        context,
        title: 'Disable ${u.name}?',
        message:
            'They will be signed out of the store and won\'t be able to log in '
            'until you enable the account again.',
        confirmLabel: 'Disable',
      );
      if (!ok || !mounted) return;
    }
    final err = await context.read<UserStore>().setActive(u, active);
    if (!mounted) return;
    showToast(
      context,
      err ?? (active ? '${u.name} can log in again' : '${u.name} is disabled'),
      icon: err == null ? null : LucideIcons.circleAlert,
    );
  }

  Future<void> _sendReset(AppUser u) async {
    final ok = await confirmDialog(
      context,
      title: 'Send password reset to ${u.name}?',
      message:
          'We will email ${u.email} a link to choose a new password. Their '
          'current password keeps working until they change it.',
      confirmLabel: 'Send email',
      destructive: false,
    );
    if (!ok || !mounted) return;
    final err = await context.read<UserStore>().sendPasswordReset(u);
    if (!mounted) return;
    showToast(
      context,
      err ?? 'Password reset email sent to ${u.email}',
      icon: err == null ? LucideIcons.mailCheck : LucideIcons.circleAlert,
    );
  }

  Widget _resetButton(AppUser u) => u.role == UserRole.business
      ? IconButton(
          tooltip: 'Send password reset email',
          icon: const Icon(LucideIcons.keyRound, size: 18),
          onPressed: () => _sendReset(u),
        )
      : const SizedBox.shrink();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<UserStore>();
    final q = _query.trim().toLowerCase();
    final list = store.users.where((u) {
      if (_type != 'all' && u.role.name != _type) return false;
      if (q.isEmpty) return true;
      return [
        u.name,
        u.email,
        u.phone,
        u.businessName,
      ].any((f) => f.toLowerCase().contains(q));
    }).toList();

    return PageBody(
      children: [
        PageHeader(
          title: 'Users',
          subtitle:
              '${store.count(UserRole.customer)} customers · '
              '${store.count(UserRole.business)} business owners',
          actions: [
            ElevatedButton.icon(
              onPressed: _addBusinessOwner,
              icon: const Icon(LucideIcons.plus, size: 17),
              label: const Text('Add business owner'),
            ),
          ],
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SearchField(
              hint: 'Search name, email, phone or business',
              width: 340,
              onChanged: (v) => setState(() => _query = v),
            ),
            FilterDropdown<String>(
              value: _type,
              icon: LucideIcons.users,
              items: const {
                'all': 'All users',
                'customer': 'Customers',
                'business': 'Business owners',
              },
              onChanged: (v) => setState(() => _type = v),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (store.loading)
          const Panel(
            child: Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (store.error != null)
          Panel(
            child: EmptyState(
              icon: LucideIcons.cloudOff,
              title: 'Accounts unavailable',
              message: store.error!,
            ),
          )
        else if (list.isEmpty)
          Panel(
            child: EmptyState(
              icon: LucideIcons.users,
              title: store.users.isEmpty ? 'No users yet' : 'No users found',
              message: store.users.isEmpty
                  ? 'Customers appear here when they sign up on the store. '
                        'Add a business owner to give them a login.'
                  : 'Try another search or filter.',
            ),
          )
        else
          AdminTable<AppUser>(
            items: list,
            minWidth: 900,
            columns: [
              TableCol(
                'Name',
                (u) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      u.name.isEmpty ? '—' : u.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sans(13.5, weight: FontWeight.w700),
                    ),
                    Text(
                      u.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sans(12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
                flex: 2.6,
              ),
              TableCol(
                'Type',
                (u) => StatusChip(u.role.label, u.role.color, dense: true),
                flex: 1.3,
              ),
              TableCol(
                'Business',
                (u) => Text(
                  u.businessName.isEmpty ? '—' : u.businessName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sans(13),
                ),
                flex: 1.8,
              ),
              TableCol(
                'Phone',
                (u) => Text(
                  u.phone.isEmpty ? '—' : u.phone,
                  style: AppText.sans(13),
                ),
                flex: 1.3,
              ),
              TableCol(
                'Joined',
                (u) => Text(
                  u.createdAt == null ? '—' : formatDate(u.createdAt!),
                  style: AppText.sans(13),
                ),
                flex: 1.1,
              ),
              TableCol(
                'Can log in',
                (u) =>
                    Switch(value: u.active, onChanged: (v) => _setActive(u, v)),
                flex: 0.9,
              ),
              TableCol('Password', _resetButton, flex: 0.8),
            ],
            mobileCard: (u) => Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        u.businessName.isEmpty
                            ? u.name
                            : '${u.name} · ${u.businessName}',
                        style: AppText.sans(14, weight: FontWeight.w700),
                      ),
                      Text(
                        u.email,
                        style: AppText.sans(
                          12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          StatusChip(u.role.label, u.role.color, dense: true),
                          if (!u.active)
                            const StatusChip(
                              'Disabled',
                              AppColors.error,
                              dense: true,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                _resetButton(u),
                Switch(value: u.active, onChanged: (v) => _setActive(u, v)),
              ],
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------- Add business owner --

/// 10 characters without look-alikes (0/O, 1/l/I), easy to read out.
String generatePassword([Random? rng]) {
  const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = rng ?? Random.secure();
  return List.generate(10, (_) => chars[r.nextInt(chars.length)]).join();
}

class _BusinessOwnerDialog extends StatefulWidget {
  const _BusinessOwnerDialog();

  @override
  State<_BusinessOwnerDialog> createState() => _BusinessOwnerDialogState();
}

class _BusinessOwnerDialogState extends State<_BusinessOwnerDialog> {
  final _form = GlobalKey<FormState>();
  final _business = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController(text: generatePassword());
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_business, _name, _email, _phone, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _req(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final password = _password.text.trim();
    try {
      final user = await context.read<UserStore>().createBusinessOwner(
        NewBusinessOwner(
          businessName: _business.text.trim(),
          name: _name.text.trim(),
          email: _email.text.trim().toLowerCase(),
          phone: _phone.text.trim(),
          password: password,
        ),
      );
      if (mounted) Navigator.pop(context, (user, password));
    } on UserRepoFailure catch (f) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = f.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Add business owner', style: AppText.serif(24)),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Creates a login for the store website. You\'ll get the '
                  'details to share on the next screen.',
                  style: AppText.sans(13, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _business,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'Business name'),
                  validator: _req,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _name,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'Owner name'),
                  validator: _req,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email (their login)',
                  ),
                  validator: (v) {
                    final s = (v ?? '').trim();
                    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)
                        ? null
                        : 'Enter a valid email';
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _phone,
                  enabled: !_busy,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Mobile number',
                    hintText: '+974 5555 1234',
                  ),
                  validator: _req,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _password,
                  enabled: !_busy,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: 'Generated for you. You can change it.',
                    suffixIcon: IconButton(
                      tooltip: 'New password',
                      onPressed: _busy
                          ? null
                          : () => setState(
                              () => _password.text = generatePassword(),
                            ),
                      icon: const Icon(LucideIcons.refreshCw, size: 17),
                    ),
                  ),
                  validator: (v) => (v ?? '').trim().length < 6
                      ? 'At least 6 characters'
                      : null,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: AppText.sans(13, color: AppColors.error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Create login'),
        ),
      ],
    );
  }
}

// -------------------------------------------------------- Share credentials --

class _CredentialsDialog extends StatelessWidget {
  const _CredentialsDialog({required this.user, required this.password});

  final AppUser user;
  final String password;

  String get _message =>
      'Hello ${user.name},\n\n'
      'Your AFLAH business account for ${user.businessName} is ready.\n\n'
      'Website: ${Company.storefrontUrl}\n'
      'Email: ${user.email}\n'
      'Password: $password\n\n'
      'Log in from "My Account" on the website.';

  @override
  Widget build(BuildContext context) {
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: AppText.sans(13, color: AppColors.textSecondary),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: AppText.sans(13.5, weight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    return AlertDialog(
      title: Text('Login created', style: AppText.serif(24)),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Share these details with ${user.name}. The password is not '
              'shown again after you close this.',
              style: AppText.sans(13.5, height: 1.5),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  line('Business', user.businessName),
                  line('Website', Company.storefrontUrl),
                  line('Email', user.email),
                  line('Password', password),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: _message));
            if (context.mounted) showToast(context, 'Login details copied');
          },
          icon: const Icon(LucideIcons.copy, size: 16),
          label: const Text('Copy login details'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
