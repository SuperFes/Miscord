import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/moved_banner.dart';

void main() {
  Future<List<String>> open(WidgetTester tester, {required bool joined}) async {
    final went = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: MovedBanner(what: 'channel', joined: joined, go: () async => went.add('go')),
        ),
      ),
    );
    return went;
  }

  testWidgets('a moved channel offers its new version to join', (tester) async {
    final went = await open(tester, joined: false);
    expect(find.textContaining('This channel moved to a new version', findRichText: true), findsOneWidget);
    await tester.tap(find.text('Join the new version'));
    await tester.pump();
    expect(went, ['go']);
  });

  testWidgets('once joined, it goes there', (tester) async {
    final went = await open(tester, joined: true);
    await tester.tap(find.text('Go there'));
    await tester.pump();
    expect(went, ['go']);
  });
}
