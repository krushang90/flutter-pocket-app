import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/core/widgets/pocket_notice.dart';

void main() {
  testWidgets('empty-field notice drops in from the top', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => showPocketNotice(context, 'Enter your name.'),
                child: const Text('Continue'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final notice = find.text('Enter your name.');
    expect(notice, findsOneWidget);
    expect(tester.getTopLeft(notice).dy, lessThan(160));

    await tester.pump(const Duration(milliseconds: 3400));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Enter your name.'), findsNothing);
  });
}
