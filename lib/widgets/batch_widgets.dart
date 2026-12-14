import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../state/content_store.dart';
import '../theme/app_theme.dart';

const expiredRed = Color(0xFFB91C1C);
const expiringAmber = Color(0xFFB45309);

/// Batches expiring within this many days are flagged.
const expiringSoonDays = 30;

/// A batch number typed by the admin.
class BatchNumberField extends StatelessWidget {
  const BatchNumberField({
    super.key,
    required this.controller,
    this.onChanged,
    this.required = true,
  });

  final TextEditingController controller;
  final VoidCallback? onChanged;
  final bool required;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    onChanged: (_) => onChanged?.call(),
    decoration: const InputDecoration(
      labelText: 'Batch no.',
      prefixIcon: Icon(LucideIcons.layers, size: 17),
    ),
    validator: (v) =>
        required && (v ?? '').trim().isEmpty ? 'Enter the batch no.' : null,
  );
}

/// Picks a batch's expiry date; required, and not in the past.
class ExpiryField extends FormField<DateTime> {
  ExpiryField({
    super.key,
    required DateTime today,
    super.initialValue,
    required ValueChanged<DateTime> onPicked,
    bool required = true,
  }) : super(
         validator: (d) {
           if (d == null) return required ? 'Pick the expiry date' : null;
           if (DateUtils.dateOnly(d).isBefore(DateUtils.dateOnly(today))) {
             return 'Already expired';
           }
           return null;
         },
         builder: (field) => InkWell(
           borderRadius: BorderRadius.circular(10),
           onTap: () async {
             final d = await showDatePicker(
               context: field.context,
               initialDate: field.value ?? today.add(const Duration(days: 180)),
               firstDate: DateUtils.dateOnly(today),
               lastDate: DateTime(today.year + 15),
               helpText: 'Expiry date',
             );
             if (d != null) {
               field.didChange(d);
               onPicked(d);
             }
           },
           child: InputDecorator(
             decoration: InputDecoration(
               labelText: 'Expiry date',
               prefixIcon: const Icon(LucideIcons.calendarClock, size: 17),
               errorText: field.errorText,
             ),
             child: Text(
               field.value == null ? 'Choose' : formatShortDate(field.value!),
               style: AppText.sans(
                 14,
                 color: field.value == null
                     ? AppColors.textSecondary
                     : AppColors.textPrimary,
               ),
             ),
           ),
         ),
       );
}

/// "Expired", "Expires in 12 days" or the date, coloured by urgency.
class ExpiryChip extends StatelessWidget {
  const ExpiryChip({super.key, required this.batch, required this.now});
  final StockBatch batch;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final days = batch.daysLeft(now);
    final (text, color) = days < 0
        ? ('Expired ${formatShortDate(batch.expiry)}', expiredRed)
        : days == 0
        ? ('Expires today', expiredRed)
        : days <= expiringSoonDays
        ? ('Expires in $days day${days == 1 ? '' : 's'}', expiringAmber)
        : ('Exp. ${formatShortDate(batch.expiry)}', AppColors.textSecondary);
    return Text(
      text,
      style: AppText.sans(12, weight: FontWeight.w600, color: color),
    );
  }
}

/// A size's batches: number, expiry and what is left of each, earliest
/// expiry first, plus any units with no batch.
class BatchList extends StatelessWidget {
  const BatchList({
    super.key,
    required this.variant,
    required this.now,
    required this.unit,
  });

  final ProductVariant variant;
  final DateTime now;
  final SaleUnit unit;

  @override
  Widget build(BuildContext context) {
    final batches = variant.batchesByExpiry;
    final loose = variant.unbatched;
    if (batches.isEmpty && loose == 0) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final b in batches)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.layers,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Batch ${b.number}',
                          style: AppText.sans(12.5, weight: FontWeight.w600),
                        ),
                        if (b.warehouseId.isNotEmpty)
                          TextSpan(
                            text:
                                ' · ${context.watch<ContentStore>().warehouseName(b.warehouseId)}',
                            style: AppText.sans(
                              12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        if (b.source.isNotEmpty)
                          TextSpan(
                            text: ' · ${b.source}',
                            style: AppText.sans(
                              12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                ExpiryChip(batch: b, now: now),
                const SizedBox(width: 10),
                SizedBox(
                  width: 78,
                  child: Text(
                    unit.count(b.qty),
                    textAlign: TextAlign.right,
                    style: AppText.sans(12.5, weight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        if (loose > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.package,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'No batch recorded (older stock)',
                    style: AppText.sans(12, color: AppColors.textSecondary),
                  ),
                ),
                SizedBox(
                  width: 78,
                  child: Text(
                    unit.count(loose),
                    textAlign: TextAlign.right,
                    style: AppText.sans(12.5, weight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Picks the warehouse stock goes into. Required once any warehouse
/// exists.
class WarehouseField extends StatelessWidget {
  const WarehouseField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final list = context.watch<ContentStore>().warehouses;
    if (list.isEmpty) {
      return InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Warehouse',
          prefixIcon: Icon(LucideIcons.warehouse, size: 17),
        ),
        child: Text(
          'None set up yet',
          style: AppText.sans(13.5, color: AppColors.textSecondary),
        ),
      );
    }
    final known = list.any((w) => w.id == value);
    return DropdownButtonFormField<String>(
      key: ValueKey('wh-$value-${list.length}'),
      isExpanded: true,
      initialValue: known ? value : null,
      decoration: const InputDecoration(
        labelText: 'Warehouse',
        prefixIcon: Icon(LucideIcons.warehouse, size: 17),
      ),
      items: [
        for (final w in list)
          DropdownMenuItem(
            value: w.id,
            child: Text(w.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => onChanged(v ?? ''),
      validator: (v) => v == null ? 'Pick the warehouse' : null,
    );
  }
}
