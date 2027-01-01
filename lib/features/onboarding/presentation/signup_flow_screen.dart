import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception_mapper.dart';
import '../../../core/profile/height_units.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/validation/field_validators.dart';
import '../../../core/validation/input_formatters.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../address/presentation/place_fields.dart';
import '../../auth/domain/auth_models.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../catalog/data/catalog_providers.dart';
import '../../equipment/data/home_equipment_catalog.dart';
import '../../equipment/presentation/equipment_category_list.dart';
import '../../plan_setup/data/home_profile_options.dart';
import '../domain/signup_draft.dart';
import 'equipment_step.dart';
import 'guardian_consent_sheet.dart';
import 'signup_controller.dart';

class SignupFlowScreen extends ConsumerStatefulWidget {
  const SignupFlowScreen({super.key});

  @override
  ConsumerState<SignupFlowScreen> createState() => _SignupFlowScreenState();
}

class _SignupFlowScreenState extends ConsumerState<SignupFlowScreen> {
  final _scroll = ScrollController();

  /// Step whose field errors are on screen, after Next found a problem.
  SignupStepId? _errorsFor;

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

  Future<void> _continue() async {
    final controller = ref.read(signupControllerProvider.notifier);
    if (ref.read(signupControllerProvider).current == SignupStepId.safety) {
      controller.set((d) => d.safetyAck = true);
    }
    final draft = ref.read(signupControllerProvider);
    final error = draft.validateCurrent();
    if (error != null) {
      _showStepError(draft.current, error);
      return;
    }
    if (draft.current == SignupStepId.about && draft.isMinor && !draft.guardianConsent) {
      final agreed = await _guardianSheet(draft);
      if (!agreed) return;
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
      setState(() => _errorsFor = null);
      controller.goNext();
      return;
    }
    // An older saved draft can hold answers that are not allowed any more.
    final steps = draft.steps;
    for (var i = 0; i < steps.length; i++) {
      final problem = draft.validateStep(steps[i]);
      if (problem == null) continue;
      controller.set((d) => d.stepIndex = i);
      _showStepError(steps[i], problem);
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

  Future<bool> _guardianSheet(SignupDraft draft) async {
    final name = await showGuardianConsentSheet(
      context,
      name: draft.guardianName,
      agreed: draft.guardianConsent,
    );
    if (name == null || !mounted) return false;
    ref.read(signupControllerProvider.notifier).set((d) {
      d.guardianName = name;
      d.guardianConsent = true;
    });
    return true;
  }

  /// Field errors show on the step itself, other problems as a notice.
  void _showStepError(SignupStepId step, String message) {
    setState(() => _errorsFor = step);
    if (const {SignupStepId.about, SignupStepId.address, SignupStepId.body}
        .contains(step)) {
      scrollToFirstError(context);
    } else {
      showPocketNotice(context, message);
    }
  }

  Future<bool?> _doctorSheet(SignupDraft draft) {
    var agreed = draft.doctorConsent;
    // PDF doctor copy is condition-agnostic.
    return showCanvasSheet<bool>(
      context: context,
      child: StatefulBuilder(
        builder: (context, setSheet) {
          return CanvasSheetBody(
            title: 'Check with your doctor',
            children: [
              const Text(
                'You selected a medical condition. Please check with your doctor before exercising.',
                style: TextStyle(color: AppColors.muted, height: 1.35),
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
                "No tick: no plan until it's ticked.",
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
    final onEquipment = step == SignupStepId.equipment;
    // The header and footer counts come from the catalog too.
    if (onEquipment) ref.watch(equipmentCatalogProvider);
    ref.listen(signupControllerProvider, (previous, next) {
      if (previous?.stepIndex != next.stepIndex && _scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    });

    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            if (onEquipment)
              EquipmentStepHeader(
                draft: draft,
                step: canvasStep,
                onBack: controller.goBack,
              )
            else ...[
              PocketNavHeader(
                title: _navTitle(step, draft),
                subtitle: 'Step $canvasStep of 15',
                onBack: draft.stepIndex == 0
                    ? () =>
                        ref.read(authControllerProvider.notifier).returnToLogin()
                    : controller.goBack,
              ),
              PocketStepBar(step: canvasStep),
            ],
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  _StepBody(
                    draft: draft,
                    showErrors: _errorsFor == step,
                  ),
                  if (auth.error != null) ...[
                    const SizedBox(height: 12),
                    Text(auth.error!, style: const TextStyle(color: AppColors.danger)),
                  ],
                ],
              ),
            ),
            if (onEquipment)
              EquipmentStepFooter(
                draft: draft,
                busy: auth.busy,
                onNext: _continue,
              )
            else Padding(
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
                    onPressed: step == SignupStepId.platform &&
                            !draft.platformConsent
                        ? null
                        : _continue,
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
                    const Text(
                      'Under 18? → parent / guardian consent. Gender is required; it picks your exercise videos and body figure and never changes your plan.',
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
    SignupStepId.planType => 'Muscle area',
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
    required this.showErrors,
  });

  final SignupDraft draft;
  final bool showErrors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final set = ref.read(signupControllerProvider.notifier).set;
    switch (draft.current) {
      case SignupStepId.platform:
        final content = ref.watch(catalogContentProvider).value ?? const {};
        final consent = (content['legal.consent'] ?? '').trim();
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
            Text(
              consent.isEmpty
                  ? 'Before you start Pocket is a fitness platform that gives general workout plans. It is not medical advice. Please check with your doctor, physiotherapist or a qualified fitness professional before starting any workout or plan. Exercise within your limits and stop if you feel pain, dizziness or unwell. You use the workouts and plans at your own risk. Pocket is not responsible for any injury or health problem that results from using them. Your health answers (injuries and medical conditions) are used only to build a safe plan for you. Authorised Pocket staff can see them only to help you or fix a problem, and every view is recorded. Your app activity (log-ins, screens, workouts, payments, messages) is kept for 3 days so staff can help you or fix a problem, then deleted (your plan, workout history and payment records stay).'
                  : consent,
              style: const TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            PocketCheckRow(
              label: 'I have read and agree to the above.',
              value: draft.platformConsent,
              onChanged: (v) => set((d) => d.platformConsent = v),
            ),
          ],
        );
      case SignupStepId.about:
        return _AboutBody(draft: draft, showErrors: showErrors);
      case SignupStepId.address:
        return _AddressBody(draft: draft, showErrors: showErrors);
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
              'This sets your starting level.',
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
              subtitle: 'Tick the machines you use at your gym',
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
              subtitle: 'Bodyweight workouts only',
              selected: draft.trainPlace == 'none',
              onTap: () =>
                  ref.read(signupControllerProvider.notifier).applyPlace('none'),
            ),
          ],
        );
      case SignupStepId.equipment:
        return EquipmentStepBody(draft: draft);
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
                    ? memberFacingError(goalsAsync.error)
                    : 'No goals yet. Try again.',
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
              return code != 'without_equipment' && code != 'custom';
            })
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Muscle area',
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
                    ? memberFacingError(optionsAsync.error)
                    : 'No plan types yet. Try again.',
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
            if (draft.experience == 'intermediate' ||
                draft.experience == 'advanced') ...[
              const SizedBox(height: 8),
              const Text(
                'Prefer to design your own? Create a Custom Plan later in Plan Setup.',
                style: TextStyle(color: AppColors.muted, height: 1.35),
              ),
            ],
          ],
        );
      case SignupStepId.injuries:
        return _HealthBody(draft: draft);
      case SignupStepId.body:
        return _BodyMetrics(draft: draft, showErrors: showErrors);
      case SignupStepId.duration:
        final optionsAsync = ref.watch(catalogOptionsProvider);
        final chips = sessionChipsFor(
          goal: draft.goal,
          experience: draft.experience,
          trainPlace: draft.trainPlace,
          presets: optionsAsync.value?.sessionMinutes ?? const [],
          minima: optionsAsync.value?.durationMinima ?? const {},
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
                    ? memberFacingError(optionsAsync.error)
                    : 'No session lengths yet. Try again.',
                style: const TextStyle(color: AppColors.muted, height: 1.35),
              ),
              const SizedBox(height: 12),
              PocketGhostButton(
                label: 'Retry',
                onPressed: () =>
                    ref.read(catalogOptionsProvider.notifier).refresh(),
              ),
            ] else
              for (final minutes in chips)
                PocketChoiceCard(
                  title: '$minutes min',
                  selected: draft.sessionMinutes == minutes,
                  onTap: () => set((d) => d.sessionMinutes = minutes),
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

class _AboutBody extends ConsumerStatefulWidget {
  const _AboutBody({required this.draft, required this.showErrors});

  final SignupDraft draft;
  final bool showErrors;

  @override
  ConsumerState<_AboutBody> createState() => _AboutBodyState();
}

class _AboutBodyState extends ConsumerState<_AboutBody> {
  late final TextEditingController _name;
  late final TextEditingController _email;
  final _genderKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.draft.fullName);
    _email = TextEditingController(text: widget.draft.email);
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  void _showGender() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _genderKey.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.ensureVisible(
        target,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: const Duration(milliseconds: 180),
      );
    });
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
          errorText: widget.showErrors ? draft.nameFieldError : null,
          keyboardType: TextInputType.name,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.name],
          inputFormatters: nameInputFormatters,
          onChanged: (v) => set((d) => d.fullName = v),
        ),
        const SizedBox(height: 12),
        const PocketFieldLabel('Date of birth'),
        PocketDobField(
          iso: draft.dateOfBirth,
          errorText: widget.showErrors ? draft.dobFieldError : null,
          onPicked: (iso) {
            set((d) => d.dateOfBirth = iso);
            _showGender();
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
                key: _genderKey,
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
          errorText: widget.showErrors ? draft.emailFieldError : null,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          inputFormatters: emailInputFormatters,
          onChanged: (v) => set((d) => d.email = v),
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
  const _AddressBody({required this.draft, required this.showErrors});

  final SignupDraft draft;
  final bool showErrors;

  @override
  ConsumerState<_AddressBody> createState() => _AddressBodyState();
}

class _AddressBodyState extends ConsumerState<_AddressBody> {
  late final TextEditingController _house;
  late final TextEditingController _area;
  late final TextEditingController _pin;

  @override
  void initState() {
    super.initState();
    _house = TextEditingController(text: widget.draft.buildingName);
    _area = TextEditingController(text: widget.draft.area);
    _pin = TextEditingController(text: widget.draft.postalCode);
  }

  @override
  void dispose() {
    _house.dispose();
    _area.dispose();
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final set = ref.read(signupControllerProvider.notifier).set;
    final country = widget.draft.country;
    final errors = widget.showErrors
        ? widget.draft.addressFieldErrors
        : const <AddressField, String>{};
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
          errorText: errors[AddressField.house],
          textCapitalization: TextCapitalization.words,
          inputFormatters: houseInputFormatters,
          onChanged: (v) => set((d) => d.buildingName = v),
        ),
        const SizedBox(height: 12),
        const PocketFieldLabel('Area'),
        PocketTextField(
          controller: _area,
          hint: 'Shivajinagar',
          errorText: errors[AddressField.area],
          textCapitalization: TextCapitalization.words,
          inputFormatters: areaInputFormatters,
          onChanged: (v) => set((d) => d.area = v),
        ),
        const SizedBox(height: 12),
        PlaceFields(
          country: widget.draft.country,
          state: widget.draft.stateName,
          city: widget.draft.city,
          errors: errors,
          onChanged: (place) => set((d) {
            d.country = place.country;
            d.stateName = place.state;
            d.city = place.city;
          }),
        ),
        const SizedBox(height: 12),
        PocketFieldLabel(postalLabel(country)),
        PocketTextField(
          controller: _pin,
          hint: isIndia(country) ? '411005' : null,
          errorText: errors[AddressField.postal],
          keyboardType: postalDigits(country) == null
              ? TextInputType.text
              : TextInputType.number,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: postalInputFormatters(country),
          onChanged: (v) => set((d) => d.postalCode = v),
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
                ? memberFacingError(catalogAsync.error)
                : 'No injury or health options yet. Try again.',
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
          const PocketSectionLabel('INJURIES'),
          Column(
            spacing: 8,
            children: [
              for (final injury in injuryOptions)
                PocketCheckRow(
                  label: injury,
                  value: draft.injuries.contains(injury),
                  onChanged: (_) {
                    set((d) => d.injuriesNone = false);
                    ref
                        .read(signupControllerProvider.notifier)
                        .toggleId((d) => d.injuries, injury);
                  },
                ),
              PocketCheckRow(
                label: 'No injuries',
                value: draft.injuriesNone,
                onChanged: (_) => set((d) {
                  d.injuriesNone = true;
                  d.injuries.clear();
                }),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const PocketSectionLabel('MEDICAL PROBLEMS'),
          Column(
            spacing: 8,
            children: [
              for (final problem in medicalOptions)
                PocketCheckRow(
                  label: problem,
                  value: draft.medicalProblems.contains(problem),
                  onChanged: (_) {
                    set((d) => d.medicalNone = false);
                    ref
                        .read(signupControllerProvider.notifier)
                        .toggleId((d) => d.medicalProblems, problem);
                  },
                ),
              PocketCheckRow(
                label: 'None of these',
                value: draft.medicalNone,
                onChanged: (_) => set((d) {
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
  const _BodyMetrics({required this.draft, required this.showErrors});

  final SignupDraft draft;
  final bool showErrors;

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
      text: widget.draft.weightKg <= 0
          ? ''
          : formatOneDecimal(widget.draft.weightKg),
    );
    _height = TextEditingController();
    _feet = TextEditingController();
    _inches = TextEditingController();
    _fillHeight(widget.draft.heightCm);
  }

  void _fillHeight(double cm) {
    final blank = cm <= 0;
    final imperial = feetInchesFromCm(cm);
    _height.text = blank ? '' : '${cm.round()}';
    _feet.text = blank ? '' : '${imperial.feet}';
    _inches.text = blank ? '' : '${imperial.inches}';
  }

  void _setWeightUnit(String unit) {
    final from = ref.read(signupControllerProvider).weightUnit;
    if (from == unit) return;
    _weight.text = convertWeightText(_weight.text, from, unit);
    // The draft keeps the exact value, so the BMI does not move.
    ref.read(signupControllerProvider.notifier).set((d) {
      d.weightKg = weightFromKg(d.weightKgStored, unit);
      d.weightUnit = unit;
    });
  }

  void _setHeightUnit(String unit) {
    final draft = ref.read(signupControllerProvider);
    if (draft.heightUnit == unit) return;
    _fillHeight(draft.heightCm);
    ref
        .read(signupControllerProvider.notifier)
        .set((d) => d.heightUnit = unit);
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
    if (ref.read(signupControllerProvider).heightUnit == 'ft') {
      set((d) => d.heightCm = cmFromFeetInchesText(_feet.text, _inches.text));
    } else {
      set((d) => d.heightCm = parseNumber(_height.text) ?? 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(signupControllerProvider);
    final set = ref.read(signupControllerProvider.notifier).set;
    final showErrors = widget.showErrors;
    final imperialErrors = showErrors && draft.heightFieldError != null
        ? feetInchesErrors(_feet.text, _inches.text)
        : (feet: null, inches: null);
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
          'Used for calories and BMI.',
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: PocketPill(
                label: 'kg',
                selected: draft.weightUnit == 'kg',
                onTap: () => _setWeightUnit('kg'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PocketPill(
                label: 'lb',
                selected: draft.weightUnit == 'lb',
                onTap: () => _setWeightUnit('lb'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const PocketFieldLabel('Body weight'),
        PocketTextField(
          controller: _weight,
          errorText: showErrors ? draft.weightFieldError : null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: weightInputFormatters,
          onChanged: (v) => set((d) => d.weightKg = parseNumber(v) ?? 0),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: PocketPill(
                label: 'cm',
                selected: draft.heightUnit == 'cm',
                onTap: () => _setHeightUnit('cm'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PocketPill(
                label: 'ft / in',
                selected: draft.heightUnit == 'ft',
                onTap: () => _setHeightUnit('ft'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const PocketFieldLabel('Height'),
        if (draft.heightUnit == 'ft')
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: PocketTextField(
                  controller: _feet,
                  hint: 'ft',
                  errorText: imperialErrors.feet,
                  inputFormatters: [NumberInputFormatter(digits: 1)],
                  keyboardType: TextInputType.number,
                  onChanged: (_) => _syncHeight(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PocketTextField(
                  controller: _inches,
                  hint: 'in',
                  errorText: imperialErrors.inches,
                  inputFormatters: [NumberInputFormatter(digits: 2)],
                  keyboardType: TextInputType.number,
                  onChanged: (_) => _syncHeight(),
                ),
              ),
            ],
          )
        else
          PocketTextField(
            controller: _height,
            errorText: showErrors ? draft.heightFieldError : null,
            inputFormatters: [NumberInputFormatter(digits: 3)],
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
                bmiText(draft.weightKgStored, draft.heightCmStored),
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
          'At a Gym you tick each machine yourself. Outdoor walk / interval run cardio can be included; strength plans use only ticked machines.',
          style: TextStyle(color: AppColors.muted, height: 1.35),
        ),
        const SizedBox(height: 14),
        for (final item in rows)
          CardioEquipmentTile(
            id: item.id,
            label: _cardioLabel(item),
            imageUrl: item.imageUrl,
            selected: draft.cardioIds.contains(item.id),
            onTap: () => ref
                .read(signupControllerProvider.notifier)
                .toggleId((d) => d.cardioIds, item.id),
          ),
      ],
    );
  }
}
