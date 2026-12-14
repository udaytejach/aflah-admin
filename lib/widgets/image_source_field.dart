import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../services/image_storage.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// An image given either way: pasted as a URL, or uploaded from the
/// library to Firebase Storage.
///
/// With [onAdd] it collects several images: each URL added or file
/// uploaded is handed to [onAdd] and the field clears. Without it the
/// field holds one image, and an upload fills it in.
class ImageSourceField extends StatefulWidget {
  const ImageSourceField({
    super.key,
    required this.controller,
    required this.folder,
    this.label = 'Image URL',
    this.onAdd,
    this.onChanged,
    this.validator,
  });

  final TextEditingController controller;

  /// Where uploads go, under images/, e.g. products/abc.
  final String folder;
  final String label;
  final ValueChanged<String>? onAdd;
  final VoidCallback? onChanged;
  final String? Function(String?)? validator;

  @override
  State<ImageSourceField> createState() => _ImageSourceFieldState();
}

class _ImageSourceFieldState extends State<ImageSourceField> {
  bool _busy = false;
  String _status = '';
  double? _progress;

  bool get _multiple => widget.onAdd != null;

  void _addUrl() {
    final url = widget.controller.text.trim();
    if (!url.startsWith('http')) {
      showToast(
        context,
        'Enter a full image URL (https://…)',
        icon: LucideIcons.circleAlert,
      );
      return;
    }
    widget.onAdd!(url);
    widget.controller.clear();
  }

  Future<void> _upload() async {
    final storage = context.read<ImageStorage>();
    final List<PickedImage> picked;
    try {
      picked = await storage.pick(multiple: _multiple);
    } catch (e) {
      if (mounted) {
        showToast(
          context,
          'Could not open the library: $e',
          icon: LucideIcons.circleAlert,
        );
      }
      return;
    }
    if (picked.isEmpty || !mounted) return;
    setState(() {
      _busy = true;
      _progress = 0;
    });
    var done = 0;
    final failed = <String>[];
    for (final (i, img) in picked.indexed) {
      setState(() {
        _status = picked.length == 1
            ? 'Uploading ${img.name}'
            : 'Uploading ${i + 1} of ${picked.length}';
        _progress = 0;
      });
      try {
        final url = await storage.upload(
          img,
          folder: widget.folder,
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
        );
        if (!mounted) return;
        done++;
        if (_multiple) {
          widget.onAdd!(url);
        } else {
          widget.controller.text = url;
          widget.onChanged?.call();
        }
      } on ImageUploadFailure catch (e) {
        failed.add(e.message);
      } catch (e) {
        failed.add('Could not upload ${img.name}: $e');
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = '';
      _progress = null;
    });
    if (failed.isNotEmpty) {
      showToast(context, failed.join('\n'), icon: LucideIcons.circleAlert);
    } else if (done > 0) {
      showToast(
        context,
        done == 1 ? 'Image uploaded' : '$done images uploaded',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final upload = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      onPressed: _busy ? null : _upload,
      icon: const Icon(LucideIcons.upload, size: 16),
      label: Text(_multiple ? 'Upload photos' : 'Upload'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: widget.controller,
                enabled: !_busy,
                validator: widget.validator,
                onChanged: (_) => widget.onChanged?.call(),
                onFieldSubmitted: _multiple ? (_) => _addUrl() : null,
                decoration: InputDecoration(
                  labelText: widget.label,
                  hintText: 'Paste a link, or upload',
                ),
              ),
            ),
            if (_multiple) ...[
              const SizedBox(width: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
                onPressed: _busy ? null : _addUrl,
                child: const Text('Add'),
              ),
            ],
            const SizedBox(width: 8),
            upload,
          ],
        ),
        if (_busy) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(value: _progress),
          const SizedBox(height: 4),
          Text(
            '$_status · ${((_progress ?? 0) * 100).round()}%',
            style: AppText.sans(12, color: AppColors.textSecondary),
          ),
        ] else ...[
          const SizedBox(height: 4),
          Text(
            'JPG, PNG, WebP, GIF or AVIF, up to 10 MB. Uploads are stored in '
            'Firebase Storage.',
            style: AppText.sans(12, color: AppColors.textSecondary),
          ),
        ],
      ],
    );
  }
}
