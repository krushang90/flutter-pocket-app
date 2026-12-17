import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/workout/domain/favourite_rules.dart';

class PocketUiState {
  const PocketUiState({
    this.calendarEnabled = true,
    this.showMuscleGroups = true,
    this.showCalories = true,
    this.statsRange = 'week',
    this.reminderEmojis = true,
    this.weekdayTimes = const {},
    this.favourites = const [],
    this.favouriteDetails = const {},
    this.guardianConsent = false,
    this.countedWorkouts = 0,
    this.lastWeightCheckCount = 0,
    this.weightCheckLaters = 0,
    this.lastWeightKg,
    this.ratingYear = 0,
    this.ratingCountYear = 0,
    this.ratingPausedUntil,
    this.unfinishedRecent = 0,
    this.skipCounts = const {},
    this.lastSessionDate,
    this.weekShiftsUsed = 0,
    this.pendingRepeatDay,
    this.medicalHold = false,
    this.customPlanTipShown = false,
    this.heightUnit = 'cm',
  });

  final bool calendarEnabled;
  final bool showMuscleGroups;
  final bool showCalories;
  final String statsRange;
  final bool reminderEmojis;
  final Map<String, String> weekdayTimes;
  final List<String> favourites;
  final Map<String, FavouriteSlot> favouriteDetails;
  final bool guardianConsent;
  final int countedWorkouts;
  final int lastWeightCheckCount;
  final int weightCheckLaters;
  final double? lastWeightKg;
  final int ratingYear;
  final int ratingCountYear;
  final String? ratingPausedUntil;
  final int unfinishedRecent;
  final Map<String, int> skipCounts;
  final String? lastSessionDate;
  final int weekShiftsUsed;
  final int? pendingRepeatDay;
  final bool medicalHold;
  final bool customPlanTipShown;
  final String heightUnit;

  PocketUiState copyWith({
    bool? calendarEnabled,
    bool? showMuscleGroups,
    bool? showCalories,
    String? statsRange,
    bool? reminderEmojis,
    Map<String, String>? weekdayTimes,
    List<String>? favourites,
    Map<String, FavouriteSlot>? favouriteDetails,
    bool? guardianConsent,
    int? countedWorkouts,
    int? lastWeightCheckCount,
    int? weightCheckLaters,
    double? lastWeightKg,
    int? ratingYear,
    int? ratingCountYear,
    String? ratingPausedUntil,
    int? unfinishedRecent,
    Map<String, int>? skipCounts,
    String? lastSessionDate,
    int? weekShiftsUsed,
    int? pendingRepeatDay,
    bool clearPendingRepeat = false,
    bool? medicalHold,
    bool? customPlanTipShown,
    String? heightUnit,
  }) {
    return PocketUiState(
      calendarEnabled: calendarEnabled ?? this.calendarEnabled,
      showMuscleGroups: showMuscleGroups ?? this.showMuscleGroups,
      showCalories: showCalories ?? this.showCalories,
      statsRange: statsRange ?? this.statsRange,
      reminderEmojis: reminderEmojis ?? this.reminderEmojis,
      weekdayTimes: weekdayTimes ?? this.weekdayTimes,
      favourites: favourites ?? this.favourites,
      favouriteDetails: favouriteDetails ?? this.favouriteDetails,
      guardianConsent: guardianConsent ?? this.guardianConsent,
      countedWorkouts: countedWorkouts ?? this.countedWorkouts,
      lastWeightCheckCount: lastWeightCheckCount ?? this.lastWeightCheckCount,
      weightCheckLaters: weightCheckLaters ?? this.weightCheckLaters,
      lastWeightKg: lastWeightKg ?? this.lastWeightKg,
      ratingYear: ratingYear ?? this.ratingYear,
      ratingCountYear: ratingCountYear ?? this.ratingCountYear,
      ratingPausedUntil: ratingPausedUntil ?? this.ratingPausedUntil,
      unfinishedRecent: unfinishedRecent ?? this.unfinishedRecent,
      skipCounts: skipCounts ?? this.skipCounts,
      lastSessionDate: lastSessionDate ?? this.lastSessionDate,
      weekShiftsUsed: weekShiftsUsed ?? this.weekShiftsUsed,
      pendingRepeatDay:
          clearPendingRepeat ? null : (pendingRepeatDay ?? this.pendingRepeatDay),
      medicalHold: medicalHold ?? this.medicalHold,
      customPlanTipShown: customPlanTipShown ?? this.customPlanTipShown,
      heightUnit: heightUnit ?? this.heightUnit,
    );
  }

