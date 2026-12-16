import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/bot_prompts.dart';
import 'package:shared_preferences/shared_preferences.dart';

BotPrompts _prompts({bool canAnswer = true}) => BotPrompts(
  intro: 'What shall we roll?',
  canAnswer: canAnswer,
  prompts: const [
    BotPrompt(
      id: '1d6',
      label: 'One die',
      kind: BotPromptKind.button(style: PromptStyle.primary),
    ),
    BotPrompt(
      id: 'help',
      label: 'Help',
      kind: BotPromptKind.button(style: PromptStyle.secondary, url: 'https://example.org/help'),
    ),
    BotPrompt(
      id: 'custom',
      label: 'Other',
      kind: BotPromptKind.input(validator: '[0-9]+d[0-9]+'),
    ),
    BotPrompt(
      id: 'colour',
      label: 'Colour',
      kind: BotPromptKind.select(
        options: [
          PromptOption(id: 'red', label: 'Red'),
          PromptOption(id: 'blue', label: 'Blue'),
        ],
        min: 1,
        max: 2,
      ),
    ),
    BotPrompt(
      id: 'apply',
      label: 'Apply',
      kind: BotPromptKind.form(
        title: 'Your application',
        fields: [
          PromptField(id: 'name', label: 'Name', paragraph: false, required_: true),
          PromptField(id: 'why', label: 'Why', paragraph: true, required_: false),
        ],
      ),
    ),
  ],
);

void main() {
  late List<(String, PromptAnswer)> answers;
  late List<String> opened;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PromptAnswers.instance.reset();
    answers = [];
    opened = [];
  });

  Future<void> show(WidgetTester tester, {bool canAnswer = true, String eventId = r'$ask'}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: BotPromptsView(
            prompts: _prompts(canAnswer: canAnswer),
            eventId: eventId,
            onAnswer: (id, answer) async => answers.add((id, answer)),
            onOpenLink: opened.add,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  ButtonStyleButton buttonOf(WidgetTester tester, String label) => tester.widget<ButtonStyleButton>(
    find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)).first,
  );

  testWidgets('a button answers once, and the rest go quiet, after a restart too', (tester) async {
    await show(tester);
    await tester.tap(find.text('One die'));
    await tester.pump();
    expect(answers, [('1d6', const PromptAnswer.pressed())]);
    expect(find.text('Answered: One die'), findsOneWidget);
    expect(buttonOf(tester, 'Apply').onPressed, isNull);
    // A link still opens.
    await tester.tap(find.text('Help'));
    expect(opened, ['https://example.org/help']);
    expect(answers, hasLength(1), reason: 'a link doesn\'t answer');

    // Shown again later: still answered.
    await tester.pumpWidget(const SizedBox());
    PromptAnswers.instance.reset();
    await show(tester);
    await tester.pump();
    expect(find.text('Answered: One die'), findsOneWidget);
  });

  testWidgets('typed text is checked against what the bot asks before it goes', (tester) async {
    await show(tester);
    await tester.enterText(find.byType(TextField), 'lots');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text("That isn't what the bot asked for"), findsOneWidget);
    expect(answers, isEmpty);
    await tester.enterText(find.byType(TextField), '2d20');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(answers, [('custom', const PromptAnswer.typed(text: '2d20'))]);
  });

  testWidgets('a menu picks as many as it allows', (tester) async {
    await show(tester);
    await tester.tap(find.text('Colour'));
    await tester.pumpAndSettle();
    expect(find.text('Pick 1 to 2'), findsOneWidget);
    await tester.tap(find.text('Blue'));
    await tester.tap(find.text('Red'));
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(answers, [
      ('colour', const PromptAnswer.picked(ids: ['blue', 'red'])),
    ]);
    expect(find.text('Answered: Colour: Red, Blue'), findsOneWidget);
  });

  testWidgets('a form wants what\'s needed, and sends what\'s filled', (tester) async {
    await show(tester);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('Your application'), findsOneWidget);
    await tester.tap(find.text('Send'));
    await tester.pump();
    expect(find.text('Name is needed'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Name *'), 'Sam');
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(answers, [
      (
        'apply',
        const PromptAnswer.filled(
          fields: [PromptFieldValue(id: 'name', value: 'Sam')],
        ),
      ),
    ]);
  });

  testWidgets('prompts meant for someone else are shown, not usable', (tester) async {
    await show(tester, canAnswer: false);
    expect(find.text('For someone else to answer'), findsOneWidget);
    expect(buttonOf(tester, 'One die').onPressed, isNull);
    expect(buttonOf(tester, 'Help').onPressed, isNotNull, reason: 'a link is anyone\'s');
  });
}
