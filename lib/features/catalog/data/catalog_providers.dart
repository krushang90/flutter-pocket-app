import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../equipment/data/home_equipment_catalog.dart';
import 'catalog_repository.dart';

final equipmentCatalogProvider =
    AsyncNotifierProvider<EquipmentCatalogNotifier, List<CatalogCategory>>(
  EquipmentCatalogNotifier.new,
);

/// Goals / plan types / session minutes from `GET /catalog/options`.
final catalogOptionsProvider =
    AsyncNotifierProvider<CatalogOptionsNotifier, CatalogOptions>(
  CatalogOptionsNotifier.new,
);

/// Goals from options (preferred) or `/catalog/goals` — never static when API set.
final goalOptionsProvider =
    AsyncNotifierProvider<GoalOptionsNotifier, List<CatalogChoice>>(
  GoalOptionsNotifier.new,
);

final helpCatalogProvider =
    AsyncNotifierProvider<HelpCatalogNotifier, List<HelpTopic>>(
  HelpCatalogNotifier.new,
);

final catalogExercisesProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final repo = ref.read(catalogRepositoryProvider);
  if (!repo.apiConfigured) return const [];
  return repo.fetchExercises();
});

final bodyMapCatalogProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final repo = ref.read(catalogRepositoryProvider);
  if (!repo.apiConfigured) return const [];
  return repo.fetchBodyMap();
});

final musclesCatalogProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final repo = ref.read(catalogRepositoryProvider);
  if (!repo.apiConfigured) return const [];
  return repo.fetchMuscles();
});

class CatalogOptionsNotifier extends AsyncNotifier<CatalogOptions> {
  @override
  Future<CatalogOptions> build() => _load();

  Future<CatalogOptions> _load() async {
    final repo = ref.read(catalogRepositoryProvider);
    if (!repo.apiConfigured) return const CatalogOptions();
    return repo.fetchOptions();
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(_load);
  }
}

class GoalOptionsNotifier extends AsyncNotifier<List<CatalogChoice>> {
  @override
  Future<List<CatalogChoice>> build() => _load();

  Future<List<CatalogChoice>> _load() async {
    final options = await ref.watch(catalogOptionsProvider.future);
    if (options.goals.isNotEmpty) return options.goals;
    final repo = ref.read(catalogRepositoryProvider);
    if (!repo.apiConfigured) return const [];
    return repo.fetchGoalOptions();
  }

  Future<void> refresh() async {
    await ref.read(catalogOptionsProvider.notifier).refresh();
    state = await AsyncValue.guard(_load);
  }
}

class HelpCatalogNotifier extends AsyncNotifier<List<HelpTopic>> {
  @override
  Future<List<HelpTopic>> build() => _load();

  Future<List<HelpTopic>> _load() async {
    final repo = ref.read(catalogRepositoryProvider);
    if (!repo.apiConfigured) return const [];
    return repo.fetchHelpTopics();
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(_load);
  }
}

class EquipmentCatalogNotifier extends AsyncNotifier<List<CatalogCategory>> {
  @override
  Future<List<CatalogCategory>> build() => _load();

  Future<List<CatalogCategory>> _load() async {
    final repo = ref.read(catalogRepositoryProvider);
    if (!repo.apiConfigured) {
      EquipmentCatalogRegistry.clear();
      return const [];
    }
    return repo.fetchEquipmentCategories();
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(_load);
  }
}

class ProfileCatalogLists {
  const ProfileCatalogLists({
    required this.injuries,
    required this.medical,
    required this.apiConfigured,
  });

  final List<String> injuries;
  final List<String> medical;
  final bool apiConfigured;
}

final catalogContentProvider =
    FutureProvider<Map<String, String>>((ref) async {
  final repo = ref.read(catalogRepositoryProvider);
  if (!repo.apiConfigured) return const {};
  try {
    final payload = await repo.fetchContentMap();
    return payload;
  } catch (_) {
    return const {};
  }
});

final profileCatalogProvider =
    AsyncNotifierProvider<ProfileCatalogNotifier, ProfileCatalogLists>(
  ProfileCatalogNotifier.new,
);

class ProfileCatalogNotifier extends AsyncNotifier<ProfileCatalogLists> {
  @override
  Future<ProfileCatalogLists> build() => _load();

  Future<ProfileCatalogLists> _load() async {
    final repo = ref.read(catalogRepositoryProvider);
    if (!repo.apiConfigured) {
      return const ProfileCatalogLists(
        injuries: [],
        medical: [],
        apiConfigured: false,
      );
    }
    final injuries = await repo.fetchInjuryLabels();
    final medical = await repo.fetchMedicalLabels();
    return ProfileCatalogLists(
      injuries: injuries,
      medical: medical,
      apiConfigured: true,
    );
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(_load);
  }
}
