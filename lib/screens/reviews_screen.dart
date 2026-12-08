import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/feedback.dart';
import '../state/feedback_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Customer reviews: new ones wait here until approved. Approving shows a
/// review on the store and counts it in the product's rating.
class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key});

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  /// A [ReviewStatus] name, or `all`.
  String _filter = ReviewStatus.pending.name;

  Future<void> _moderate(AdminReview r, ReviewStatus? status) async {
    if (status == null) {
      final ok = await confirmDialog(
        context,
        title: 'Delete this review?',
        message:
            'The review by ${r.name} is removed for good'
            '${r.status == ReviewStatus.approved ? ' and no longer counts in the rating' : ''}.',
      );
      if (!ok || !mounted) return;
    }
    final err = await context.read<FeedbackStore>().moderate(r, status);
    if (!mounted) return;
    showToast(
      context,
      err ??
          switch (status) {
            ReviewStatus.approved => 'Review published',
            ReviewStatus.rejected => 'Review hidden',
            ReviewStatus.pending => 'Review moved back to pending',
            null => 'Review deleted',
          },
      icon: err == null ? null : LucideIcons.circleAlert,
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FeedbackStore>();
    final list = [
      for (final r in store.reviews)
        if (_filter == 'all' || r.status.name == _filter) r,
    ];
    return PageBody(
      children: [
        PageHeader(
          title: 'Reviews',
          subtitle:
              '${store.pendingReviews} waiting for approval · '
              '${store.reviews.length} in total',
          actions: [
            FilterDropdown<String>(
              value: _filter,
              icon: LucideIcons.listFilter,
              items: {
                for (final s in ReviewStatus.values) s.name: s.label,
                'all': 'All reviews',
              },
              onChanged: (v) => setState(() => _filter = v),
            ),
          ],
        ),
        if (!store.reviewsLoaded)
          const Panel(
            child: Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (store.reviewsError != null)
          Panel(
            child: EmptyState(
              icon: LucideIcons.cloudOff,
              title: 'Reviews unavailable',
              message: store.reviewsError!,
            ),
          )
        else if (list.isEmpty)
          Panel(
            child: EmptyState(
              icon: LucideIcons.messageSquare,
              title: _filter == ReviewStatus.pending.name
                  ? 'Nothing to approve'
                  : 'No reviews',
              message: 'Reviews customers write on the store appear here.',
            ),
          )
        else
          for (final r in list) ...[
            _ReviewCard(review: r, onModerate: (s) => _moderate(r, s)),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _ReviewCard extends StatelessWidget {
  final AdminReview review;
  final void Function(ReviewStatus? status) onModerate;
  const _ReviewCard({required this.review, required this.onModerate});

  @override
  Widget build(BuildContext context) {
    final r = review;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              InkWell(
                onTap: () => context.go('/products/${r.productId}'),
                child: Text(
                  r.productName.isEmpty ? r.productId : r.productName,
                  style: AppText.sans(
                    14.5,
                    weight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
              StatusChip(r.status.label, r.status.color, dense: true),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 1; i <= 5; i++)
                Icon(
                  i <= r.rating ? Icons.star_rounded : Icons.star_outline,
                  size: 17,
                  color: AppColors.gold,
                ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  [
                    r.name,
                    if (r.createdAt != null) formatDateTime(r.createdAt!),
                  ].join(' · '),
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sans(12.5, color: AppColors.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(r.text, style: AppText.sans(14, height: 1.5)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (r.status != ReviewStatus.approved)
                ElevatedButton.icon(
                  onPressed: () => onModerate(ReviewStatus.approved),
                  icon: const Icon(LucideIcons.check, size: 16),
                  label: const Text('Approve'),
                ),
              if (r.status != ReviewStatus.rejected)
                OutlinedButton.icon(
                  onPressed: () => onModerate(ReviewStatus.rejected),
                  icon: const Icon(LucideIcons.eyeOff, size: 16),
                  label: Text(
                    r.status == ReviewStatus.approved ? 'Unpublish' : 'Reject',
                  ),
                ),
              TextButton.icon(
                onPressed: () => onModerate(null),
                icon: const Icon(LucideIcons.trash2, size: 16),
                label: const Text('Delete'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