  Map<String, dynamic> toJson() => {
        'calendarEnabled': calendarEnabled,
        'showMuscleGroups': showMuscleGroups,
        'showCalories': showCalories,
        'statsRange': statsRange,
        'reminderEmojis': reminderEmojis,
        'weekdayTimes': weekdayTimes,
        'favourites': favourites,
        'favouriteDetails': {
          for (final entry in favouriteDetails.entries) entry.key: entry.value.toJson(),
        },
        'guardianConsent': guardianConsent,
        'countedWorkouts': countedWorkouts,
        'lastWeightCheckCount': lastWeightCheckCount,
        'weightCheckLaters': weightCheckLaters,
        'lastWeightKg': lastWeightKg,
        'ratingYear': ratingYear,
        'ratingCountYear': ratingCountYear,
        'ratingPausedUntil': ratingPausedUntil,
        'unfinishedRecent': unfinishedRecent,
        'skipCounts': skipCounts,
        'lastSessionDate': lastSessionDate,
        'weekShiftsUsed': weekShiftsUsed,
        'pendingRepeatDay': pendingRepeatDay,
        'medicalHold': medicalHold,
        'customPlanTipShown': customPlanTipShown,
        'heightUnit': heightUnit,
      };

  factory PocketUiState.fromJson(Map<String, dynamic> json) {
    Map<String, String> times() {
      final raw = json['weekdayTimes'];
      if (raw is! Map) return {};
      return raw.map((k, v) => MapEntry('$k', '$v'));
    }

    Map<String, int> skips() {
      final raw = json['skipCounts'];
      if (raw is! Map) return {};
      return raw.map((k, v) => MapEntry('$k', (v as num?)?.toInt() ?? 0));
    }

    Map<String, FavouriteSlot> details() {
      final raw = json['favouriteDetails'];
      if (raw is! Map) return {};
      return raw.map((key, value) {
        final map = value is Map
            ? Map<String, dynamic>.from(value)
            : <String, dynamic>{};
        return MapEntry('$key', FavouriteSlot.fromJson('$key', map));
      });
    }

    return PocketUiState(
      calendarEnabled: json['calendarEnabled'] != false,
      showMuscleGroups: json['showMuscleGroups'] != false,
      showCalories: json['showCalories'] != false,
      statsRange: '${json['statsRange'] ?? 'week'}',
      reminderEmojis: json['reminderEmojis'] != false,
      weekdayTimes: times(),
      favourites: (json['favourites'] as List? ?? const [])
          .map((e) => '$e')
          .toList(),
      favouriteDetails: details(),
      guardianConsent: json['guardianConsent'] == true,
      countedWorkouts: (json['countedWorkouts'] as num?)?.toInt() ?? 0,
      lastWeightCheckCount: (json['lastWeightCheckCount'] as num?)?.toInt() ?? 0,
      weightCheckLaters: (json['weightCheckLaters'] as num?)?.toInt() ?? 0,
      lastWeightKg: (json['lastWeightKg'] as num?)?.toDouble(),
      ratingYear: (json['ratingYear'] as num?)?.toInt() ?? 0,
      ratingCountYear: (json['ratingCountYear'] as num?)?.toInt() ?? 0,
      ratingPausedUntil: json['ratingPausedUntil']?.toString(),
      unfinishedRecent: (json['unfinishedRecent'] as num?)?.toInt() ?? 0,
      skipCounts: skips(),
      lastSessionDate: json['lastSessionDate']?.toString(),
      weekShiftsUsed: (json['weekShiftsUsed'] as num?)?.toInt() ?? 0,
      pendingRepeatDay: (json['pendingRepeatDay'] as num?)?.toInt(),
      medicalHold: json['medicalHold'] == true,
      customPlanTipShown: json['customPlanTipShown'] == true,
      heightUnit: '${json['heightUnit'] ?? 'cm'}',
    );
  }

  bool get weightCheckDue {
    if (countedWorkouts < 10) return false;
    if (countedWorkouts - lastWeightCheckCount < 10) return false;
    if (weightCheckLaters >= 3 && countedWorkouts - lastWeightCheckCount < 20) {
      return false;
    }
    return countedWorkouts % 10 == 0 ||
        countedWorkouts - lastWeightCheckCount >= 10;
  }

  bool get ratingDue {
    final paused = DateTime.tryParse(ratingPausedUntil ?? '');
    if (paused != null && DateTime.now().isBefore(paused)) return false;
    if (weightCheckDue) return false;
    if (countedWorkouts < 10) return false;
    if ((countedWorkouts - 10) % 60 != 0) return false;
    final year = DateTime.now().year;
    final used = ratingYear == year ? ratingCountYear : 0;
    return used < 3;
  }
}

class PocketUiStore {
  static const _key = 'pocket_ui_state_v1';

  Future<PocketUiState> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null || raw.isEmpty) return const PocketUiState();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return PocketUiState.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return const PocketUiState();
  }

  Future<void> save(PocketUiState state) async {
    await (await SharedPreferences.getInstance()).setString(
      _key,
      jsonEncode(state.toJson()),
    );
  }
}

class PocketUiController extends Notifier<PocketUiState> {
  @override
  PocketUiState build() {
    Future.microtask(_hydrate);
    return const PocketUiState();
  }

  Future<void> _hydrate() async {
    state = await PocketUiStore().load();
  }

  Future<void> patch(PocketUiState next) async {
    state = next;
    await PocketUiStore().save(next);
  }
}

final pocketUiProvider =
    NotifierProvider<PocketUiController, PocketUiState>(PocketUiController.new);
