import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/workout/domain/favourite_rules.dart';
import '../network/member_api.dart';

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
    if (lastWeightCheckCount > 0 && countedWorkouts <= lastWeightCheckCount) {
      return false;
    }
    if (countedWorkouts < 10) return false;
    if ((countedWorkouts - 10) % 60 != 0) return false;
    final year = DateTime.now().year;
    final used = ratingYear == year ? ratingCountYear : 0;
    return used < 3;
  }
}

String? nestReminderTime(String value) {
  if (value == 'Usual' || value == 'Off' || value.trim().isEmpty) return null;
  final match = RegExp(
    r'^(\d{1,2}):(\d{2})(?:\s*(AM|PM))?',
    caseSensitive: false,
  ).firstMatch(value.trim());
  if (match == null) return value;
  var hour = int.parse(match.group(1)!);
  final minute = match.group(2)!;
  final suffix = (match.group(3) ?? '').toUpperCase();
  if (suffix == 'PM' && hour < 12) hour += 12;
  if (suffix == 'AM' && hour == 12) hour = 0;
  return '${hour.toString().padLeft(2, '0')}:$minute:00';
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
    await hydrateFromNest();
  }

  Future<void> hydrateFromNest() async {
    var next = state;
    try {
      final settings = await ref.read(memberApiProvider).fetchMemberSettings();
      final raw = settings['settings'] is Map
          ? Map<String, dynamic>.from(settings['settings'] as Map)
          : settings;
      next = next.copyWith(
        calendarEnabled: raw['show_calendar'] != false,
        showMuscleGroups: raw['show_muscle_focus'] != false,
        showCalories: raw['show_calories_in_focus'] != false,
        reminderEmojis: raw['emoji_on'] != false,
      );
    } catch (_) {}
    try {
      final fav = await ref.read(memberApiProvider).fetchFavourites();
      final items = fav['items'] ?? fav['favourites'];
      if (items is List) {
        final names = <String>[];
        final details = <String, FavouriteSlot>{};
        for (final row in items.whereType<Map>()) {
          final map = Map<String, dynamic>.from(row);
          final name = '${map['name'] ?? ''}'.trim();
          if (name.isEmpty) continue;
          names.add(name);
          details[name] = FavouriteSlot(
            name: name,
            muscle: '${map['main_muscle_code'] ?? map['muscle'] ?? ''}',
            type: '${map['exercise_type'] ?? map['type'] ?? 'equipment'}',
            exerciseId: '${map['exercise_id'] ?? ''}'.trim(),
            imageUrl: '${map['image_url'] ?? ''}'.trim(),
          );
        }
        next = next.copyWith(favourites: names, favouriteDetails: details);
      }
    } catch (_) {}
    try {
      final rem = await ref.read(memberApiProvider).fetchReminders();
      final days = rem['items'] ?? rem['days'] ?? rem['reminders'];
      if (days is List && days.isNotEmpty) {
        const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        final times = <String, String>{};
        for (final row in days.whereType<Map>()) {
          final map = Map<String, dynamic>.from(row);
          final wd = map['weekday'];
          final idx = wd is num ? wd.toInt() : int.tryParse('$wd') ?? -1;
          if (idx < 0 || idx > 6) continue;
          if (map['enabled'] == false) {
            times[labels[idx]] = 'Off';
          } else {
            times[labels[idx]] = '${map['time_local'] ?? 'Usual'}';
          }
        }
        if (times.isNotEmpty) next = next.copyWith(weekdayTimes: times);
      }
    } catch (_) {}
    state = next;
    await PocketUiStore().save(next);
  }

  Future<void> patch(PocketUiState next) async {
    state = next;
    await PocketUiStore().save(next);
    try {
      await ref.read(memberApiProvider).putMemberSettings({
        'show_calendar': next.calendarEnabled,
        'show_muscle_focus': next.showMuscleGroups,
        'show_calories_in_focus': next.showCalories,
        'emoji_on': next.reminderEmojis,
      });
    } catch (_) {}
    try {
      const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      await ref.read(memberApiProvider).putReminders([
        for (var i = 0; i < labels.length; i++)
          {
            'weekday': i,
            'enabled': (next.weekdayTimes[labels[i]] ?? 'Usual') != 'Off',
            'time_local': nestReminderTime(next.weekdayTimes[labels[i]] ?? 'Usual'),
          },
      ]);
    } catch (_) {}
  }
}

final pocketUiProvider =
    NotifierProvider<PocketUiController, PocketUiState>(PocketUiController.new);
