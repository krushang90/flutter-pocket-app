import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_app/features/workout/domain/favourite_rules.dart';

void main() {
  test('Push-ups are an Equipment favourite for Chest', () {
    const exercise = {
      'name': 'Push-ups',
      'muscle': 'Chest',
      'sets': 3,
      'reps': '12',
    };

    expect(favouriteType(exercise), 'Equipment');
    expect(favouriteMuscle(exercise), 'Chest');
    expect(favouriteAllowed(exercise), isTrue);
  });

  test('cardio cannot be favourited and the cap line matches Rule 21', () {
    expect(
      favouriteAllowed({'name': 'Treadmill', 'category': 'cardio'}),
      isFalse,
    );
    expect(
      favouriteCapMessage('Chest', 'Equipment'),
      'You already have 3 favourites for Chest (Equipment). Replace one?',
    );
  });

  test('the list cap counts only the same sub-muscle and type', () {
    final details = {
      'Push-ups': const FavouriteSlot(
        name: 'Push-ups',
        muscle: 'Chest',
        type: 'Equipment',
      ),
      'Chest Fly': const FavouriteSlot(
        name: 'Chest Fly',
        muscle: 'Chest',
        type: 'Equipment',
      ),
      'Cable Crossover': const FavouriteSlot(
        name: 'Cable Crossover',
        muscle: 'Chest',
        type: 'Equipment',
      ),
      'Plank': const FavouriteSlot(
        name: 'Plank',
        muscle: 'Abs',
        type: 'Core',
      ),
    };

    final chest = favouritesInGroup(
      details.keys.toList(),
      details,
      'Chest',
      'Equipment',
    );
    expect(chest, hasLength(3));
    expect(
      favouritesInGroup(details.keys.toList(), details, 'Abs', 'Core'),
      hasLength(1),
    );
  });
}
