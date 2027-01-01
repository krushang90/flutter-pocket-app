import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/validation/field_validators.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../auth/domain/auth_models.dart';
import '../../plan_setup/data/home_profile_options.dart';

enum SignupStepId {
  platform,
  about,
  guardian,
  address,
  experience,
  trainPlace,
  equipment,
  cardio,
  goal,
  planType,
  injuries,
  doctor,
  body,
  duration,
  safety,
}

class SignupDraft {
  SignupDraft({
    this.stepIndex = 0,
    this.platformConsent = false,
    this.fullName = '',
    this.email = '',
    this.dateOfBirth = '',
    this.gender = 'male',
    this.guardianConsent = false,
    this.guardianName = '',
    this.area = '',
    this.city = '',
    this.postalCode = '',
    this.blockNo = '',
    this.buildingName = '',
    this.stateName = '',
    this.country = 'India',
    this.experience = 'beginner',
    this.trainPlace = 'gym',
    List<String>? equipmentIds,
    List<String>? cardioIds,
    this.goal = 'stay_fit',
    this.planType = 'full_body',
    List<String>? injuries,
    List<String>? medicalProblems,
    this.doctorConsent = false,
    this.injuriesNone = false,
    this.medicalNone = false,
    this.emailSkipped = false,
    this.emailVerified = false,
    this.emailOtp = '',
    this.heightCm = 0,
    this.weightKg = 0,
    this.weightUnit = 'kg',
    this.heightUnit = 'cm',
    this.sessionMinutes = 60,
    this.safetyAck = false,
    this.reminderEnabled = false,
    this.reminderHour = 6,
    this.reminderMinute = 30,
  })  : equipmentIds = equipmentIds ?? <String>[],
        cardioIds = cardioIds ?? <String>[],
        injuries = injuries ?? <String>[],
        medicalProblems = medicalProblems ?? <String>[];

  int stepIndex;
  bool platformConsent;
  String fullName;
  String email;
  String dateOfBirth;
  String gender;
  bool guardianConsent;
  String guardianName;
  String area;
  String city;
  String postalCode;
  String blockNo;
  String buildingName;
  String stateName;
  String country;
  String experience;
  String trainPlace;
  final List<String> equipmentIds;
  final List<String> cardioIds;
  String goal;
  String planType;
  final List<String> injuries;
  final List<String> medicalProblems;
  bool doctorConsent;
  bool injuriesNone;
  bool medicalNone;
  bool emailSkipped;
  bool emailVerified;
  String emailOtp;
  /// 0 until the member fills it in. [weightKg] is in [weightUnit].
  double heightCm;
  double weightKg;
  String weightUnit;
  String heightUnit;
  int sessionMinutes;
  bool safetyAck;
  bool reminderEnabled;
  int reminderHour;
  int reminderMinute;

  double get weightKgStored =>
      weightUnit == 'lb' ? weightKg / 2.2 : weightKg;

  /// [heightCm] is always cm. [heightUnit] only picks the input fields.
  double get heightCmStored => heightCm;

  double get bmi {
    final h = heightCmStored / 100;
    if (h <= 0) return 0;
    return weightKgStored / (h * h);
  }

  int get recommendedMinutes {
    final fat = goal == 'fat_loss' || goal.contains('fat');
    return fat && experience == 'beginner' ? 45 : 60;
  }

