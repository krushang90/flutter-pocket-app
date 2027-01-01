import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/profile/member_profile.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/validation/field_validators.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../plan_setup/data/final9_prefs_store.dart';

/// Returns the 6-digit OTP, or null when closed.
class _DeleteOtpSheet extends StatefulWidget {
  const _DeleteOtpSheet();

  @override
  State<_DeleteOtpSheet> createState() => _DeleteOtpSheetState();
}

class _DeleteOtpSheetState extends State<_DeleteOtpSheet> {
  var _code = '';
  var _showError = false;

  @override
  Widget build(BuildContext context) {
    return CanvasSheetBody(
      title: 'Confirm with OTP',
      children: [
        const Text(
          'Enter the OTP sent to your mobile to delete this account.',
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
        const SizedBox(height: 12),
        PocketOtpBoxes(
          errorText: _showError ? otpError(_code) : null,
          onChanged: (value) => setState(() => _code = value),
        ),
        const SizedBox(height: 14),
        PocketPrimaryButton(
          label: 'Delete account',
          onPressed: () {
            if (otpError(_code) != null) {
              setState(() => _showError = true);
              scrollToFirstError(context);
              return;
            }
            Navigator.pop(context, _code);
          },
        ),
      ],
    );
  }
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    final name = memberDisplayName(profile);
    final phone = formatPhoneLabel('${nested['phone'] ?? nested['mobile'] ?? ref.watch(authControllerProvider).phone ?? ''}');
    final email = '${nested['email'] ?? ''}'.trim();
    final dob = '${nested['date_of_birth'] ?? nested['dob'] ?? ''}';
    final gender = memberGender(profile);
    final city = '${nested['address_line'] ?? nested['city'] ?? nested['address']?['city'] ?? ''}';
    final weight = nested['weight_kg'];
    final height = nested['height_cm'];
    final prefs = ref.watch(final9PrefsProvider).prefs;
    final initial = name.trim().isEmpty ? 'P' : name.trim()[0].toUpperCase();

    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: AppColors.orange,
                  child: Text(
                    initial,
                    style: const TextStyle(
                      color: AppColors.onOrange,
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Settings',
                        style: TextStyle(
                          color: AppColors.navy,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        phone.isEmpty ? name : '$name · $phone',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const _Section('Profile'),
            _Group(
              children: [
                _Row(
                  title: 'Name',
                  value: name,
                  subtitle: "Edit any time · can't be empty",
                  onTap: () => context.push('/app/name'),
                ),
                _Row(
                  title: 'Mobile',
                  value: 'Verified',
                  subtitle: '${phone.isEmpty ? 'Mobile' : phone} · change with an OTP',
                  onTap: () => context.push('/app/change-mobile'),
                ),
                _Row(
                  title: 'Email',
                  value: email.isEmpty ? 'Optional' : 'Verified',
                  subtitle: email.isEmpty ? 'Optional' : 'Optional · $email',
                  onTap: () => context.push('/app/email'),
                ),
                _Row(
                  title: 'Date of birth',
                  value: dob.isEmpty ? '' : formatDobRow(dob),
                  onTap: () => context.push('/app/dob'),
                ),
                _Row(
                  title: 'Gender',
                  value: _genderLabel(gender),
                  subtitle: 'Male · Female · Other · Prefer not to say',
                  onTap: () => context.push('/app/gender'),
                ),
                _Row(
                  title: 'Address',
                  value: city.isEmpty ? 'Required' : '',
                  subtitle: city.isEmpty ? 'Required' : city,
                  onTap: () => context.push('/app/address'),
                ),
                _Row(
                  title: 'My Body',
                  value: '${_plainNum(weight, '—')} kg · ${_plainNum(height, '—')} cm',
                  subtitle: 'Weight, height, BMI, units',
                  onTap: () => context.push('/app/my-body'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const _Section('Off/On'),
            _Group(
              children: [
                _Row(
                  title: 'Favourites ♥',
                  value: '${ref.watch(pocketUiProvider).favourites.length}',
                  onTap: () => context.push('/app/favourites'),
                ),
                _Row(
                  title: "Don't show again",
                  value: '${prefs.dontShowAgainIds.length}',
                  onTap: () => context.push('/app/dont-show'),
                ),
                _Row(
                  title: 'Show safety warning during workouts',
                  value: prefs.safetyWarningEnabled || prefs.medicalProblems.isNotEmpty ? 'On' : 'Off',
                  subtitle: prefs.medicalProblems.isNotEmpty
                      ? 'Locked on while a medical problem is ticked'
                      : null,
                  onTap: () => context.push('/app/safety-off'),
                ),
                _Row(
                  title: 'Workout reminders',
                  value: formatReminderTime(prefs.reminderHour, prefs.reminderMinute),
                  onTap: () => context.push('/app/reminders'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const _Section('Account & Legal'),
            _Group(
              children: [
                _Row(
                  title: 'Platform consent',
                  value: 'Agreed',
                  onTap: () => context.push('/app/legal', extra: 'consent'),
                ),
                _Row(
                  title: 'Terms and privacy',
                  value: '',
                  onTap: () => context.push('/app/legal', extra: 'terms'),
                ),
                _Row(
                  title: 'Membership',
                  value: '',
                  onTap: () => context.push('/app/membership'),
                ),
                _Row(
                  title: 'Rate the app',
                  value: '',
                  subtitle: "Opens Pocket's page in the App Store / Google Play",
                  onTap: () async {
                final ui = ref.read(pocketUiProvider);
                await ref.read(pocketUiProvider.notifier).patch(
                      ui.copyWith(
                        ratingPausedUntil: DateTime.now()
                            .add(const Duration(days: 365))
                            .toIso8601String(),
                      ),
                    );
                await InAppReview.instance.openStoreListing();
              },
            ),
                _Row(
                  title: 'Help',
                  value: '',
                  subtitle: 'Answers to common questions · My Voice (also the ? on Home)',
                  onTap: () => context.push('/app/help'),
                ),
                _Row(
                  title: 'Log out',
                  value: '',
                  onTap: () async {
                    final ok = await showCanvasSheet<bool>(
                      context: context,
                      child: CanvasSheetBody(
                        title: 'Log out?',
                        children: [
                          const Text(
                            'You can sign in again with your mobile number or your verified email (OTP).',
                            style: TextStyle(color: AppColors.muted, height: 1.35),
                          ),
                          const SizedBox(height: 14),
                          PocketPrimaryButton(
                            label: 'Log out',
                            onPressed: () => Navigator.pop(context, true),
                          ),
                          const SizedBox(height: 8),
                          PocketGhostButton(
                            label: 'Stay signed in',
                            onPressed: () => Navigator.pop(context, false),
                          ),
                        ],
                      ),
                    );
                    if (ok != true) return;
                    await ref.read(authControllerProvider.notifier).signOut();
                    if (context.mounted) context.go('/login');
                  },
                ),
                _Row(
                  title: 'Delete account',
                  value: '',
                  danger: true,
                  onTap: () async {
                final ok = await showCanvasSheet<bool>(
                  context: context,
                  child: CanvasSheetBody(
                    title: 'Delete account',
                    children: [
                      Text(
                        contentCopy(
                          ref.read(memberDashboardProvider).value?.content ??
                              const {},
                          'delete.body',
                          'Your account is paused for 30 days. Log in during that time and tap Restore my account to keep it.',
                        ),
                        style: const TextStyle(color: AppColors.muted, height: 1.35),
                      ),
                      const SizedBox(height: 14),
                      PocketPrimaryButton(
                        label: 'Delete account',
                        onPressed: () => Navigator.pop(context, true),
                      ),
                      const SizedBox(height: 8),
                      PocketGhostButton(
                        label: 'Cancel',
                        onPressed: () => Navigator.pop(context, false),
                      ),
                    ],
                  ),
                );
                if (ok != true) return;
                final phone =
                    '${nested['phone'] ?? nested['mobile'] ?? ref.read(authControllerProvider).phone ?? ''}';
                try {
                  await ref
                      .read(pocketMemberRepositoryProvider)
                      .memberApi
                      .requestMemberOtp(digitsOf(phone));
                } catch (e) {
                  // The demo account has no server to send an OTP.
                  if (!ref.read(authControllerProvider).isMock) {
                    if (context.mounted) {
                      showPocketNotice(
                        context,
                        memberFacingError(e, 'Could not send the OTP. Try again.'),
                        error: true,
                      );
                    }
                    return;
                  }
                }
                if (!context.mounted) return;
                final code = await showCanvasSheet<String>(
                  context: context,
                  child: const _DeleteOtpSheet(),
                );
                if (code == null) return;
                String deletionDate = '';
                try {
                  final deleted = await ref
                      .read(pocketMemberRepositoryProvider)
                      .deleteAccount(code: code);
                  deletionDate = '${deleted['deletion_scheduled_at'] ?? ''}';
                } catch (e) {
                  if (context.mounted) {
                    showPocketNotice(
                      context,
                      memberFacingError(e, 'Could not delete this account.'),
                      error: true,
                    );
                  }
                  return;
                }
                await ref.read(authControllerProvider.notifier).signOut();
                if (context.mounted) {
                  context.go('/deletion-requested', extra: deletionDate);
                }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 4),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.muted,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: children[i],
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.value,
    required this.onTap,
    this.subtitle,
    this.danger = false,
  });

  final String title;
  final String value;
  final String? subtitle;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    const valueStyle = TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600);
    return LayoutBuilder(
      builder: (context, constraints) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          title,
          style: TextStyle(
            color: danger ? AppColors.danger : AppColors.navy,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
        // ListTile lets trailing take the whole row, which squeezes the title.
        trailing: danger
            ? null
            : ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.45),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (value.isNotEmpty)
                      Flexible(
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: valueStyle,
                        ),
                      ),
                    Text(value.isEmpty ? '›' : ' ›', style: valueStyle),
                  ],
                ),
              ),
        onTap: onTap,
      ),
    );
  }
}

String _plainNum(dynamic value, String fallback) {
  final n = num.tryParse('${value ?? ''}');
  if (n == null) return fallback;
  return n == n.roundToDouble() ? '${n.round()}' : '$n';
}

String _genderLabel(String gender) {
  return switch (gender) {
    'female' => 'Female',
    'other' => 'Other',
    'prefer_not' => 'Prefer not to say',
    'male' => 'Male',
    _ => '—',
  };
}
