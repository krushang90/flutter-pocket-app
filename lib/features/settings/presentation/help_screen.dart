import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../home/presentation/member_data_controller.dart';

const helpTopics = <({String title, List<({String q, String a, String? open})> questions})>[
  (
    title: 'My plan',
    questions: [
      (
        q: 'How do I change my goal?',
        a: 'Go to Plan Setup → Goal and pick Fat Loss, Stay Fit or Muscle Bldg. Changing it builds a new plan.',
        open: 'Open Goal',
      ),
      (
        q: 'How do I train 3, 4, 6 or 7 days a week?',
        a: 'Guided Plans are always 5 days a week. For another number of days, design your own Custom Plan in Plan Setup.',
        open: 'Open Custom plans',
      ),
      (
        q: 'Why did my plan change?',
        a: 'Changes in Plan Setup build you a new plan. Small equipment fixes can keep yours.',
        open: 'Open Plan Setup',
      ),
    ],
  ),
  (
    title: 'Equipment',
    questions: [
      (
        q: 'Where do I change equipment?',
        a: 'Open Plan Setup, then My Equipment. Saving can build a new plan. Discard keeps your saved list.',
        open: 'Open My Equipment',
      ),
    ],
  ),
  (
    title: 'Workout',
    questions: [
      (
        q: 'How do I log a set?',
        a: 'Open Workout, tap Start workout, then log Reps and kg. Swap, Skip and Pause stay on the exercise screen.',
        open: 'Open Workout',
      ),
    ],
  ),
  (
    title: 'Body and health',
    questions: [
      (
        q: 'Why the health reminder?',
        a: 'A medical problem shows a health reminder at the first workout of each week. Keep the doctor tick if a problem is listed.',
        open: null,
      ),
    ],
  ),
  (
    title: 'Progress',
    questions: [
      (
        q: 'What do calendar dots mean?',
        a: 'Workout, Partly done, Rest, Absent and Return. Tap a date, then See exercises.',
        open: 'Open Calendar',
      ),
    ],
  ),
  (
    title: 'Account',
    questions: [
      (
        q: 'How do I change my number?',
        a: 'Open Settings, tap Mobile, enter the new number and verify the OTP. Only the new number logs in after that.',
        open: 'Open Settings',
      ),
    ],
  ),
];

class HelpScreen extends ConsumerWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = _firstName(ref.watch(memberDashboardProvider).value?.profile);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Help',
              onBack: () => pocketBack(context, fallback: '/app/settings'),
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
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final topic in helpTopics)
                        PocketPill(
                          label: topic.title,
                          selected: false,
                          accent: true,
                          onTap: () => context.push(
                            '/app/help-answer',
                            extra: {'topic': topic.title},
                          ),
                        ),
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
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                "Buttons only: pick a topic, then a question. Can't find it? Tap My Voice to write to us (Rule 29).",
                style: TextStyle(color: AppColors.muted, height: 1.35),
              ),
            ),
            const PocketMemberTabs(selected: 0),
          ],
        ),
      ),
    );
  }
}

class HelpAnswerScreen extends StatefulWidget {
  const HelpAnswerScreen({super.key, required this.topic});

  final String topic;

  @override
  State<HelpAnswerScreen> createState() => _HelpAnswerScreenState();
}

class _HelpAnswerScreenState extends State<HelpAnswerScreen> {
  late String _question;

  @override
  void initState() {
    super.initState();
    final topic = helpTopics.firstWhere(
      (t) => t.title == widget.topic,
      orElse: () => helpTopics.first,
    );
    _question = topic.questions.first.q;
  }

  @override
  Widget build(BuildContext context) {
    final topic = helpTopics.firstWhere(
      (t) => t.title == widget.topic,
      orElse: () => helpTopics.first,
    );
    final answer = topic.questions.firstWhere((q) => q.q == _question);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Help',
              onBack: () => pocketBack(context, fallback: '/app/help'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                      for (final item in topic.questions)
                        PocketPill(
                          label: item.q,
                          selected: _question == item.q,
                          accent: _question != item.q,
                          solid: _question == item.q,
                          maxLines: 2,
                          onTap: () => setState(() => _question = item.q),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                      style: const TextStyle(color: AppColors.navy, height: 1.4),
                    ),
                  ),
                  if (answer.open != null) ...[
                    const SizedBox(height: 12),
                    PocketPrimaryButton(
                      label: answer.open!,
                      onPressed: () {
                        if (answer.open == 'Open Goal' ||
                            answer.open == 'Open Plan Setup') {
                          context.go('/app/plan-setup');
                        } else if (answer.open == 'Open Workout') {
                          context.go('/app/workout');
                        } else if (answer.open == 'Open Calendar') {
                          context.push('/app/calendar-focus');
                        } else if (answer.open == 'Open Settings') {
                          context.go('/app/settings');
                        } else if (answer.open == 'Open My Equipment') {
                          context.push('/app/equipment');
                        } else {
                          context.push('/app/custom-plans');
                        }
                      },
                    ),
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
                        onTap: () => context.push('/app/help'),
                      ),
                      const SizedBox(width: 8),
                      PocketPill(
                        label: 'No',
                        selected: false,
                        accent: true,
                        onTap: () => context.push('/app/my-voice'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                'Questions and answers come from the Sheet tab "Help answers". Yes → ask something else; No → My Voice.',
                style: TextStyle(color: AppColors.muted, height: 1.35),
              ),
            ),
            const PocketMemberTabs(selected: 0),
          ],
        ),
      ),
    );
  }
}

String _firstName(Map<String, dynamic>? profile) {
  if (profile == null) return 'there';
  final nested = profile['profile'];
  final map = nested is Map ? nested : profile;
  final full = '${map['full_name'] ?? map['name'] ?? ''}'.trim();
  if (full.isEmpty) return 'there';
  return full.split(RegExp(r'\s+')).first;
}
