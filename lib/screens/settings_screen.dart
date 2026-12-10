import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/repositories.dart';
import '../state/settings_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Store settings. For now: the delivery charges for new orders.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<SettingsStore>();
    return PageBody(
      children: [
        const PageHeader(
          title: 'Settings',
          subtitle: 'Delivery charges for storefront orders',
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Panel(
            title: 'Delivery charges',
            child: store.loaded
                ? _DeliveryForm(
                    // Rebuild the form when the saved values change.
                    key: ValueKey(
                      '${store.delivery?.fee}/${store.delivery?.freeAbove}',
                    ),
                    current: store.delivery,
                  )
                : const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
          ),
        ),
      ],
    );
  }
}

class _DeliveryForm extends StatefulWidget {
  const _DeliveryForm({super.key, required this.current});
  final DeliverySettings? current;

  @override
  State<_DeliveryForm> createState() => _DeliveryFormState();
}

class _DeliveryFormState extends State<_DeliveryForm> {
  final _formKey = GlobalKey<FormState>();
  late final _fee = TextEditingController(
    text: _plain((widget.current ?? DeliverySettings.fallback).fee),
  );
  late final _freeAbove = TextEditingController(
    text: _plain((widget.current ?? DeliverySettings.fallback).freeAbove),
  );
  bool _saving = false;

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  void dispose() {
    _fee.dispose();
    _freeAbove.dispose();
    super.dispose();
  }

  String? _amount(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return 'Required';
    final n = double.tryParse(t);
    if (n == null || n < 0) return 'Enter an amount of 0 or more';
    return null;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final d = DeliverySettings(
      fee: double.parse(_fee.text.trim()),
      freeAbove: double.parse(_freeAbove.text.trim()),
    );
    setState(() => _saving = true);
    final err = await context.read<SettingsStore>().saveDelivery(d);
    if (!mounted) return;
    setState(() => _saving = false);
    showToast(
      context,
      err ?? 'Delivery charges saved. New orders use them from now on.',
      icon: err == null ? null : LucideIcons.circleAlert,
    );
  }

  @override
  Widget build(BuildContext context) {
    final mobile = Breakpoints.isMobile(context);
    final digits = [
      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
    ];
    final fee = TextFormField(
      controller: _fee,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: digits,
      decoration: const InputDecoration(
        labelText: 'Delivery charge (QAR)',
        prefixIcon: Icon(LucideIcons.truck, size: 18),
      ),
      validator: _amount,
    );
    final freeAbove = TextFormField(
      controller: _freeAbove,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: digits,
      decoration: const InputDecoration(
        labelText: 'Free delivery from (QAR)',
        prefixIcon: Icon(LucideIcons.gift, size: 18),
      ),
      validator: _amount,
    );
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.current == null) ...[
            Text(
              'Not set yet. The store will not accept orders until you save '
              'delivery charges.',
              style: AppText.sans(13.5, color: AppColors.error),
            ),
            const SizedBox(height: 14),
          ],
          if (mobile) ...[
            fee,
            const SizedBox(height: 12),
            freeAbove,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: fee),
                const SizedBox(width: 12),
                Expanded(child: freeAbove),
              ],
            ),
          const SizedBox(height: 14),
          AnimatedBuilder(
            animation: Listenable.merge([_fee, _freeAbove]),
            builder: (context, _) {
              final f = double.tryParse(_fee.text.trim());
              final a = double.tryParse(_freeAbove.text.trim());
              return Text(
                f == null || a == null
                    ? ' '
                    : 'Orders under ${qar(a)} pay ${qar(f)} delivery; '
                          'orders of ${qar(a)} or more deliver free. Business '
                          'accounts always get free delivery. No taxes.',
                style: AppText.sans(13.5, color: AppColors.textSecondary),
              );
            },
          ),
          const SizedBox(height: 6),
          Text(
            'Changes apply to new orders only. Orders already placed keep the '
            'charges they were placed with.',
            style: AppText.sans(12.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 18),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.save, size: 17),
              label: const Text('Save delivery charges'),
            ),
          ),
        ],
      ),
    );
  }
}
