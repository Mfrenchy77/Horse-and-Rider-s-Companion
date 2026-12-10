import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/logo.dart';
import 'package:horseandriderscompanion/CommonWidgets/max_width_box.dart';
import 'package:horseandriderscompanion/MainPages/Delete/delete_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/profile_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});
  static const String name = 'Privacy Policy';
  static const String path = 'PrivacyPolicy';
  static const String rootPath = '/PrivacyPolicy';

  void _close(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(ProfilePage.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AppCubit>();
    final theme = Theme.of(context);
    final bodyStyle = theme.textTheme.bodyMedium?.copyWith(height: 1.5);
    final headingStyle = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
    );

    return AppGlassDialog(
      maxWidth: 680,
      density: AppGlassDensity.frosted,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            onPressed: () => _close(context),
            icon: const Icon(Icons.close),
          ),
          const MaxWidthBox(maxWidth: 500, child: Logo(screenName: '')),
          Text(
            'Privacy Policy',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Effective December 2026 · FrenchFriedTechnologies',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTokens.secondaryTextColor(context),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            "This Privacy Policy explains how Horse & Rider's Companion "
            '(provided by FrenchFriedTechnologies across web, Android, and '
            'iOS) collects, uses, stores, and deletes information when you '
            'use the app or website at horseandriderscompanion.com.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          Text('1. Information We Collect', style: headingStyle),
          const SizedBox(height: 8),
          Text(
            '• Account identity: Your name, email address, user ID, and '
            'profile photo (including from Google Sign-In if you choose it).\n'
            '• Rider & Horse profiles: Bios, notes, optional city/state/ZIP '
            'location fields, Skill Tree progress, instructor verifications, '
            'logbook entries, and horse profiles you create or manage.\n'
            '• Shared content & community activity: Educational Resources '
            'you share or save, ratings, comments, Dictionary or curriculum '
            'suggestions, and uploaded photos or optional PDF files.\n'
            '• Connections: Instructor, student, and horse-sharing '
            'relationships you create inside the app (we do not read your '
            "phone's contact list).\n"
            '• Optional notification preferences & device tokens: Your '
            'alert settings and Firebase Cloud Messaging (FCM) device tokens '
            'if you explicitly enable push notifications on a device.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          Text('2. How We Use Information', style: headingStyle),
          const SizedBox(height: 8),
          Text(
            'We use your information strictly to run the app: signing you '
            'in, keeping rider and horse training progress separate, '
            'supporting instructor connections and verifications, displaying '
            'shared Resources and Dictionary content, enforcing account '
            'security, and sending the optional email or push alerts you '
            'opt into. We do not sell your personal information.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          Text('3. Service Providers & Visibility', style: headingStyle),
          const SizedBox(height: 8),
          Text(
            '• Google Firebase: Provides authentication, Cloud Firestore '
            'storage, Cloud Storage for uploaded images/PDFs, Cloud '
            'Functions, and Firebase Cloud Messaging for optional push '
            'notifications.\n'
            '• Resend: Delivers optional notification emails (such as "New '
            'Resources for skills I\'m learning" and weekly roundups) to '
            'your verified email address when you turn them on. Every '
            'notification email includes a one-click unsubscribe link.\n'
            '• Public & connected visibility: Shared Resources, comments, '
            'and public profile summaries are visible to other users as '
            'indicated in the app. Horse training progress and linked '
            'notes are visible to the horse owner and connected instructors '
            'you authorize.\n'
            '• Mobile advertising: Third-party mobile advertising SDKs '
            '(such as AdMob) are disabled in the current mobile release.',
            style: bodyStyle,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => cubit.openResource(
                  url: 'https://firebase.google.com/support/privacy',
                ),
                child: const Text('Firebase Privacy & Security'),
              ),
              TextButton(
                onPressed: () => cubit.openResource(
                  url: 'https://resend.com/legal/privacy-policy',
                ),
                child: const Text('Resend Privacy Policy'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('4. Data Retention & Account Deletion', style: headingStyle),
          const SizedBox(height: 8),
          Text(
            'You can permanently delete your rider account at any time in '
            'Settings → Delete Account or at '
            'horseandriderscompanion.com/Delete.\n\n'
            '• Permanently deleted: Your login credentials, Rider Profile, '
            'private notes and personal logbook entries, personal Skill Tree '
            'progress and verifications, profile photos, notification '
            'preferences, and push device tokens.\n'
            '• Preserved for community & equine continuity: Owned horse '
            'profiles and their training histories transfer to the platform '
            'administrative account (private horses stay private and your '
            'owner access is removed). Public Resources, comments, and '
            'suggestions remain available with your identity anonymized as '
            '"Deleted User."',
            style: bodyStyle,
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => context.go(DeletePage.path),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Open Account Deletion Page'),
          ),
          const SizedBox(height: 16),
          Text('5. Children & Security', style: headingStyle),
          const SizedBox(height: 8),
          Text(
            "Horse & Rider's Companion is not directed to children under 13, "
            'and we do not knowingly collect personal information from '
            'children under 13. Data is encrypted in transit (HTTPS/TLS) '
            'and protected with authenticated access controls.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          Text('6. Contact Us', style: headingStyle),
          const SizedBox(height: 8),
          Text(
            'Questions about privacy, data access, or account deletion? '
            'Email Matt at horseandriderscompanion@gmail.com.',
            style: bodyStyle,
          ),
        ],
      ),
      actions: <Widget>[
        FilledButton.tonalIcon(
          icon: const Icon(Icons.close),
          onPressed: () => _close(context),
          label: const Text('Close'),
        ),
      ],
    );
  }
}
