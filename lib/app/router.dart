import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/domain/auth_models.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/login_email_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/home/presentation/notifications_screen.dart';
import '../features/auth/presentation/otp_screen.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/home/presentation/calendar_focus_screen.dart';
import '../features/home/presentation/day_detail_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/home/presentation/muscle_focus_screen.dart';
import '../features/home/presentation/week_plan_screen.dart';
import '../features/onboarding/presentation/plan_ready_screen.dart';
import '../features/onboarding/presentation/signup_flow_screen.dart';
import '../features/plan_setup/presentation/plan_flow_screens.dart';
import '../features/plan_setup/presentation/plan_setup_screen.dart';
import '../features/settings/presentation/help_screen.dart';
import '../features/settings/presentation/my_voice_screen.dart';
import '../features/settings/presentation/settings_flow_screens.dart';
import '../features/settings/presentation/membership_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/plan_setup/presentation/partner_gym_screen.dart';
import '../features/workout/presentation/plan_ended_screen.dart';
import '../features/workout/presentation/workout_flow_screens.dart';
import '../features/workout/presentation/workout_nav.dart';
import '../features/workout/presentation/workout_screen.dart';
import 'module_registry.dart';
import 'shell_scaffold.dart';
import 'tab_activation.dart';

GoRouter createAppRouter(Ref ref) {
  final registry = buildDefaultRegistry(
    homeTab: (_) => const HomeScreen(),
    workoutTab: (_) => const WorkoutScreen(),
    planSetupTab: (_) => const PlanSetupScreen(),
    settingsTab: (_) => const SettingsScreen(),
  );

  final tabs = registry.tabs;

  const openPaths = {'/signup', '/signup/plan'};

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: _AuthRefresh(ref),
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;
      final authPages =
          loc == '/login' || loc == '/login-email' || loc == '/otp' || loc == '/splash';
      const hidden = <String>{};

      if (auth.status == AuthStatus.booting) {
        return loc == '/splash' ? null : '/splash';
      }

      if (auth.status == AuthStatus.unauthenticated) {
        if (loc == '/deletion-requested' ||
            loc == '/help' ||
            loc == '/help-answer') {
          return null;
        }
        if (loc.startsWith('/app') || loc.startsWith('/signup')) {
          return '/login';
        }
        return null;
      }

      if (auth.status == AuthStatus.awaitingOtp) {
        return loc == '/otp' || loc == '/login' || loc == '/login-email'
            ? null
            : '/otp';
      }

      final target = authStatusRoute(auth.status);

      if (auth.status == AuthStatus.needsSignup) {
        if (loc == '/signup' || loc == '/app/add-equipment') return null;
        return '/signup';
      }
      if (auth.status == AuthStatus.needsPlanGeneration) {
        return loc == '/signup/plan' ? null : '/signup/plan';
      }
      if (auth.status == AuthStatus.authenticated) {
        if (authPages || openPaths.contains(loc) || hidden.contains(loc)) {
          return '/app/home';
        }
      }

      return target == loc ? null : null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(path: '/help', builder: (context, state) => const HelpScreen()),
      GoRoute(
        path: '/help-answer',
        builder: (context, state) {
          final extra = state.extra;
          final data = extra is Map
              ? Map<String, dynamic>.from(extra)
              : const {};
          return HelpAnswerScreen(
            topic: '${data['topic'] ?? data['title'] ?? 'My plan'}',
          );
        },
      ),
      GoRoute(
        path: '/login-email',
        builder: (context, state) => const LoginEmailScreen(),
      ),
      GoRoute(
        path: '/deletion-requested',
        builder: (context, state) =>
            DeletionRequestedScreen(deletionDate: '${state.extra ?? ''}'),
      ),
      GoRoute(
        path: '/app/new-consent',
        builder: (context, state) => const NewConsentScreen(),
      ),
      GoRoute(path: '/otp', builder: (context, state) => const OtpScreen()),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const SignupFlowScreen(),
      ),
      GoRoute(
        path: '/signup/plan',
        builder: (context, state) => const PlanReadyScreen(),
      ),
      GoRoute(
        path: '/app/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/app/help',
        builder: (context, state) => const HelpScreen(),
      ),
      GoRoute(
        path: '/app/help-answer',
        builder: (context, state) {
          final extra = state.extra;
          final data = extra is Map
              ? Map<String, dynamic>.from(extra)
              : const {};
          return HelpAnswerScreen(
            topic: '${data['topic'] ?? data['title'] ?? 'My plan'}',
          );
        },
      ),
      GoRoute(
        path: '/app/my-voice',
        builder: (context, state) => const MyVoiceScreen(),
      ),
      GoRoute(
        path: '/app/my-voice-sent',
        builder: (context, state) => const MyVoiceSentScreen(),
      ),
      GoRoute(
        path: '/app/muscle-focus',
        builder: (context, state) => const MuscleFocusScreen(),
      ),
      GoRoute(
        path: '/app/calendar-focus',
        builder: (context, state) => const CalendarFocusScreen(),
      ),
      GoRoute(
        path: '/app/week-plan',
        builder: (context, state) => const WeekPlanScreen(),
      ),
      GoRoute(
        path: '/app/day-detail',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is Map) {
            final map = Map<String, dynamic>.from(extra);
            final planList = map['planListIndex'];
            if (planList is int) {
              return DayDetailScreen(planListIndex: planList);
            }
          }
          final index = extra is int ? extra : int.tryParse('$extra') ?? 0;
          return DayDetailScreen(dayIndex: index);
        },
      ),
      GoRoute(
        path: '/app/workout-medical',
        builder: (context, state) => const WorkoutMedicalScreen(),
      ),
      GoRoute(
        path: '/app/workout-log',
        builder: (context, state) => const WorkoutLogScreen(),
      ),
      GoRoute(
        path: '/app/workout-rest',
        builder: (context, state) => const WorkoutRestScreen(),
      ),
      GoRoute(
        path: '/app/workout-hold',
        builder: (context, state) => const WorkoutHoldScreen(),
      ),
      GoRoute(
        path: '/app/workout-swap',
        builder: (context, state) => WorkoutSwapScreen(
          title: state.extra is String ? state.extra as String : 'Exercise',
        ),
      ),
      GoRoute(
        path: '/app/workout-skip',
        builder: (context, state) => WorkoutSkipScreen(
          title: state.extra is String ? state.extra as String : 'Exercise',
        ),
      ),
      GoRoute(
        path: '/app/workout-paused',
        builder: (context, state) => const WorkoutPausedScreen(),
      ),
      GoRoute(
        path: '/app/workout-cardio',
        builder: (context, state) => const WorkoutCardioScreen(),
      ),
      GoRoute(
        path: '/app/workout-pro',
        builder: (context, state) => const WorkoutProScreen(),
      ),
      GoRoute(
        path: '/app/workout-summary',
        builder: (context, state) => const WorkoutSummaryScreen(),
      ),
      GoRoute(
        path: '/app/workout-weight',
        builder: (context, state) => const WorkoutWeightScreen(),
      ),
      GoRoute(
        path: '/app/workout-welcome',
        builder: (context, state) => const WorkoutWelcomeBackScreen(),
      ),
      GoRoute(
        path: '/app/workout-rating',
        builder: (context, state) => const WorkoutRatingScreen(),
      ),
      GoRoute(
        path: '/app/workout-body',
        builder: (context, state) => const WorkoutBodyMapScreen(),
      ),
      GoRoute(
        path: '/app/equipment',
        builder: (context, state) => const MyEquipmentScreen(),
      ),
      GoRoute(
        path: '/app/custom-plans',
        builder: (context, state) => const CustomPlansScreen(),
      ),
      GoRoute(
        path: '/app/custom-setup',
        builder: (context, state) {
          final name =
              state.uri.queryParameters['name'] ??
              (state.extra is String ? state.extra as String : null);
          final blank = state.uri.queryParameters['blank'] == '1';
          final daysParam = int.tryParse(
            state.uri.queryParameters['days'] ?? '',
          );
          return CustomSetupScreen(
            planName: name,
            startBlank: blank || name == null || name.trim().isEmpty,
            initialDays: daysParam,
          );
        },
      ),
      GoRoute(
        path: '/app/replace-consent',
        builder: (context, state) => ReplaceConsentScreen(
          firstSave: state.uri.queryParameters['fresh'] == '1',
        ),
      ),
      GoRoute(
        path: '/app/days-week',
        builder: (context, state) => const DaysPerWeekScreen(),
      ),
      GoRoute(
        path: '/app/health-safety',
        builder: (context, state) => const HealthSafetyScreen(),
      ),
      GoRoute(
        path: '/app/plan-ready-new',
        builder: (context, state) => const NewPlanReadyScreen(),
      ),
      GoRoute(
        path: '/app/add-equipment',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is Map) {
            final ids = extra['ids'];
            return AddEquipmentScreen(
              initialIds: ids is List
                  ? ids.whereType<String>().toList()
                  : const [],
              expandMachineCategories: extra['expandMachineCategories'] == true,
              startOnAccessories: extra['accessories'] == true,
            );
          }
          return AddEquipmentScreen(
            initialIds: extra is List
                ? extra.whereType<String>().toList()
                : const [],
          );
        },
      ),
      GoRoute(
        path: '/app/exercises-changed',
        builder: (context, state) => const ExercisesChangedScreen(),
      ),
      GoRoute(
        path: '/app/name',
        builder: (context, state) => const NameEditScreen(),
      ),
      GoRoute(
        path: '/app/address',
        builder: (context, state) => const AddressEditScreen(),
      ),
      GoRoute(
        path: '/app/change-mobile',
        builder: (context, state) => const ChangeMobileScreen(),
      ),
      GoRoute(
        path: '/app/email',
        builder: (context, state) => const EmailEditScreen(),
      ),
      GoRoute(
        path: '/app/dob',
        builder: (context, state) => const DobEditScreen(),
      ),
      GoRoute(
        path: '/app/gender',
        builder: (context, state) => const GenderEditScreen(),
      ),
      GoRoute(
        path: '/app/my-body',
        builder: (context, state) => const MyBodyScreen(),
      ),
      GoRoute(
        path: '/app/dont-show',
        builder: (context, state) => const DontShowAgainScreen(),
      ),
      GoRoute(
        path: '/app/favourites',
        builder: (context, state) => const FavouritesScreen(),
      ),
      GoRoute(
        path: '/app/reminders',
        builder: (context, state) => const WorkoutRemindersScreen(),
      ),
      GoRoute(
        path: '/app/safety-off',
        builder: (context, state) => const SafetyWarningScreen(),
      ),
      GoRoute(
        path: '/app/membership',
        builder: (context, state) => const MembershipScreen(),
      ),
      GoRoute(
        path: '/app/membership-trial',
        builder: (context, state) => const MembershipTrialScreen(),
      ),
      GoRoute(
        path: '/app/membership-change',
        builder: (context, state) => MembershipChangeScreen(
          intent: state.uri.queryParameters['intent'],
          preferCustom: state.uri.queryParameters['custom'] == '1',
        ),
      ),
      GoRoute(
        path: '/app/membership-pay',
        builder: (context, state) => MembershipPayScreen(
          planCode: state.uri.queryParameters['plan'] ?? 'guided_monthly',
          intent: state.uri.queryParameters['intent'],
          offerCode: state.uri.queryParameters['offer'],
        ),
      ),
      GoRoute(
        path: '/app/membership-done',
        builder: (context, state) {
          final extra = state.extra;
          return MembershipDoneScreen(
            payload: extra is Map ? Map<String, dynamic>.from(extra) : null,
          );
        },
      ),
      GoRoute(
        path: '/app/membership-autorenew',
        builder: (context, state) => const MembershipAutoRenewScreen(),
      ),
      GoRoute(
        path: '/app/plan-ended',
        builder: (context, state) => const PlanEndedScreen(),
      ),
      GoRoute(
        path: '/app/partner-gym',
        builder: (context, state) => const PartnerGymScreen(),
      ),
      GoRoute(
        path: '/app/legal',
        builder: (context, state) {
          final kind = '${state.extra ?? 'terms'}';
          return LegalScreen(kind: kind);
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ShellScaffold(navigationShell: navigationShell, tabs: tabs);
        },
        branches: [
          for (final tab in tabs)
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: tab.path,
                  builder: (context, state) => TabActivationGate(
                    tabPath: tab.path,
                    child: tab.builder(context),
                  ),
                ),
              ],
            ),
        ],
      ),
    ],
  );
}

class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(this.ref) {
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      notifyListeners();
    });
  }

  final Ref ref;
}
