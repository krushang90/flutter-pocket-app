import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../auth/domain/auth_models.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../catalog/data/catalog_providers.dart';
import '../../equipment/data/home_equipment_catalog.dart';
import '../../plan_setup/data/home_profile_options.dart';
import '../domain/signup_draft.dart';
import 'signup_controller.dart';

class SignupFlowScreen extends ConsumerStatefulWidget {
  const SignupFlowScreen({super.key});

  @override
  ConsumerState<SignupFlowScreen> createState() => _SignupFlowScreenState();
}

class _SignupFlowScreenState extends ConsumerState<SignupFlowScreen> {
  final _expanded = <String>{};
  final _equipmentSection = GlobalKey();
  final _accessoriesSection = GlobalKey();

  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(equipmentCatalogProvider.notifier).refresh();
      ref.read(profileCatalogProvider.notifier).refresh();
      ref.read(goalOptionsProvider.notifier).refresh();
      ref.read(catalogOptionsProvider.notifier).refresh();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _jumpEquipment(int tab) async {
    final key = tab == 0 ? _equipmentSection : _accessoriesSection;
    await WidgetsBinding.instance.endOfFrame;
    final target = key.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(
        target,
        alignment: 0.02,
        duration: const Duration(milliseconds: 180),
      );
    }
  }

  Future<void> _continue() async {
    final controller = ref.read(signupControllerProvider.notifier);
    if (ref.read(signupControllerProvider).current == SignupStepId.safety) {
      controller.set((d) => d.safetyAck = true);
    }
    final draft = ref.read(signupControllerProvider);
    final error = draft.validateCurrent();
    if (error != null) {
      showPocketNotice(context, error);
      return;
    }
    if (draft.current == SignupStepId.about && draft.isMinor && !draft.guardianConsent) {
      final agreed = await _guardianSheet(draft);
      if (agreed != true) return;
    }
    if (draft.current == SignupStepId.injuries) {
      if (draft.medicalProblems.any((m) => m.toLowerCase() == 'other')) {
        if (!mounted) return;
        showPocketNotice(
          context,
          "A medical problem asks for your doctor's OK. 'Other' stops here: please consult your doctor.",
        );
        return;
      }
      if (draft.medicalProblems.isNotEmpty && !draft.doctorConsent) {
        final ok = await _doctorSheet(draft);
        if (ok != true) return;
      }
    }
    if (draft.current == SignupStepId.trainPlace &&
        draft.trainPlace == 'gym' &&
        draft.equipmentIds.isEmpty) {
      controller.applyPlace('gym');
    }
    if (draft.current == SignupStepId.safety) {
      controller.set((d) => d.safetyAck = true);
    }
    if (!controller.isLast) {
      controller.goNext();
      return;
    }
    final ok = await ref
        .read(authControllerProvider.notifier)
        .finishSignup(ref.read(signupControllerProvider));
    if (!mounted) return;
    if (ok) {
      context.go(authStatusRoute(AuthStatus.needsPlanGeneration));
    }
  }

  Future<void> _skipEmail() async {
    ref.read(signupControllerProvider.notifier).set((d) {
      d.emailSkipped = true;
      d.email = '';
      d.emailVerified = false;
    });
    await _continue();
  }

  Future<bool?> _guardianSheet(SignupDraft draft) {
    final name = TextEditingController(text: draft.guardianName);
    var agreed = draft.guardianConsent;
    return showCanvasSheet<bool>(
      context: context,
      child: StatefulBuilder(
        builder: (context, setSheet) {
          return CanvasSheetBody(
            title: 'Parent / guardian consent',
            children: [
              const Text(
                'This member is under 18. A parent or guardian must agree before they can use Pocket.',
                style: TextStyle(color: AppColors.muted, height: 1.35),
              ),
              const SizedBox(height: 14),
              const PocketFieldLabel("Guardian's full name"),
              PocketTextField(
                controller: name,
                hint: 'Anil Sharma',
                onChanged: (_) => setSheet(() {}),
              ),
              const SizedBox(height: 12),
              PocketCheckRow(
                label:
                    'I am the parent / guardian and agree to the above for this member.',
                value: agreed,
                onChanged: (v) => setSheet(() => agreed = v),
              ),
              const SizedBox(height: 14),
              PocketPrimaryButton(
                label: 'Agree and continue',
                onPressed: agreed && name.text.trim().length >= 2
                    ? () {
                        ref.read(signupControllerProvider.notifier).set((d) {
                          d.guardianName = name.text.trim();
                          d.guardianConsent = true;
                        });
                        Navigator.pop(context, true);
                      }
                    : null,
              ),
              const SizedBox(height: 10),
              const Text(
                'No tick: sign-up stops (answers kept).',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<bool?> _doctorSheet(SignupDraft draft) {
    var agreed = draft.doctorConsent;
    final problem = draft.medicalProblems.isEmpty
        ? 'a medical problem'
        : draft.medicalProblems.first;
    return showCanvasSheet<bool>(
      context: context,
      child: StatefulBuilder(
        builder: (context, setSheet) {
          return CanvasSheetBody(
            title: 'Check with your doctor',
            children: [
              Text(
                "You ticked $problem. Please get your doctor's OK before training. Your plan avoids exercises that aren't safe for it.",
                style: const TextStyle(color: AppColors.muted, height: 1.35),
              ),
              const SizedBox(height: 14),
              PocketCheckRow(
                label: 'My doctor has cleared me to exercise.',
                value: agreed,
                onChanged: (v) => setSheet(() => agreed = v),
              ),
              const SizedBox(height: 14),
              PocketPrimaryButton(
                label: 'Continue',
                onPressed: agreed
                    ? () {
                        ref
                            .read(signupControllerProvider.notifier)
                            .set((d) => d.doctorConsent = true);
                        Navigator.pop(context, true);
                      }
                    : null,
              ),
              const SizedBox(height: 10),
              const Text(
                "No tick: no plan until it's ticked (Rule 7).",
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(signupControllerProvider);
    final auth = ref.watch(authControllerProvider);
    final controller = ref.read(signupControllerProvider.notifier);
    final step = draft.current;
    final canvasStep = draft.canvasStep(step);
    ref.listen(signupControllerProvider, (previous, next) {
      if (previous?.stepIndex != next.stepIndex && _scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    });

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: _navTitle(step, draft),
              onBack: draft.stepIndex == 0
                  ? () => ref.read(authControllerProvider.notifier).returnToLogin()
                  : controller.goBack,
            ),
            PocketStepBar(step: canvasStep),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  _StepBody(
                    draft: draft,
                    equipmentKey: _equipmentSection,
                    accessoriesKey: _accessoriesSection,
                    expanded: _expanded,
                    onEquipmentTab: _jumpEquipment,
                    onExpand: (key) => setState(() => _expanded.add(key)),
                  ),
                  if (auth.error != null) ...[
                    const SizedBox(height: 12),
                    Text(auth.error!, style: const TextStyle(color: AppColors.danger)),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                children: [
                  PocketPrimaryButton(
                    label: step == SignupStepId.safety
                        ? 'I understand'
                        : step == SignupStepId.platform
                            ? 'Continue'
                            : 'Next',
                    busy: auth.busy,
                    onPressed: _continue,
                  ),
                  if (step == SignupStepId.injuries) ...[
                    const SizedBox(height: 8),
                    Text.rich(
                      TextSpan(
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                          height: 1.35,
                        ),
                        children: const [
                          TextSpan(text: 'Ticked a medical problem? → '),
                          TextSpan(
                            text: 'doctor consent',
                            style: TextStyle(
                              color: AppColors.orange,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (step == SignupStepId.about) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: auth.busy ? null : _skipEmail,
                      child: const Text(
                        'Skip email',
                        style: TextStyle(
                          color: AppColors.orange,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Text(
                      'Under 18? → parent / guardian consent. Gender is required; it picks your exercise videos and body figure and never changes your plan (Rules 26, 30).',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.35),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _navTitle(SignupStepId step, SignupDraft draft) {
  return switch (step) {
    SignupStepId.platform => 'Before you start',
    SignupStepId.about => 'About you',
    SignupStepId.guardian => 'About you',
    SignupStepId.address => 'Address',
    SignupStepId.experience => 'Experience',
    SignupStepId.trainPlace => 'Training place',
    SignupStepId.equipment => 'My Equipment',
    SignupStepId.cardio => 'Cardio',
    SignupStepId.goal => 'Goal',
    SignupStepId.planType => 'Plan type',
    SignupStepId.injuries => 'Health',
    SignupStepId.doctor => 'Health',
    SignupStepId.body => 'Your body',
    SignupStepId.duration => 'Session time',
    SignupStepId.safety => 'Safety',
  };
}

class _StepBody extends ConsumerWidget {
  const _StepBody({
    required this.draft,
    required this.equipmentKey,
    required this.accessoriesKey,
    required this.expanded,
    required this.onEquipmentTab,
    required this.onExpand,
  });

  final SignupDraft draft;
  final GlobalKey equipmentKey;
  final GlobalKey accessoriesKey;
  final Set<String> expanded;
  final ValueChanged<int> onEquipmentTab;
  final ValueChanged<String> onExpand;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final set = ref.read(signupControllerProvider.notifier).set;
    switch (draft.current) {
      case SignupStepId.platform:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Before you start',
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Pocket is a fitness platform that gives general workout plans. It is not medical advice.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: AppColors.canvasGrey,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Bullet(
                    'Please check with your doctor, physiotherapist or a qualified fitness professional before starting any workout or plan.',
                  ),
                  _Bullet(
                    'Exercise within your limits and stop if you feel pain, dizziness or unwell.',
                  ),
                  _Bullet(
                    'You use the workouts and plans at your own risk. Pocket is not responsible for any injury or health problem that results from using them.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            PocketCheckRow(
              label: 'I have read and agree to the above.',
              value: draft.platformConsent,
              onChanged: (v) => set((d) => d.platformConsent = v),
            ),
            const SizedBox(height: 10),
            const Text(
              "No tick, no account: sign-up can't continue (Rule 7).",
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ],
        );
      case SignupStepId.about:
        return _AboutBody(draft: draft);
      case SignupStepId.address:
        return _AddressBody(draft: draft);
      case SignupStepId.experience:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'How long have you been training regularly?',
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 26,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'This sets your starting level (Rule 1).',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            PocketChoiceCard(
              title: 'Less than 3 months',
              subtitle: 'Start as Beginner',
              selected: draft.experience == 'beginner',
              onTap: () => set((d) => d.experience = 'beginner'),
            ),
            PocketChoiceCard(
              title: '3 to 18 months',
              subtitle: 'Start as Intermediate',
              selected: draft.experience == 'intermediate',
              onTap: () => set((d) => d.experience = 'intermediate'),
            ),
            PocketChoiceCard(
              title: 'More than 18 months',
              subtitle: 'Start as Advanced',
              selected: draft.experience == 'advanced',
              onTap: () => set((d) => d.experience = 'advanced'),
            ),
          ],
        );
      case SignupStepId.trainPlace:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Where do you train?',
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            PocketChoiceCard(
              title: 'At a Gym',
              subtitle: 'Gym equipment pre-ticked for you',
              selected: draft.trainPlace == 'gym',
              onTap: () =>
                  ref.read(signupControllerProvider.notifier).applyPlace('gym'),
            ),
            PocketChoiceCard(
              title: 'Home with equipment',
              subtitle: 'Tick what you have',
              selected: draft.trainPlace == 'home',
              onTap: () =>
                  ref.read(signupControllerProvider.notifier).applyPlace('home'),
            ),
            PocketChoiceCard(
              title: 'No equipment',
              subtitle:
                  'Bodyweight plan (Section 4); equipment list skipped',
              selected: draft.trainPlace == 'none',
              onTap: () =>
                  ref.read(signupControllerProvider.notifier).applyPlace('none'),
            ),
          ],
        );
      case SignupStepId.equipment:
        return _EquipmentBody(
          draft: draft,
          equipmentKey: equipmentKey,
          accessoriesKey: accessoriesKey,
          expanded: expanded,
          onTab: onEquipmentTab,
          onExpand: onExpand,
        );
      case SignupStepId.cardio:
        return _CardioBody(draft: draft);
      case SignupStepId.goal:
        final goalsAsync = ref.watch(goalOptionsProvider);
        final goals = goalsAsync.value ?? const [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "What's your goal?",
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            if (goalsAsync.isLoading && goals.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (goals.isEmpty) ...[
              Text(
                goalsAsync.hasError
                    ? goalsAsync.error.toString()
                    : 'No goals from the API yet.',
                style: const TextStyle(color: AppColors.muted, height: 1.35),
              ),
              const SizedBox(height: 12),
              PocketGhostButton(
                label: 'Retry',
                onPressed: () =>
                    ref.read(goalOptionsProvider.notifier).refresh(),
              ),
            ] else
              for (final goal in goals)
                PocketChoiceCard(
                  title: goal.label,
                  subtitle: switch (normalizeProfileGoal(goal.value)) {
                    'fat_loss' => 'Burn fat, more cardio',
                    'muscle_building' => 'Build size and strength',
                    _ => 'Balanced strength and fitness',
                  },
                  selected: normalizeProfileGoal(draft.goal) ==
                      normalizeProfileGoal(goal.value),
                  onTap: () => ref
                      .read(signupControllerProvider.notifier)
                      .applyGoal(normalizeProfileGoal(goal.value)),
                ),
          ],
        );
      case SignupStepId.planType:
        final fat = draft.goal == 'fat_loss';
        final none = draft.trainPlace == 'none';
        final optionsAsync = ref.watch(catalogOptionsProvider);
        final planTypes = (optionsAsync.value?.planTypes ?? const [])
            .where((p) {
              final code = p.value;
              if (fat) return code == 'full_body';
              if (none) {
                return code == 'full_body' || code == 'without_equipment';
              }
              return code != 'without_equipment';
            })
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Choose your plan',
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Guided Plan: 5 days a week, built for you. You can design your own Custom Plan later in Plan Setup.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            if (optionsAsync.isLoading && planTypes.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (planTypes.isEmpty) ...[
              Text(
                optionsAsync.hasError
                    ? optionsAsync.error.toString()
                    : 'No plan types from the API yet.',
                style: const TextStyle(color: AppColors.muted, height: 1.35),
              ),
              const SizedBox(height: 12),
              PocketGhostButton(
                label: 'Retry',
                onPressed: () =>
                    ref.read(catalogOptionsProvider.notifier).refresh(),
              ),
            ] else
              for (final plan in planTypes)
                PocketChoiceCard(
                  title: plan.label,
                  subtitle: switch (plan.value) {
                    'full_body' => 'Every main muscle each week, every day',
                    'upper_body' => 'Chest, back, shoulders, arms, abs',
                    'lower_body' => 'Legs, glutes, abs',
                    'without_equipment' => 'Bodyweight Full Body',
                    _ => null,
                  },
                  selected: draft.planType == plan.value,
                  onTap: () => set((d) => d.planType = plan.value),
                ),
            const SizedBox(height: 8),
            const Text(
              'Fat Loss: Full Body only. No strength equipment: Full Body without equipment.',
              style: TextStyle(color: AppColors.muted, height: 1.35),
            ),
          ],
        );
      case SignupStepId.injuries:
        return _HealthBody(draft: draft);
      case SignupStepId.body:
        return _BodyMetrics(draft: draft);
      case SignupStepId.duration:
        final optionsAsync = ref.watch(catalogOptionsProvider);
        final chips = sessionChipsFor(
          goal: draft.goal,
          experience: draft.experience,
          trainPlace: draft.trainPlace,
          presets: optionsAsync.value?.sessionMinutes ?? const [],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'How long is your workout?',
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Recommended for your goal and level. You can change it any time in Plan Setup.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 18),
            if (optionsAsync.isLoading && chips.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (chips.isEmpty) ...[
              Text(
                optionsAsync.hasError
                    ? optionsAsync.error.toString()
                    : 'No session lengths from the API yet.',
                style: const TextStyle(color: AppColors.muted, height: 1.35),
              ),
              const SizedBox(height: 12),
              PocketGhostButton(
                label: 'Retry',
                onPressed: () =>
                    ref.read(catalogOptionsProvider.notifier).refresh(),
              ),
            ] else
              Row(
                children: [
                  for (final minutes in chips) ...[
                    if (minutes != chips.first) const SizedBox(width: 8),
                    Expanded(
                      child: PocketPill(
                        label: '$minutes',
                        selected: draft.sessionMinutes == minutes,
                        onTap: () => set((d) => d.sessionMinutes = minutes),
                      ),
                    ),
                  ],
                ],
              ),
            const SizedBox(height: 12),
            const Text(
              'Minutes for strength and Core. Cardio (15 min) and Pro Workout stretches are added on top.',
              style: TextStyle(color: AppColors.muted, height: 1.35),
            ),
          ],
        );
      case SignupStepId.safety:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.peach,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text(
                '!',
                style: TextStyle(
                  color: AppColors.orange,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Train safely',
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Warm up, use good form and rest between sets. Stop at once and seek medical help if you feel chest pain, dizziness or severe breathlessness.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 12),
            const Text(
              'A short safety line also shows during workouts. You can switch it off in Settings → Off/On.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
          ],
        );
      case SignupStepId.guardian:
      case SignupStepId.doctor:
        return const SizedBox.shrink();
    }
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('•  ', style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.w800)),
          Expanded(
            child: Text(text, style: const TextStyle(color: AppColors.navy, height: 1.35)),
          ),
        ],
      ),
    );
  }
}

class _AboutBody extends ConsumerStatefulWidget {
  const _AboutBody({required this.draft});

  final SignupDraft draft;

  @override
  ConsumerState<_AboutBody> createState() => _AboutBodyState();
}

class _AboutBodyState extends ConsumerState<_AboutBody> {
  late final TextEditingController _name;
  late final TextEditingController _dob;
  late final TextEditingController _email;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.draft.fullName);
    _dob = TextEditingController(
      text: widget.draft.dateOfBirth.isEmpty
          ? ''
          : formatDobDisplay(widget.draft.dateOfBirth),
    );
    _email = TextEditingController(text: widget.draft.email);
  }

  @override
  void dispose() {
    _name.dispose();
    _dob.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final set = ref.read(signupControllerProvider.notifier).set;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Tell us about you',
          style: TextStyle(
            color: AppColors.navy,
            fontSize: 26,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 16),
        const PocketFieldLabel('Full name'),
        PocketTextField(
          controller: _name,
          hint: 'Rahul Sharma',
          onChanged: (v) => set((d) => d.fullName = v),
        ),
        const SizedBox(height: 12),
        const PocketFieldLabel('Date of birth'),
        PocketTextField(
          controller: _dob,
          hint: '01 / 05 / 1995',
          keyboardType: TextInputType.datetime,
          inputFormatters: [DobSlashFormatter()],
          onChanged: (v) {
            final iso = parseDobInput(v);
            if (iso != null) set((d) => d.dateOfBirth = iso);
          },
        ),
        const SizedBox(height: 6),
        const Text(
          "Under 18 needs a parent or guardian's consent",
          style: TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 16),
        const Text(
          'GENDER',
          style: TextStyle(
            color: AppColors.muted,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: PocketPill(
                label: 'Male',
                selected: draft.gender == 'male',
                onTap: () => set((d) => d.gender = 'male'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PocketPill(
                label: 'Female',
                selected: draft.gender == 'female',
                onTap: () => set((d) => d.gender = 'female'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: PocketPill(
                label: 'Other',
                selected: draft.gender == 'other',
                onTap: () => set((d) => d.gender = 'other'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PocketPill(
                label: 'Prefer not to say',
                selected: draft.gender == 'prefer_not',
                onTap: () => set((d) => d.gender = 'prefer_not'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const PocketFieldLabel('Email (optional)'),
        PocketTextField(
          controller: _email,
          hint: 'name@example.com',
          keyboardType: TextInputType.emailAddress,
          onChanged: (v) => set((d) {
            d.email = v;
            d.emailSkipped = false;
          }),
        ),
        const SizedBox(height: 8),
        const Text(
          'Helps you recover your account if you lose your number. Verified by OTP or link.',
          style: TextStyle(color: AppColors.muted, height: 1.35, fontSize: 13),
        ),
      ],
    );
  }
}

class _AddressBody extends ConsumerStatefulWidget {
  const _AddressBody({required this.draft});

  final SignupDraft draft;

  @override
  ConsumerState<_AddressBody> createState() => _AddressBodyState();
}

class _AddressBodyState extends ConsumerState<_AddressBody> {
  late final TextEditingController _house;
  late final TextEditingController _area;
  late final TextEditingController _city;
  late final TextEditingController _pin;
  late final TextEditingController _state;

  @override
  void initState() {
    super.initState();
    _house = TextEditingController(text: widget.draft.buildingName);
    _area = TextEditingController(text: widget.draft.area);
    _city = TextEditingController(text: widget.draft.city);
    _pin = TextEditingController(text: widget.draft.postalCode);
    _state = TextEditingController(text: widget.draft.stateName);
  }

  @override
  void dispose() {
    _house.dispose();
    _area.dispose();
    _city.dispose();
    _pin.dispose();
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final set = ref.read(signupControllerProvider.notifier).set;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Where do you live?',
          style: TextStyle(
            color: AppColors.navy,
            fontSize: 26,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Full address is required.',
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 14),
        const PocketFieldLabel('House / flat, street'),
        PocketTextField(
          controller: _house,
          hint: '12, MG Road',
          onChanged: (v) => set((d) => d.buildingName = v),
        ),
        const SizedBox(height: 12),
        const PocketFieldLabel('Area'),
        PocketTextField(
          controller: _area,
          hint: 'Shivajinagar',
          onChanged: (v) => set((d) => d.area = v),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PocketFieldLabel('City'),
                  PocketTextField(
                    controller: _city,
                    hint: 'Pune',
                    onChanged: (v) => set((d) => d.city = v),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PocketFieldLabel('PIN code'),
                  PocketTextField(
                    controller: _pin,
                    hint: '411005',
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    onChanged: (v) => set((d) => d.postalCode = v),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const PocketFieldLabel('State'),
        PocketTextField(
          controller: _state,
          hint: 'Maharashtra',
          onChanged: (v) => set((d) => d.stateName = v),
        ),
      ],
    );
  }
}

class _HealthBody extends ConsumerWidget {
  const _HealthBody({required this.draft});

  final SignupDraft draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final set = ref.read(signupControllerProvider.notifier).set;
    final catalogAsync = ref.watch(profileCatalogProvider);
    final profileCatalog = catalogAsync.value;
    final injuryOptions = profileCatalog?.injuries ?? const <String>[];
    final medicalOptions = profileCatalog?.medical ?? const <String>[];
    final apiOff = profileCatalog != null && !profileCatalog.apiConfigured;
    final loading = catalogAsync.isLoading &&
        injuryOptions.isEmpty &&
        medicalOptions.isEmpty;
    final failed = catalogAsync.hasError ||
        (profileCatalog != null &&
            profileCatalog.apiConfigured &&
            injuryOptions.isEmpty &&
            medicalOptions.isEmpty &&
            !catalogAsync.isLoading);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Any injuries or medical problems?',
          style: TextStyle(
            color: AppColors.navy,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          "Nothing is pre-selected. Tick what applies, or 'No injuries' / 'None of these'.",
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
        if (apiOff) ...[
          const SizedBox(height: 10),
          Text(
            connectApiUrlMessage,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ],
        if (loading) ...[
          const SizedBox(height: 24),
          const Center(child: CircularProgressIndicator()),
        ] else if (failed) ...[
          const SizedBox(height: 12),
          Text(
            catalogAsync.hasError
                ? catalogAsync.error.toString()
                : 'No injury/medical options from the API yet.',
            style: const TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          PocketGhostButton(
            label: 'Retry',
            onPressed: () =>
                ref.read(profileCatalogProvider.notifier).refresh(),
          ),
        ] else ...[
          const SizedBox(height: 16),
          const Text(
            'INJURIES',
            style: TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final injury in injuryOptions)
                PocketChip(
                  label: injury,
                  selected: draft.injuries.contains(injury),
                  onTap: () {
                    set((d) => d.injuriesNone = false);
                    ref
                        .read(signupControllerProvider.notifier)
                        .toggleId((d) => d.injuries, injury);
                  },
                ),
              PocketChip(
                label: 'No injuries',
                selected: draft.injuriesNone,
                onTap: () => set((d) {
                  d.injuriesNone = true;
                  d.injuries.clear();
                }),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'MEDICAL PROBLEMS',
            style: TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final problem in medicalOptions)
                PocketChip(
                  label: problem,
                  selected: draft.medicalProblems.contains(problem),
                  onTap: () {
                    set((d) => d.medicalNone = false);
                    ref
                        .read(signupControllerProvider.notifier)
                        .toggleId((d) => d.medicalProblems, problem);
                  },
                ),
              PocketChip(
                label: 'None of these',
                selected: draft.medicalNone,
                onTap: () => set((d) {
                  d.medicalNone = true;
                  d.medicalProblems.clear();
                  d.doctorConsent = false;
                }),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            "A medical problem asks for your doctor's OK. 'Other' stops here: please consult your doctor.",
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
        ],
      ],
    );
  }
}

class _BodyMetrics extends ConsumerStatefulWidget {
  const _BodyMetrics({required this.draft});

  final SignupDraft draft;

  @override
  ConsumerState<_BodyMetrics> createState() => _BodyMetricsState();
}

class _BodyMetricsState extends ConsumerState<_BodyMetrics> {
  late final TextEditingController _weight;
  late final TextEditingController _height;
  late final TextEditingController _feet;
  late final TextEditingController _inches;

  @override
  void initState() {
    super.initState();
    _weight = TextEditingController(
      text: widget.draft.weightKg == widget.draft.weightKg.roundToDouble()
          ? '${widget.draft.weightKg.round()}'
          : '${widget.draft.weightKg}',
    );
    _height = TextEditingController(text: '${widget.draft.heightCm.round()}');
    final totalIn = widget.draft.heightCm / 2.54;
    _feet = TextEditingController(text: '${totalIn ~/ 12}');
    _inches = TextEditingController(text: '${(totalIn % 12).round()}');
  }

  @override
  void dispose() {
    _weight.dispose();
    _height.dispose();
    _feet.dispose();
    _inches.dispose();
    super.dispose();
  }

  void _syncHeight() {
    final set = ref.read(signupControllerProvider.notifier).set;
    if (widget.draft.heightUnit == 'ft') {
      final feet = double.tryParse(_feet.text) ?? 0;
      final inches = double.tryParse(_inches.text) ?? 0;
      set((d) => d.heightCm = (feet * 12 + inches) * 2.54);
    } else {
      set((d) => d.heightCm = double.tryParse(_height.text) ?? d.heightCm);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(signupControllerProvider);
    final set = ref.read(signupControllerProvider.notifier).set;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Weight and height',
          style: TextStyle(
            color: AppColors.navy,
            fontSize: 26,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Used for calories and BMI (Rule 19).',
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: PocketPill(
                label: 'kg',
                selected: draft.weightUnit == 'kg',
                onTap: () => set((d) => d.weightUnit = 'kg'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PocketPill(
                label: 'lb',
                selected: draft.weightUnit == 'lb',
                onTap: () => set((d) => d.weightUnit = 'lb'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const PocketFieldLabel('Body weight'),
        PocketTextField(
          controller: _weight,
          keyboardType: TextInputType.number,
          onChanged: (v) => set((d) => d.weightKg = double.tryParse(v) ?? d.weightKg),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: PocketPill(
                label: 'cm',
                selected: draft.heightUnit == 'cm',
                onTap: () => set((d) => d.heightUnit = 'cm'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PocketPill(
                label: 'ft / in',
                selected: draft.heightUnit == 'ft',
                onTap: () => set((d) => d.heightUnit = 'ft'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const PocketFieldLabel('Height'),
        if (draft.heightUnit == 'ft')
          Row(
            children: [
              Expanded(
                child: PocketTextField(
                  controller: _feet,
                  hint: 'ft',
                  keyboardType: TextInputType.number,
                  onChanged: (_) => _syncHeight(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PocketTextField(
                  controller: _inches,
                  hint: 'in',
                  keyboardType: TextInputType.number,
                  onChanged: (_) => _syncHeight(),
                ),
              ),
            ],
          )
        else
          PocketTextField(
            controller: _height,
            keyboardType: TextInputType.number,
            onChanged: (_) => _syncHeight(),
          ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            color: AppColors.peach,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Text(
                'Your BMI',
                style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                draft.bmi.toStringAsFixed(1),
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _cardioLabel(CatalogItem item) {
  return switch (item.id) {
    'cardio__skierg' => 'SkiErg Machine',
    'cardio__horizontal_cycle' => 'Recumbent Machine',
    _ => item.name,
  };
}

class _AddMoreBox extends StatelessWidget {
  const _AddMoreBox({required this.countLine, required this.onTap});

  final String countLine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: CustomPaint(
        painter: const _DashedRoundRectPainter(),
        child: Material(
          color: AppColors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: SizedBox(
              width: double.infinity,
              child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Column(
                children: [
                  const Text(
                    '+ Add more equipment ›',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.orange,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    countLine,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedRoundRectPainter extends CustomPainter {
  const _DashedRoundRectPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.orange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(16),
        ),
      );
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = distance + 7;
        canvas.drawPath(
          metric.extractPath(distance, next.clamp(0, metric.length)),
          paint,
        );
        distance += 12;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _EquipmentBody extends ConsumerWidget {
  const _EquipmentBody({
    required this.draft,
    required this.equipmentKey,
    required this.accessoriesKey,
    required this.expanded,
    required this.onTab,
    required this.onExpand,
  });

  final SignupDraft draft;
  final GlobalKey equipmentKey;
  final GlobalKey accessoriesKey;
  final Set<String> expanded;
  final ValueChanged<int> onTab;
  final ValueChanged<String> onExpand;

  Widget _tabs(int selected) {
    return Row(
      children: [
        Expanded(
          child: PocketPill(
            label: 'Equipment',
            selected: selected == 0,
            onTap: () => onTab(0),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: PocketPill(
            label: 'Accessories',
            selected: selected == 1,
            onTap: () => onTab(1),
          ),
        ),
      ],
    );
  }

  Future<void> _addMore(BuildContext context, WidgetRef ref) async {
    final next = await context.push<List<String>>(
      '/app/add-equipment',
      extra: draft.equipmentIds,
    );
    if (next == null) return;
    ref.read(signupControllerProvider.notifier).set((d) {
      d.equipmentIds
        ..clear()
        ..addAll(next);
    });
  }

  CatalogCategory _cat(String id) {
    for (final cat in equipmentCatalogForUi) {
      if (cat.id == id) return cat;
    }
    return CatalogCategory(id: id, label: canvasGroupTitle(id), items: const []);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogAsync = ref.watch(equipmentCatalogProvider);
    if (!EquipmentCatalogRegistry.usesLiveCatalog) {
      return Text(
        connectApiUrlMessage,
        style: const TextStyle(color: AppColors.muted, height: 1.4),
      );
    }
    if (catalogAsync.isLoading && equipmentCatalogForUi.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (equipmentCatalogForUi.isEmpty) {
      final detail = catalogAsync.hasError
          ? catalogAsync.error.toString()
          : 'No equipment returned from the API yet.';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            connectApiUrlMessage,
            style: const TextStyle(color: AppColors.muted, height: 1.4),
          ),
          const SizedBox(height: 12),
          Text(
            detail,
            style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.35),
          ),
        ],
      );
    }

    final gym = draft.trainPlace == 'gym';
    final accessories = _cat('accessories').items;
    final visibleHome = resolveCatalogSelectionIds(canvasHomeEquipmentIds);
    final visibleGymBench = resolveCatalogSelectionIds(canvasGymBenchIds);
    final visibleGymCable = resolveCatalogSelectionIds(canvasGymCableIds);
    final visibleGymAccessories =
        resolveCatalogSelectionIds(canvasGymAccessoryIds);
    final visibleHomeAccessories =
        resolveCatalogSelectionIds(canvasHomeAccessoryIds);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          gym ? 'Check your equipment' : 'Tick your equipment',
          style: const TextStyle(
            color: AppColors.navy,
            fontSize: 26,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          gym
              ? "At a Gym: the usual gym set is ticked. Untick anything your gym doesn't have."
              : 'Home with equipment: common home items first, nothing ticked. Anything else is under Add more.',
          style: const TextStyle(color: AppColors.muted, height: 1.35),
        ),
        const SizedBox(height: 14),
        KeyedSubtree(key: equipmentKey, child: _tabs(0)),
        if (!gym) ...[
          const SizedBox(height: 10),
          const Text(
            'Common home equipment. Tick only what you have.',
            style: TextStyle(color: AppColors.muted),
          ),
        ],
        const SizedBox(height: 8),
        if (gym) ...[
          _group(
            context,
            ref,
            id: 'benches_bars_rack',
            items: _cat('benches_bars_rack').items,
            visibleIds: visibleGymBench,
            gym: true,
          ),
          _group(
            context,
            ref,
            id: 'cables',
            items: _cat('cables').items,
            visibleIds: visibleGymCable,
            gym: true,
          ),
          _group(
            context,
            ref,
            id: 'barbells_dumbbells',
            items: _cat('barbells_dumbbells').items,
            visibleIds: [
              for (final item in _cat('barbells_dumbbells').items) item.id,
            ],
            gym: true,
          ),
          _machines(context, ref),
        ] else ...[
          _group(
            context,
            ref,
            id: 'benches_bars_rack',
            items: catalogItemsByIds(visibleHome.take(3)),
            visibleIds: visibleHome.take(3).toList(),
            gym: false,
          ),
          _group(
            context,
            ref,
            id: 'cables',
            items: catalogItemsByIds(visibleHome.skip(3).take(2)),
            visibleIds: visibleHome.skip(3).take(2).toList(),
            gym: false,
          ),
          _group(
            context,
            ref,
            id: 'barbells_dumbbells',
            items: catalogItemsByIds(visibleHome.skip(5).take(2)),
            visibleIds: visibleHome.skip(5).take(2).toList(),
            gym: false,
          ),
          _group(
            context,
            ref,
            id: 'machines',
            items: catalogItemsByIds(visibleHome.skip(7)),
            visibleIds: visibleHome.skip(7).toList(),
            gym: false,
          ),
          _AddMoreBox(
            countLine: 'More equipment items',
            onTap: () => _addMore(context, ref),
          ),
        ],
        const SizedBox(height: 16),
        KeyedSubtree(key: accessoriesKey, child: _tabs(1)),
        _group(
          context,
          ref,
          id: 'accessories',
          items: accessories,
          visibleIds: gym ? visibleGymAccessories : visibleHomeAccessories,
          gym: gym,
        ),
        if (!gym)
          _AddMoreBox(
            countLine: 'More accessories',
            onTap: () => _addMore(context, ref),
          ),
      ],
    );
  }

  Widget _machines(BuildContext context, WidgetRef ref) {
    final summary = canvasMachineSummary(draft.equipmentIds).split('|');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'MACHINES',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Text(
                summary.first,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            summary.last,
            style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
          ),
        ],
      ),
    );
  }

  Widget _group(
    BuildContext context,
    WidgetRef ref, {
    required String id,
    required List<CatalogItem> items,
    required List<String> visibleIds,
    required bool gym,
  }) {
    final extraSelected = [
      for (final item in items)
        if (!visibleIds.contains(item.id) && draft.equipmentIds.contains(item.id)) item,
    ];
    final showAll = gym && expanded.contains(id);
    final visible = [
      ...catalogItemsByIds(visibleIds),
      if (!gym) ...extraSelected,
      if (showAll)
        for (final item in items)
          if (!visibleIds.contains(item.id)) item,
    ];
    final hidden = gym && !showAll
        ? items.where((item) => !visibleIds.contains(item.id)).length
        : 0;
    final countItems = gym ? items : visible;
    final ticked = countItems.where((item) => draft.equipmentIds.contains(item.id)).length;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  canvasGroupTitle(id),
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Text(
                '$ticked of ${countItems.length}',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in visible)
                SizedBox(
                  width: (MediaQuery.sizeOf(context).width - 48) / 2,
                  child: PocketChip(
                    label: canvasEquipmentLabel(item),
                    imageUrl: item.imageUrl,
                    selected: draft.equipmentIds.contains(item.id),
                    locked: gym && isGymFixedItemId(item.id),
                    lockedLabel: 'Locked at a gym',
                    onTap: () {
                      if (gym && isGymFixedItemId(item.id)) return;
                      ref
                          .read(signupControllerProvider.notifier)
                          .toggleId((d) => d.equipmentIds, item.id);
                    },
                  ),
                ),
            ],
          ),
          if (hidden > 0)
            TextButton(
              onPressed: () => onExpand(id),
              child: Text(
                '+ $hidden more, unticked ›',
                style: const TextStyle(color: AppColors.orange, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}

class _CardioBody extends ConsumerWidget {
  const _CardioBody({required this.draft});

  final SignupDraft draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogAsync = ref.watch(equipmentCatalogProvider);
    if (!EquipmentCatalogRegistry.usesLiveCatalog) {
      return Text(
        connectApiUrlMessage,
        style: const TextStyle(color: AppColors.muted, height: 1.4),
      );
    }
    if (catalogAsync.isLoading && equipmentCatalogForUi.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (equipmentCatalogForUi.isEmpty) {
      return Text(
        connectApiUrlMessage,
        style: const TextStyle(color: AppColors.muted, height: 1.4),
      );
    }
    final items = [
      for (final cat in equipmentCatalogForUi)
        if (cat.id == 'cardio') ...cat.items,
    ];
    final rows = <CatalogItem>[
      ...items,
      if (!items.any((item) => item.name == 'Exercise Bike Training'))
        const CatalogItem(
          id: 'cardio__exercise_bike',
          name: 'Exercise Bike Training',
          categoryId: 'cardio',
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Which cardio machines can you use?',
          style: TextStyle(
            color: AppColors.navy,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'At a Gym the usual gym machines are pre-ticked; otherwise nothing is ticked. Walk and interval run outside are always included.',
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
        const SizedBox(height: 14),
        for (final item in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: PocketCheckRow(
              label: _cardioLabel(item),
              value: draft.cardioIds.contains(item.id),
              onChanged: (_) => ref
                  .read(signupControllerProvider.notifier)
                  .toggleId((d) => d.cardioIds, item.id),
            ),
          ),
      ],
    );
  }
}
