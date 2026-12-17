import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final onboardingStoreProvider = Provider<OnboardingStore>((ref) {
  return OnboardingStore();
});

/// Local gates (also synced from /home-gym/runtime when available).
class OnboardingStore {
  static const _productPrefix = 'pocket_product_';
  static const _signupPrefix = 'pocket_signup_done_';
  static const _equipPrefix = 'pocket_equip_done_';
  static const _planPrefix = 'pocket_plan_done_';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<void> setProductSelected(String phone) async {
    await (await _prefs).setBool('$_productPrefix$phone', true);
  }

  Future<bool> isProductSelected(String phone) async {
    return (await _prefs).getBool('$_productPrefix$phone') ?? false;
  }

  Future<void> setSignupDone(String phone, {bool value = true}) async {
    await (await _prefs).setBool('$_signupPrefix$phone', value);
  }

  Future<bool> isSignupDone(String phone) async {
    return (await _prefs).getBool('$_signupPrefix$phone') ?? false;
  }

  Future<void> setEquipmentDone(String phone, {bool value = true}) async {
    await (await _prefs).setBool('$_equipPrefix$phone', value);
  }

  Future<bool> isEquipmentDone(String phone) async {
    return (await _prefs).getBool('$_equipPrefix$phone') ?? false;
  }

  Future<void> setPlanDone(String phone, {bool value = true}) async {
    await (await _prefs).setBool('$_planPrefix$phone', value);
  }

  Future<bool> isPlanDone(String phone) async {
    return (await _prefs).getBool('$_planPrefix$phone') ?? false;
  }

  Future<void> clearForPhone(String phone) async {
    final p = await _prefs;
    await p.remove('$_productPrefix$phone');
    await p.remove('$_signupPrefix$phone');
    await p.remove('$_equipPrefix$phone');
    await p.remove('$_planPrefix$phone');
  }
}
