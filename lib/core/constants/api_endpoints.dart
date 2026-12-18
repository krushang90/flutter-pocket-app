/// Backend API — frontend-only app; all data from this host.
/// Override with: `--dart-define=API_URL=https://.../api`
abstract final class ApiConfig {
  static const defaultBaseUrl =
      'https://pocketgym-app-beige.vercel.app/api';

  static String get baseUrl {
    const fromEnv = String.fromEnvironment('API_URL');
    if (fromEnv.isNotEmpty) return fromEnv;
    return defaultBaseUrl;
  }
}

abstract final class ApiEndpoints {
  /// Pocket Nest auth
  static const authLogin = '/auth/login';
  static const authMe = '/auth/me';
  static const otpRequest = '/auth/otp/request';
  static const otpVerify = '/auth/otp/verify';

  /// Pocket Nest plans
  static const plansGenerate = '/plans/generate';
  static const plansActive = '/plans/active';

  /// Pocket Nest sessions
  static const sessionsStart = '/sessions/start';
  static const sessionsToday = '/sessions/today';
  static const sessionsWeek = '/sessions/week';
  static const sessionsReturnStart = '/sessions/return/start';
  static const sessionsMissResolve = '/sessions/miss/resolve';
  static String sessionComplete(String id) => '/sessions/$id/complete';
  static String sessionPause(String id) => '/sessions/$id/pause';
  static String sessionExerciseSkip(String id, String sessionExerciseId) =>
      '/sessions/$id/exercises/$sessionExerciseId/skip';
  static String sessionExerciseSwap(String id, String sessionExerciseId) =>
      '/sessions/$id/exercises/$sessionExerciseId/swap';
  static String sessionExerciseLog(String id, String sessionExerciseId) =>
      '/sessions/$id/exercises/$sessionExerciseId/log';

  /// Public Pocket catalogs (no auth).
  static const catalogEquipment = '/catalog/equipment';
  static const catalogExercises = '/catalog/exercises';
  static const catalogInjuries = '/catalog/injuries';
  static const catalogMedical = '/catalog/medical';
  static const catalogHelp = '/catalog/help';
  static const catalogGoals = '/catalog/goals';
  static const catalogOptions = '/catalog/options';

  /// Member profile (Pocket Nest)
  static const membersMe = '/members/me';
  static const membersEquipment = '/members/me/equipment';
  static const membersInjuries = '/members/me/injuries';
  static const membersMedical = '/members/me/medical';
  static const membersProgress = '/members/progress';

  /// Legacy member-app / home-gym aliases (kept for soft fallbacks).
  static const memberSignup = '/member-app/signup';
  static const entitlements = '/member-app/entitlements';
  static const homeGymProfile = '/home-gym/profile';
  static const homeGymRuntime = '/home-gym/runtime';
  static const homeGymPlans = '/home-gym/plans';
  static const homeGymPlansGenerate = '/home-gym/plans/generate';
  static const homeGymPlansVerify = '/home-gym/plans/verify';
  static const homeGymEquipment = '/home-gym/equipment';
  static const homeGymStats = '/home-gym/stats';
  static const homeGymContent = '/home-gym/content';
  static const homeGymAvatar = '/home-gym/avatar';
  static const homeGymPushToken = '/home-gym/push-token';
  static const homeGymAccount = '/home-gym/account';
  static const homeGymSubscribe = '/home-gym/subscribe';
  static const homeAppEntitlements = '/home-app/entitlements';
  static const homeAppPlans = '/home-app/plans';
  static const homeAppSubscribe = '/home-app/subscribe';
  static const homeAppProfile = '/home-app/profile';
  static const homeAppEquipment = '/home-app/equipment';
  static const homeAppPlansGenerate = '/home-app/plans/generate';
  static const homeAppWorkout = '/home-app/workout';
  static const homeAppDiet = '/home-app/diet';
  static const homeAppProgress = '/home-app/progress';
  static String homeAppEquipmentItem(String id) => '/home-app/equipment/$id';
  static const myGym = '/my-gym';
  static const attendanceMy = '/attendance/my';
  static const attendanceQrToken = '/attendance/qr-token';
  static const notifications = '/notifications';
  static String notificationRead(String id) => '/notifications/$id/read';
  static String homeGymEquipmentItem(String id) => '/home-gym/equipment/$id';
  static String stats({String range = 'week'}) =>
      '/home-gym/stats?range=${Uri.encodeQueryComponent(range)}';
}
