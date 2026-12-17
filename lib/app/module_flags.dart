/// Soft enable/disable modules without deleting code.
/// Turn off a flag → tab/route disappears; app still boots.
abstract final class ModuleFlags {
  static const auth = true;
  static const onboarding = true;
  static const home = true;
  static const workout = true;
  static const planSetup = true;
  static const settings = true;

  // Secondary / later — enable as ported
  static const profile = true;
  static const renewals = false;
  static const attendanceQr = false;
  static const notifications = true;
  static const help = true;
  static const diet = false; // unwired in RN — keep off
}
