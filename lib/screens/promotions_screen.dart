import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/content.dart';
import '../state/content_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/image_source_field.dart';

/// Slides shown as an image slider at the top of the store's home page.
class PromotionsScreen extends StatelessWidget {
  const PromotionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ContentStore>();
    final list = store.promotions;
    final live = list.where((p) => p.active).length;
    return PageBody(
      children: [
        PageHeader(
          title: 'Promotions',
          subtitle:
              '$live of ${list.length} showing in the slider at the top of '
              'the store home page',
          actions: [
            ElevatedButton.icon(
              onPressed: () => showPromotionDialog(context, null),
              icon: const Icon(LucideIcons.plus, size: 17),
              label: const Text('Add promotion'),
            ),
          ],
        ),
        if (store.error != null)
          Panel(
            child: Text(
              store.error!,
              style: AppText.sans(13.5, color: AppColors.error),
            ),
          ),
        if (list.isEmpty)
          const Panel(
            child: EmptyState(
              icon: LucideIcons.images,
              title: 'No promotions yet',
              message:
                  'Add an image and a headline. Active promotions slide at '
                  'the top of the store home page, in the order listed here.',
            ),
          )
        else
          for (final (i, p) in list.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Panel(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final narrow = c.maxWidth < 620;
                    final image = ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: narrow ? double.infinity : 220,
                        height: 110,
                        child: PromotionSlide(promotion: p, compact: true),
                      ),
                    );
                    final info = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                p.title.isEmpty ? '(No headline)' : p.title,
                                style: AppText.sans(
                                  15,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ),
                            StatusChip(
                              p.active ? 'Showing' : 'Hidden',
                              p.active
                                  ? const Color(0xFF15803D)
                                  : AppColors.textSecondary,
                              dense: true,
                            ),
                          ],
                        ),
                        if (p.subtitle.isNotEmpty)
                          Text(
                            p.subtitle,
                            style: AppText.sans(
                              13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 4,
                          children: [
                            IconButton(
                              tooltip: 'Move up',
                              onPressed: i == 0
                                  ? null
                                  : () => store.movePromotion(p, -1),
                              icon: const Icon(LucideIcons.arrowUp, size: 17),
                            ),
                            IconButton(
                              tooltip: 'Move down',
                              onPressed: i == list.length - 1
                                  ? null
                                  : () => store.movePromotion(p, 1),
                              icon: const Icon(LucideIcons.arrowDown, size: 17),
                            ),
                            TextButton.icon(
                              onPressed: () => showPromotionDialog(context, p),
                              icon: const Icon(LucideIcons.pencil, size: 15),
                              label: const Text('Edit'),
                            ),
                            TextButton.icon(
                              onPressed: () async {
                                p.active = !p.active;
                                final err = await store.savePromotion(p);
                                if (context.mounted) {
                                  showToast(
                                    context,
                                    err ??
                                        (p.active
                                            ? 'Showing in the store'
                                            : 'Hidden from the store'),
                                  );
                                }
                              },
                              icon: Icon(
                                p.active ? LucideIcons.eyeOff : LucideIcons.eye,
                                size: 15,
                              ),
                              label: Text(p.active ? 'Hide' : 'Show'),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.error,
                              ),
                              onPressed: () async {
                                final ok = await confirmDialog(
                                  context,
                                  title: 'Delete this promotion?',
                                  message:
                                      'It leaves the store slider straight '
                                      'away.',
                                  confirmLabel: 'Delete',
                                );
                                if (!ok || !context.mounted) return;
                                final err = await store.deletePromotion(p);
                                if (context.mounted) {
                                  showToast(
                                    context,
                                    err ?? 'Promotion deleted',
                                  );
                                }
                              },
                              icon: const Icon(LucideIcons.trash2, size: 15),
                              label: const Text('Delete'),
                            ),
                          ],
                        ),
                      ],
                    );
                    return narrow
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [image, const SizedBox(height: 12), info],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              image,
                              const SizedBox(width: 16),
                              Expanded(child: info),
                            ],
                          );
                  },
                ),
              ),
            ),
      ],
    );
  }
}

