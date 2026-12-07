import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/auth.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/link_device_dialog.dart';

class _Link implements PendingLink {
  final steps = StreamController<LinkStep>();
  final codes = <int>[];
  var cancelled = false;

  @override
  Stream<LinkStep> run() => steps.stream;

  @override
  Future<void> sendCheckCode({required int code}) async => codes.add(code);

  @override
  void cancel() => cancelled = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<(_Link, List<String>, List<bool?>)> open(WidgetTester tester) async {
    final link = _Link();
    final opened = <String>[];
    final results = <bool?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await showDialog<bool>(
                context: context,
                builder: (_) => LinkDeviceDialog(start: () => link, openPage: (url) async => opened.add(url)),
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    return (link, opened, results);
  }

  testWidgets('shows the code, takes the check code, opens the approval page, and closes when linked', (tester) async {
    final (link, opened, results) = await open(tester);
    link.steps.add(LinkStep.show_(modules: List.filled(21 * 21, true), width: 21));
    await tester.pump();
    expect(find.textContaining('scan this'), findsOneWidget);

    link.steps.add(const LinkStep.enterCheckCode());
    await tester.pump();
    await tester.enterText(find.byType(TextField), '42');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(link.codes, [42]);

    link.steps.add(const LinkStep.approve(url: 'https://auth.example.org/link?code=1'));
    await tester.pump();
    expect(opened, ['https://auth.example.org/link?code=1']);
    expect(find.textContaining('Approve the new device'), findsOneWidget);

    link.steps.add(const LinkStep.done());
    await tester.pumpAndSettle();
    expect(results, [true]);
    expect(find.byType(LinkDeviceDialog), findsNothing);
  });

  testWidgets('cancelled, it stops', (tester) async {
    final (link, _, results) = await open(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(link.cancelled, isTrue);
    expect(results, [false]);
  });

  testWidgets('an error says so', (tester) async {
    final (link, _, _) = await open(tester);
    link.steps.addError('no rendezvous here');
    await tester.pump();
    expect(find.text('Couldn\'t link it: No rendezvous here.'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
  });
}
