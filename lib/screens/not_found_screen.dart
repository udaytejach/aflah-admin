import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../widgets/common.dart';

class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      const EmptyState(
        icon: LucideIcons.searchX,
        title: 'Page not found',
        message: 'That page does not exist, or the record was deleted.',
      ),
      Center(
        child: ElevatedButton(
          onPressed: () => context.go('/'),
          child: const Text('Back to dashboard'),
        ),
      ),
    ],
  );
}
