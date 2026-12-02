import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/features/auth/application/auth_link_providers.dart';

/// Says so when an emailed link could not be used. Without it the app opens
/// and nothing happens, and the person thinks sign-up failed.
///
/// Sits above the navigator because the link can arrive on any screen, and
/// only shows a notice: whatever is typed into the screen below stays.
class AuthLinkFailureListener extends ConsumerWidget {
  const AuthLinkFailureListener({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authLinkFailureProvider, (_, next) {
      final failure = next.asData?.value;
      if (failure == null) return;
      AppNotice.showWith(
        ref,
        '$failure',
        title: 'Link not accepted',
        kind: AppNoticeKind.info,
      );
    });
    return child;
  }
}
