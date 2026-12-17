import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pocket_app/app/app.dart';

void main() {
  testWidgets('Pocket app boots to splash', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: PocketApp()));
    await tester.pump();
    expect(find.textContaining('Pocket'), findsNothing);
    // Splash shows logo asset; ensure no crash.
    expect(find.byType(PocketApp), findsOneWidget);
  });
}
