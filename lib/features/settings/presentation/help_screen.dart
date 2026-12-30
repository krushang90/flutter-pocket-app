import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../auth/domain/auth_models.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../catalog/data/catalog_providers.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../equipment/data/home_equipment_catalog.dart';
import '../../home/presentation/member_data_controller.dart';

class HelpScreen extends ConsumerWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn =
        ref.watch(authControllerProvider).status == AuthStatus.authenticated;
    final name = signedIn
        ? _firstName(ref.watch(memberDashboardProvider).value?.profile)
        : 'there';
    final helpAsync = ref.watch(helpCatalogProvider);
    final topics = helpAsync.value ?? const <HelpTopic>[];
    final helpAnswer = signedIn ? '/app/help-answer' : '/help-answer';

    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Help',
              onBack: () => pocketBack(
                context,
                fallback: signedIn ? '/app/settings' : '/login',
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
                  Text(
                    'Hi $name. What do you need help with?',
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (helpAsync.isLoading && topics.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (topics.isEmpty) ...[
                    if (!EquipmentCatalogRegistry.usesLiveCatalog)
                      Text(
                        connectApiUrlMessage,
                        style: const TextStyle(
                          color: AppColors.muted,
                          height: 1.35,
                        ),
                      )
                    else
                      Text(
                        helpAsync.hasError
                            ? memberFacingError(helpAsync.error)
                            : 'No help topics yet. Try again.',
                        style: const TextStyle(
                          color: AppColors.muted,
                          height: 1.35,
                        ),
                      ),
                    const SizedBox(height: 12),
                    PocketGhostButton(
                      label: 'Retry',
                      onPressed: () =>
                          ref.read(helpCatalogProvider.notifier).refresh(),
                    ),
                    if (signedIn) ...[
                      const SizedBox(height: 14),
                      PocketPill(
                        label: 'My Voice',
                        selected: false,
                        accent: true,
                        onTap: () => context.push('/app/my-voice'),
                      ),
                    ],
                  ] else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final topic in topics)
                          PocketPill(
                            label: topic.title,
                            selected: false,
                            accent: true,
                            onTap: () => context.push(
                              helpAnswer,
                              extra: {'topic': topic.title},
                            ),
                          ),
                        if (signedIn)
                          PocketPill(
                            label: 'My Voice',
                            selected: false,
                            accent: true,
                            onTap: () => context.push('/app/my-voice'),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                signedIn
                    ? "Buttons only: pick a topic, then a question. Can't find it? Tap My Voice to write to us."
                    : 'Buttons only: pick a topic, then a question. Sign in with your mobile or email after this.',
                style: const TextStyle(color: AppColors.muted, height: 1.35),
              ),
            ),
            if (signedIn) const PocketMemberTabs(selected: 0),
          ],
        ),
      ),
    );
  }
}

class HelpAnswerScreen extends ConsumerStatefulWidget {
  const HelpAnswerScreen({super.key, required this.topic});

  final String topic;

  @override
  ConsumerState<HelpAnswerScreen> createState() => _HelpAnswerScreenState();
}

class _HelpAnswerScreenState extends ConsumerState<HelpAnswerScreen> {
  String? _question;

  HelpTopic? _findTopic(List<HelpTopic> topics) {
    for (final t in topics) {
      if (t.title == widget.topic) return t;
    }
    return topics.isEmpty ? null : topics.first;
  }

  @override
  Widget build(BuildContext context) {
    final signedIn =
        ref.watch(authControllerProvider).status == AuthStatus.authenticated;
    final helpAsync = ref.watch(helpCatalogProvider);
    final topics = helpAsync.value ?? const <HelpTopic>[];
    final topic = _findTopic(topics);
    final questions = topic?.questions ?? const <HelpQuestion>[];
    final question = _question ??
        (questions.isNotEmpty ? questions.first.q : null);
    HelpQuestion? answer;
    for (final q in questions) {
      if (q.q == question) {
        answer = q;
        break;
      }
    }
    answer ??= questions.isEmpty ? null : questions.first;

    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Help',
              onBack: () => pocketBack(
                context,
                fallback: signedIn ? '/app/help' : '/help',
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
                  if (helpAsync.isLoading && topics.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (topic == null || questions.isEmpty) ...[
                    Text(
                      helpAsync.hasError
                          ? memberFacingError(helpAsync.error)
                          : 'No answers for this topic yet.',
                      style: const TextStyle(
                        color: AppColors.muted,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    PocketGhostButton(
                      label: 'Retry',
                      onPressed: () =>
                          ref.read(helpCatalogProvider.notifier).refresh(),
                    ),
                  ] else ...[
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.peach,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          topic.title,
                          style: const TextStyle(
                            color: AppColors.orange,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final item in questions)
                          PocketPill(
                            label: item.q,
                            selected: question == item.q,
                            accent: question != item.q,
                            solid: question == item.q,
                            maxLines: 2,
                            onTap: () => setState(() => _question = item.q),
                          ),
                      ],
                    ),
                    if (answer != null) ...[
                      const SizedBox(height: 14),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.peach,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            answer.q,
                            style: const TextStyle(
                              color: AppColors.orange,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.canvasGrey,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          answer.a,
                          style: const TextStyle(
                            color: AppColors.navy,
                            height: 1.4,
                          ),
                        ),
                      ),
                      if (answer.open case final openLabel?) ...[
                        const SizedBox(height: 12),
                        PocketPrimaryButton(
                          label: openLabel,
                          onPressed: () => _openHelpCta(context, openLabel),
                        ),
                      ],
                    ],
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.canvasGrey,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'Did this help?',
                        style: TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        PocketPill(
                          label: 'Yes',
                          selected: false,
                          accent: true,
                          onTap: () =>
                              context.push(signedIn ? '/app/help' : '/help'),
                        ),
                        if (signedIn) ...[
                          const SizedBox(width: 8),
                          PocketPill(
                            label: 'No',
                            selected: false,
                            accent: true,
                            onTap: () => context.push('/app/my-voice'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                signedIn
                    ? 'Yes to ask something else. No to write to us.'
                    : 'Yes to ask something else. Sign in with your mobile or email after this.',
                style: const TextStyle(color: AppColors.muted, height: 1.35),
              ),
            ),
            if (signedIn) const PocketMemberTabs(selected: 0),
          ],
        ),
      ),
    );
  }

  void _openHelpCta(BuildContext context, String open) {
    if (open == 'Open Goal' || open == 'Open Plan Setup') {
      context.go('/app/plan-setup');
    } else if (open == 'Open Workout') {
      context.go('/app/workout');
    } else if (open == 'Open Calendar') {
      context.push('/app/calendar-focus');
    } else if (open == 'Open Settings') {
      context.go('/app/settings');
    } else if (open == 'Open My Equipment') {
      context.push('/app/equipment');
    } else {
      context.push('/app/custom-plans');
    }
  }
}

String _firstName(Map<String, dynamic>? profile) {
  if (profile == null) return 'there';
  final nested = profile['member'] ?? profile['profile'];
  final map = nested is Map ? nested : profile;
  final full =
      '${map['display_name'] ?? map['full_name'] ?? map['name'] ?? ''}'.trim();
  if (full.isEmpty) return 'there';
  return full.split(RegExp(r'\s+')).first;
}
