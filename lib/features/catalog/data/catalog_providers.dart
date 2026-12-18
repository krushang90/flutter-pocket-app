import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../equipment/data/home_equipment_catalog.dart';
import '../../plan_setup/data/home_profile_options.dart';
import 'catalog_repository.dart';

final equipmentCatalogProvider =
    AsyncNotifierProvider<EquipmentCatalogNotifier, List<CatalogCategory>>(
  EquipmentCatalogNotifier.new,
);

/// Goals from soft `/catalog/goals` when present; else Nest code constants.
final goalOptionsProvider =
    AsyncNotifierProvider<GoalOptionsNotifier, List<({String value, String label})>>(
  GoalOptionsNotifier.new,
);

class GoalOptionsNotifier
    extends AsyncNotifier<List<({String value, String label})>> {
  @override
  Future<List<({String value, String label})>> build() => _load();

  Future<List<({String value, String label})>> _load() async {
    final repo = ref.read(catalogRepositoryProvider);
    final fromApi = await repo.fetchGoalOptionsSoft();
    if (fromApi.isNotEmpty) return fromApi;
    return homeGoals;
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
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
    state = const AsyncLoading();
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
    try {
      final injuries = await repo.fetchInjuryLabels();
      final medical = await repo.fetchMedicalLabels();
      return ProfileCatalogLists(
        injuries: injuries,
        medical: medical,
        apiConfigured: true,
      );
    } catch (_) {
      return const ProfileCatalogLists(
        injuries: [],
        medical: [],
        apiConfigured: true,
      );
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }
}