  bool get isMinor {
    final dob = DateTime.tryParse(dateOfBirth);
    if (dob == null) return false;
    final now = DateTime.now();
    var age = now.year - dob.year;
    if (now.month < dob.month ||
        (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age < 18;
  }

  List<SignupStepId> get steps {
    return [
      SignupStepId.platform,
      SignupStepId.about,
      SignupStepId.address,
      SignupStepId.experience,
      SignupStepId.trainPlace,
      if (trainPlace != 'none') SignupStepId.equipment,
      if (trainPlace != 'none') SignupStepId.cardio,
      SignupStepId.goal,
      SignupStepId.planType,
      SignupStepId.injuries,
      SignupStepId.body,
      SignupStepId.duration,
      SignupStepId.safety,
    ];
  }

  int canvasStep(SignupStepId step) {
    return switch (step) {
      SignupStepId.platform => 3,
      SignupStepId.about || SignupStepId.guardian => 4,
      SignupStepId.address => 5,
      SignupStepId.experience => 6,
      SignupStepId.trainPlace || SignupStepId.equipment => 7,
      SignupStepId.cardio => 8,
      SignupStepId.goal => 9,
      SignupStepId.planType => 10,
      SignupStepId.injuries || SignupStepId.doctor => 11,
      SignupStepId.body => 12,
      SignupStepId.duration => 13,
      SignupStepId.safety => 14,
    };
  }

  SignupStepId get current {
    final list = steps;
    final index = stepIndex.clamp(0, list.length - 1);
    return list[index];
  }

  String? get nameFieldError => nameError(fullName);
  String? get dobFieldError => dobError(dateOfBirth);
  String? get emailFieldError => emailError(email, required: false);
  String? get weightFieldError => weightError(weightKg, unit: weightUnit);
  String? get heightFieldError => heightCmError(heightCm);

  Map<AddressField, String> get addressFieldErrors => addressFormErrors(
        blockNo: blockNo,
        house: buildingName,
        area: area,
        country: country.trim().isEmpty ? 'India' : country,
        state: stateName,
        city: city,
        postal: postalCode,
      );

  String? validateCurrent() => validateStep(current);

  /// First problem on [step], or null when it is complete.
  String? validateStep(SignupStepId step) {
    switch (step) {
      case SignupStepId.platform:
        return platformConsent ? null : 'Accept platform consent to continue.';
      case SignupStepId.about:
        final error = nameFieldError ?? dobFieldError ?? emailFieldError;
        if (error != null) return error;
        if (!const {'male', 'female', 'other', 'prefer_not'}.contains(gender)) {
          return 'Choose a gender.';
        }
        return null;
      case SignupStepId.guardian:
        return guardianConsent ? null : 'A guardian must consent.';
      case SignupStepId.address:
        return addressFieldErrors.values.firstOrNull;
      case SignupStepId.injuries:
        if (medicalProblems.any((m) => m.toLowerCase() == 'other')) {
          return 'Please consult your doctor or physio';
        }
        if (!injuriesNone && injuries.isEmpty) {
          return 'Choose injuries, or No injuries.';
        }
        if (!medicalNone && medicalProblems.isEmpty) {
          return 'Choose medical problems, or None of these.';
        }
        return null;
      case SignupStepId.doctor:
        return doctorConsent ? null : 'Doctor consent is required.';
      case SignupStepId.duration:
        final min = sessionMinimumMinutes(
          goal: goal,
          experience: experience,
          trainPlace: trainPlace,
        );
        if (sessionMinutes < min) return 'Session time is below the minimum.';
        return null;
      case SignupStepId.safety:
        return safetyAck ? null : 'Read and accept the safety warning.';
      case SignupStepId.body:
        return weightFieldError ?? heightFieldError;
      default:
        return null;
    }
  }

  HomeOnboardingPayload toPayload() {
    return HomeOnboardingPayload(
      fullName: fullName.trim(),
      email: email.trim(),
      dateOfBirth: dateOfBirth,
      heightCm: heightCmStored,
      weightKg: weightKgStored,
      goal: normalizeProfileGoal(goal),
      experience: experience,
      gender: gender,
      sessionMinutes: sessionMinutes,
      injuries: injuries.where((i) => i != 'None').toList(),
      medicalProblems: medicalNone ? const [] : medicalProblems,
      medicalConsent: medicalNone || medicalProblems.isEmpty || doctorConsent,
      area: area.trim(),
      city: city.trim(),
      postalCode: postalCode.trim(),
      blockNo: blockNo.trim(),
      buildingName: buildingName.trim(),
      state: stateName.trim(),
      country: country.trim().isEmpty ? 'India' : country.trim(),
      trainPlace: trainPlace,
    );
  }

  Map<String, dynamic> runtimePatch() => {
        'platform_consent': platformConsent,
        'guardian_consent': guardianConsent,
        'guardian_name': guardianName.trim(),
        'train_place': trainPlace,
        'equipment_ids': equipmentIds,
        'cardio_ids': cardioIds,
        'plan_type': planType,
        'safety_acknowledged': safetyAck,
        'safety_warning_enabled': true,
        'reminder_enabled': reminderEnabled,
        'reminder_hour': reminderHour,
        'reminder_minute': reminderMinute,
        'session_minutes': sessionMinutes,
        'weight_unit': weightUnit,
        'height_unit': heightUnit,
        'email_verified': emailVerified,
        'injuries_none': injuriesNone,
        'medical_none': medicalNone,
        'signup_flow': 'pdf-s02-s16',
      };

  Map<String, dynamic> toJson() => {
        'stepIndex': stepIndex,
        'platformConsent': platformConsent,
        'fullName': fullName,
        'email': email,
        'dateOfBirth': dateOfBirth,
        'gender': gender,
        'guardianConsent': guardianConsent,
        'guardianName': guardianName,
        'area': area,
        'city': city,
        'postalCode': postalCode,
        'blockNo': blockNo,
        'buildingName': buildingName,
        'stateName': stateName,
        'country': country,
        'experience': experience,
        'trainPlace': trainPlace,
        'equipmentIds': equipmentIds,
        'cardioIds': cardioIds,
        'goal': goal,
        'planType': planType,
        'injuries': injuries,
        'medicalProblems': medicalProblems,
        'doctorConsent': doctorConsent,
        'injuriesNone': injuriesNone,
        'medicalNone': medicalNone,
        'emailSkipped': emailSkipped,
        'emailVerified': emailVerified,
        'heightCm': heightCm,
        'weightKg': weightKg,
        'weightUnit': weightUnit,
        'heightUnit': heightUnit,
        'sessionMinutes': sessionMinutes,
        'safetyAck': safetyAck,
        'reminderEnabled': reminderEnabled,
        'reminderHour': reminderHour,
        'reminderMinute': reminderMinute,
      };

  factory SignupDraft.fromJson(Map<String, dynamic> json) {
    List<String> strings(Object? raw) {
      if (raw is! List) return <String>[];
      return raw.map((e) => '$e').toList();
    }

    return SignupDraft(
      stepIndex: (json['stepIndex'] as num?)?.toInt() ?? 0,
      platformConsent: json['platformConsent'] == true,
      fullName: '${json['fullName'] ?? ''}',
      email: '${json['email'] ?? ''}',
      dateOfBirth: '${json['dateOfBirth'] ?? ''}',
      gender: '${json['gender'] ?? 'male'}',
      guardianConsent: json['guardianConsent'] == true,
      guardianName: '${json['guardianName'] ?? ''}',
      area: '${json['area'] ?? ''}',
      city: '${json['city'] ?? ''}',
      postalCode: '${json['postalCode'] ?? ''}',
      blockNo: '${json['blockNo'] ?? ''}',
      buildingName: '${json['buildingName'] ?? ''}',
      stateName: '${json['stateName'] ?? ''}',
      country: '${json['country'] ?? 'India'}',
      experience: '${json['experience'] ?? 'beginner'}',
      trainPlace: '${json['trainPlace'] ?? 'gym'}',
      equipmentIds: strings(json['equipmentIds']),
      cardioIds: strings(json['cardioIds']),
      goal: normalizeProfileGoal('${json['goal'] ?? 'stay_fit'}'),
      // Older drafts can hold `without_equipment`, which has no card any more.
      planType: json['planType'] == 'without_equipment'
          ? 'full_body'
          : '${json['planType'] ?? 'full_body'}',
      injuries: strings(json['injuries']),
      medicalProblems: strings(json['medicalProblems']),
      doctorConsent: json['doctorConsent'] == true,
      injuriesNone: json['injuriesNone'] == true,
      medicalNone: json['medicalNone'] == true,
      emailSkipped: json['emailSkipped'] == true,
      emailVerified: json['emailVerified'] == true,
      heightCm: (json['heightCm'] as num?)?.toDouble() ?? 0,
      weightKg: (json['weightKg'] as num?)?.toDouble() ?? 0,
      weightUnit: '${json['weightUnit'] ?? 'kg'}',
      heightUnit: '${json['heightUnit'] ?? 'cm'}',
      sessionMinutes: (json['sessionMinutes'] as num?)?.toInt() ?? 60,
      safetyAck: json['safetyAck'] == true,
      reminderEnabled: json['reminderEnabled'] == true,
      reminderHour: (json['reminderHour'] as num?)?.toInt() ?? 6,
      reminderMinute: (json['reminderMinute'] as num?)?.toInt() ?? 30,
    );
  }
}

class SignupDraftStore {
  static const _key = 'pocket_signup_draft_v1';

  Future<SignupDraft> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null || raw.isEmpty) return SignupDraft();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return SignupDraft.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return SignupDraft();
  }

  Future<void> save(SignupDraft draft) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(draft.toJson()));
  }

  Future<void> clear() async {
    await (await SharedPreferences.getInstance()).remove(_key);
  }
}