/// A slide as the store shows it: the image with the text over it.
class PromotionSlide extends StatelessWidget {
  const PromotionSlide({
    super.key,
    required this.promotion,
    this.compact = false,
  });
  final Promotion promotion;
  final bool compact;

  @override
  Widget build(BuildContext context) => _slide(compact);

  Widget _slide(bool compact) {
    final p = promotion;
    return Stack(
      fit: StackFit.expand,
      children: [
        p.imageUrl.isEmpty
            ? Container(color: AppColors.background)
            : Image.network(
                p.imageUrl,
                webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: AppColors.background,
                  alignment: Alignment.center,
                  child: const Icon(LucideIcons.imageOff),
                ),
              ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xAA000000), Color(0x00000000)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.all(compact ? 10 : 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (p.title.isNotEmpty)
                Text(
                  p.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.serif(compact ? 15 : 28, color: Colors.white),
                ),
              if (p.subtitle.isNotEmpty)
                Text(
                  p.subtitle,
                  maxLines: compact ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sans(compact ? 11 : 14, color: Colors.white),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Adds ([existing] null) or edits a promotion.
Future<void> showPromotionDialog(BuildContext context, Promotion? existing) =>
    showDialog<void>(
      context: context,
      builder: (_) => _PromotionDialog(existing: existing),
    );

class _PromotionDialog extends StatefulWidget {
  const _PromotionDialog({this.existing});
  final Promotion? existing;

  @override
  State<_PromotionDialog> createState() => _PromotionDialogState();
}

class _PromotionDialogState extends State<_PromotionDialog> {
  late final Promotion _p =
      widget.existing ?? context.read<ContentStore>().newPromotion();
  late final _image = TextEditingController(text: _p.imageUrl);
  late final _title = TextEditingController(text: _p.title);
  late final _subtitle = TextEditingController(text: _p.subtitle);
  late bool _active = _p.active;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_image, _title, _subtitle]) {
      c.dispose();
    }
    super.dispose();
  }

  Promotion get _draft => Promotion(
    id: _p.id,
    imageUrl: _image.text.trim(),
    title: _title.text.trim(),
    subtitle: _subtitle.text.trim(),
    active: _active,
    sortOrder: _p.sortOrder,
  );

  Future<void> _save() async {
    final d = _draft;
    if (!d.imageUrl.startsWith('http')) {
      setState(() => _error = 'Upload an image, or enter its full URL');
      return;
    }
    setState(() => _saving = true);
    final err = await context.read<ContentStore>().savePromotion(d);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _error = err;
      });
      return;
    }
    Navigator.pop(context);
    showToast(
      context,
      widget.existing == null ? 'Promotion added' : 'Promotion saved',
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget field(
      TextEditingController c,
      String label, {
      String? hint,
      int? max,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        maxLength: max,
        onChanged: (_) => setState(() => _error = null),
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Add promotion' : 'Edit promotion',
        style: AppText.serif(22),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, minWidth: 340),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: AspectRatio(
                  aspectRatio: 16 / 6,
                  child: PromotionSlide(
                    promotion: _draft,
                    compact: MediaQuery.sizeOf(context).width < 760,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Preview. Wide images (about 1600 × 600) look best.',
                style: AppText.sans(12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ImageSourceField(
                  controller: _image,
                  folder: 'promotions/${_p.id}',
                  label: 'Image URL *',
                  onChanged: () => setState(() => _error = null),
                ),
              ),
              field(_title, 'Headline', hint: 'e.g. Ramadan offers', max: 120),
              field(
                _subtitle,
                'Text (optional)',
                hint: 'e.g. Up to 20% off dates and nuts',
                max: 200,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                title: Text(
                  'Show in the store',
                  style: AppText.sans(14, weight: FontWeight.w600),
                ),
              ),
              if (_error != null)
                Text(_error!, style: AppText.sans(13, color: AppColors.error)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: Text(widget.existing == null ? 'Add promotion' : 'Save'),
        ),
      ],
    );
  }
}
