import 'package:flutter_riverpod/flutter_riverpod.dart';

class EquipmentDraft {
  const EquipmentDraft({
    this.place,
    this.selectedIds = const [],
    this.useSavedList = false,
    this.dirty = false,
  });

  final String? place;
  final List<String> selectedIds;
  final bool useSavedList;
  final bool dirty;

  EquipmentDraft copyWith({
    String? place,
    List<String>? selectedIds,
    bool? useSavedList,
    bool? dirty,
  }) {
    return EquipmentDraft(
      place: place ?? this.place,
      selectedIds: selectedIds ?? this.selectedIds,
      useSavedList: useSavedList ?? this.useSavedList,
      dirty: dirty ?? this.dirty,
    );
  }
}

class EquipmentDraftController extends Notifier<EquipmentDraft> {
  @override
  EquipmentDraft build() => const EquipmentDraft();

  void setDraft({
    required String place,
    required List<String> selectedIds,
    required bool useSavedList,
  }) {
    state = EquipmentDraft(
      place: place,
      selectedIds: selectedIds,
      useSavedList: useSavedList,
      dirty: true,
    );
  }

  void setSelected(List<String> selectedIds) {
    state = state.copyWith(selectedIds: selectedIds, dirty: true);
  }

  void clear() {
    state = const EquipmentDraft();
  }
}

final equipmentDraftProvider =
    NotifierProvider<EquipmentDraftController, EquipmentDraft>(
  EquipmentDraftController.new,
);

String trainingPlaceLabel(String place) {
  return switch (place) {
    'home' => 'Home with equipment',
    'none' => 'No equipment',
    _ => 'At a Gym',
  };
}

String normalizeTrainingPlace(String? raw) {
  final place = (raw ?? '').trim();
  if (place == 'home' || place == 'none' || place == 'gym') return place;
  return 'gym';
}
