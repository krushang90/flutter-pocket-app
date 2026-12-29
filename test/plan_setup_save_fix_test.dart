import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_app/core/network/member_api.dart';
import 'package:pocket_app/features/auth/domain/auth_models.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';

void main() {
  test('empty generate body stays empty so Nest reuses saved settings', () {
    expect(planGenerateRequestBody(null), isEmpty);
    expect(planGenerateRequestBody(const {}), isEmpty);
    expect(
      planGenerateRequestBody({'plan_type': 'upper_body'}),
      {'plan_type': 'upper_body'},
    );
  });

  test('prefs load failure message never looks like default Stay Fit data', () {
    expect(
      memberFacingLoadError(Exception('offline')),
      'Could not load your plan settings. Try again.',
    );
    const ui = Final9PrefsUi(
      prefs: Final9Prefs(),
      loadFailed: true,
      ready: true,
    );
    expect(ui.loadFailed, isTrue);
    expect(ui.prefs.goal, 'Stay Fit');
  });

  test('address join follows signup order and stays within 240 characters', () {
    expect(
      joinAddressLine(
        buildingName: '12 MG Road',
        area: 'Shivajinagar',
        city: 'Pune',
        postalCode: '411005',
        country: 'India',
      ),
      '12 MG Road, Shivajinagar, Pune, 411005, India',
    );
    final long = joinAddressLine(
      buildingName: 'A' * 250,
      city: 'Pune',
    );
    expect(long.length, 240);
  });

  test('address parse splits the backend city line without duplicating it', () {
    final parsed = parseSavedAddress(
      city: '12 MG Road, Shivajinagar, Pune, 411005, India',
    );
    expect(parsed.building, '12 MG Road');
    expect(parsed.area, 'Shivajinagar');
    expect(parsed.city, 'Pune');
    expect(parsed.postalCode, '411005');
    expect(parsed.country, 'India');

    final again = joinAddressLine(
      buildingName: parsed.building,
      area: parsed.area,
      city: parsed.city,
      postalCode: parsed.postalCode,
      country: parsed.country,
    );
    expect(again, '12 MG Road, Shivajinagar, Pune, 411005, India');
  });
}
