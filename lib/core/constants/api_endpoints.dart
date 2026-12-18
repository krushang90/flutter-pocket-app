/// Backend API — frontend-only app; all data from this host.
/// No default host after the SaaS/Pocketgym Vercel cleanup.
/// Point a new Pocket backend with: `--dart-define=API_URL=https://.../api`
abstract final class ApiConfig {
  static const defaultBaseUrl = '';

  static String get baseUrl {
    const fromEnv = String.fromEnvironment('API_URL');
    if (fromEnv.isNotEmpty) return fromEnv;
    return defaultBaseUrl;
  }
}

abstract final class ApiEndpoints {
  /// Map: Auth
  static const authLogin = '/auth/login';
  static const authMe = '/auth/me';

  /// Map: Member app
  static const otpRequest = '/member-app/otp/request';
  static const otpVerify = '/member-app/otp/verify';
  static const memberSignup = '/member-app/signup';
  static const entitlements = '/member-app/entitlements';

  /// Map: Home-gym (primary Pocket)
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

  /// Map: Home-app (legacy aliases)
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

  static const membersMe = '/members/me';
  static const membersProgress = '/members/progress';
  static const myGym = '/my-gym';
  static const attendanceMy = '/attendance/my';
  static const attendanceQrToken = '/attendance/qr-token';
  static const notifications = '/notifications';

  static String notificationRead(String id) => '/notifications/$id/read';
  static String homeGymEquipmentItem(String id) => '/home-gym/equipment/$id';
  static String stats({String range = 'week'}) =>
      '/home-gym/stats?range=${Uri.encodeQueryComponent(range)}';
}
