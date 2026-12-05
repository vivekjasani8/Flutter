import 'package:flutter_test/flutter_test.dart';

import 'package:bead_bloom/main.dart';

void main() {
  testWidgets('app shell shows the game name', (tester) async {
    await tester.pumpWidget(const BeadBloomApp());
    expect(find.text('Bead Bloom'), findsOneWidget);
  });
}
