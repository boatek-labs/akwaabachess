import 'package:flutter_test/flutter_test.dart';
import 'package:akwaaba_chess/main.dart';

void main() {
  testWidgets('Akwaaba Chess app renders its title and game controls', (tester) async {
    await tester.pumpWidget(const AkwaabaChessApp());
    expect(find.text('AKWAABA'), findsOneWidget);
    expect(find.text('CHESS'), findsOneWidget);
    expect(find.text('New game'), findsOneWidget);
  });
}
