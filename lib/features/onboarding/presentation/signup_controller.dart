import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../equipment/data/home_equipment_catalog.dart';
import '../domain/signup_draft.dart';

final signupControllerProvider =
    NotifierProvider<SignupController, SignupDraft>(SignupController.new);

class SignupController extends Notifier<SignupDraft> {
  @override
  SignupDraft build() {
    Future.microtask(_hydrate);
    return SignupDraft();
  }

  Future<void> _hydrate() async {
    state = await SignupDraftStore().load();
  }

  Future<void> _persist() => SignupDraftStore().save(state);

  void _commit(void Function(SignupDraft draft) change) {
    final next = SignupDraft.fromJson(state.toJson());
    change(next);
    final max = next.steps.length - 1;
    if (next.stepIndex > max) next.stepIndex = max;
    if (next.stepIndex < 0) next.stepIndex = 0;
    state = next;
    _persist();
  }

  void toggleId(List<String> Function(SignupDraft d) source, String id) {
    _commit((draft) {
      final list = source(draft);
      if (list.contains(id)) {
        list.remove(id);
      } else {
        list.add(id);
      }
    });
  }

  void set(void Function(SignupDraft draft) change) => _commit(change);

  void applyPlace(String place) {
    _commit((draft) {
      draft.trainPlace = place;
      draft.equipmentIds.clear();
      draft.cardioIds.clear();
      if (place != 'gym') return;
      draft.equipmentIds.addAll(gymUsualEquipmentIds());
      draft.cardioIds.addAll(resolveCatalogSelectionIds(gymUsualCardioIds));
    });
  }

  /// Unticks everything except items locked at a gym. Cardio has its own step.
  void clearEquipment() {
    _commit((draft) {
      final gym = draft.trainPlace == 'gym';
      draft.equipmentIds.removeWhere((id) => !gym || !isGymFixedItemId(id));
    });
  }

  void applyGoal(String goal) {
    _commit((draft) {
      draft.goal = goal;
      if (goal == 'fat_loss') draft.planType = 'full_body';
      draft.sessionMinutes = draft.recommendedMinutes;
    });
  }

  String? goNext() {
    final error = state.validateCurrent();
    if (error != null) return error;
    if (state.stepIndex >= state.steps.length - 1) return null;
    _commit((draft) => draft.stepIndex += 1);
    return null;
  }

  bool get isLast => state.stepIndex >= state.steps.length - 1;

  void goBack() {
    if (state.stepIndex == 0) return;
    _commit((draft) => draft.stepIndex -= 1);
  }
}
