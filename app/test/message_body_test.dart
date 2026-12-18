import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_body.dart';

import 'screenshots/fake_client.dart';

/// A message with [html] as the Markdown renderer gets it, written back out
/// as HTML (without the renderer's line breaks between tags).
String _nodes(String html, {List<md.Node> lead = const []}) =>
    md.renderToHtml(messageDoc(body: '', html: html).withLead(lead)).replaceAll('\n', '');

/// The same for a message with only a plain [body].
String _plain(String body) => md.renderToHtml(messageDoc(body: body).blocks).replaceAll('\n', '');

/// A channel whose one message has [html] for its formatting and a plain
/// [body] that says something else, as a bridge's might.
class _FormattedClient extends FakeClient {
  _FormattedClient(this.body, this.html, {this.emote = false});

  final String body;
  final String? html;
  final bool emote;

  @override
  Future<RoomTimeline> openTimeline({required String roomId, required TimelineKind kind, String? thread}) async =>
      FakeTimeline([
        TimelineEntry.event(
          EventEntry(
            id: const ItemId.event(r'$formatted'),
            sender: '@kai:example.org',
            senderName: 'Kai',
            timestampMs: BigInt.from(DateTime.now().millisecondsSinceEpoch),
            isOwn: false,
            viewOnce: false,
            editable: false,
            canReply: true,
            highlighted: false,
            content: EntryContent.text(
              body: body,
              html: html,
              emote: emote,
              notice: false,
              edited: false,
              emojiOnly: false,
            ),
            reactions: const [],
            sendState: const SendState.sent(),
            readBy: const [],
            playing: const [],
          ),
        ),
      ]);
}

Future<void> _open(WidgetTester tester, FakeClient client) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: HomeScreen(
        client: client,
        media: FixtureMedia(),
        onSessionChanged: () {},
        onLogout: () {},
        initialServer: '!haven',
        initialRoom: '!miscord',
      ),
    ),
  );
  await _settle(tester);
}

// Not pumpAndSettle: the typing dots in an open channel never stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// The message text's editable (it's selectable on desktop) holding [text].
EditableTextState _editable(WidgetTester tester, String text) => tester.state<EditableTextState>(
  find.byWidgetPredicate((w) => w is EditableText && w.controller.text.contains(text)).first,
);

/// The style [text] is drawn in, from the spans of the message holding it.
TextStyle? _styleOf(WidgetTester tester, String text) {
  TextStyle? found;
  void visit(InlineSpan span, TextStyle? inherited) {
    if (span is! TextSpan) return;
    final style = inherited?.merge(span.style) ?? span.style;
    if (span.text == text) found = style;
    for (final child in span.children ?? const <InlineSpan>[]) {
      visit(child, style);
    }
  }

  final editable = _editable(tester, text);
  visit(
    editable.widget.controller.buildTextSpan(context: editable.context, withComposing: false),
    editable.widget.style,
  );
  return found;
}

void main() {
  test('formatting comes through as Markdown would have made it', () {
    expect(
      _nodes('<h2>Plan</h2><p>Do <b>this</b>, <i>then</i> <del>that</del><br/>and <code>x()</code></p>'),
      '<h2>Plan</h2><p>Do <strong>this</strong>, <em>then</em> <del>that</del><br />and <code>x()</code></p>',
    );
    expect(
      _nodes('<pre><code class="language-rust">fn main() {}\n</code></pre>'),
      '<pre><code class="language-rust">fn main() {}</code></pre>',
    );
    expect(
      _nodes('<blockquote>\n<p>quoted</p>\n</blockquote>\n<p>reply</p>'),
      '<blockquote><p>quoted</p></blockquote><p>reply</p>',
    );
  });

  test('HTML layout spaces go, the spaces between words stay', () {
    expect(_nodes('  one<br />\n  two  '), '<p>one<br />two</p>');
    expect(_nodes('<b>bold</b> <i>then</i>'), '<p><strong>bold</strong> <em>then</em></p>');
  });

  test('nested lists keep their items\' text inline', () {
    expect(
      _nodes('<ul><li>one<ul><li>inner</li></ul></li><li>two</li></ul><ol start="3"><li>three</li></ol>'),
      '<ul><li>one<ul><li>inner</li></ul></li><li>two</li></ul><ol start="3"><li>three</li></ol>',
    );
  });

  test('ragged tables are filled out, with a head only when the HTML has one', () {
    expect(
      _nodes('<table><tr><th>A</th><th>B</th></tr><tr><td>1</td></tr></table>'),
      '<table><thead><tr><th>A</th><th>B</th></tr></thead><tbody><tr><td>1</td><td></td></tr></tbody></table>',
    );
    expect(
      _nodes('<table><tbody><tr><td>1</td><td>2</td></tr></tbody></table>'),
      '<table><tbody><tr><td>1</td><td>2</td></tr></tbody></table>',
    );
  });

  test('links: people and rooms are mentions, URLs in the text are links', () {
    expect(
      _nodes('<a href="https://matrix.to/#/@mira:example.org">Mira</a> see https://example.org and @room'),
      '<p><mention target="@mira:example.org">Mira</mention> see '
      '<a href="https://example.org">https://example.org</a> and <mention target="@room">@room</mention></p>',
    );
    expect(
      _nodes('<a href="https://example.org/docs">the docs</a>'),
      '<p><a href="https://example.org/docs">the docs</a></p>',
    );
    expect(
      _nodes('<img data-mx-emoticon src="mxc://example.org/blob" alt=":blob:">'),
      '<p><emote src="mxc://example.org/blob" alt=":blob:">:blob:</emote></p>',
    );
  });

  test('what Markdown can\'t say gets elements of its own', () {
    expect(
      _nodes(
        '<u>under</u> <font color="#f00">red</font> <span data-mx-bg-color="#00ff00">green</span> '
        'x<sup>2</sup> H<sub>2</sub>O <span data-mx-spoiler>secret</span>',
      ),
      '<p><u>under</u> <color fg="ff0000">red</color> <color bg="00ff00">green</color> '
      'x<sup>2</sup> H<sub>2</sub>O <spoiler reason="">secret</spoiler></p>',
    );
    // Not colours: left as plain text.
    expect(_nodes('<font color="red">red</font>'), '<p>red</p>');
  });

  test('scripts and reply fallbacks are dropped; an emote starts with its sender', () {
    expect(_nodes('<mx-reply><blockquote>old</blockquote></mx-reply>new<script>x</script>'), '<p>new</p>');
    expect(
      _nodes('<b>waves</b>', lead: [md.Element.text('em', 'Kai'), md.Text(' ')]),
      '<p><em>Kai</em> <strong>waves</strong></p>',
    );
  });

  test('a plain body is read as Markdown, with its lines kept and no HTML of its own', () {
    expect(
      _plain('**bold** and ~~gone~~\nnext line'),
      '<p><strong>bold</strong> and <del>gone</del><br />next line</p>',
    );
    final tagged = messageDoc(body: 'I <b>love</b> x < y').blocks.single as md.Element;
    expect(tagged.children!.every((n) => n is md.Text), isTrue);
    expect(tagged.textContent, 'I <b>love</b> x < y');
    expect(messageDoc(body: '```\na\nb\n```').blocks.single.textContent, 'a\nb');
    expect(
      _plain('it was ||the butler||, @room'),
      '<p>it was <spoiler reason="">the butler</spoiler>, <mention target="@room">@room</mention></p>',
    );
    expect(_plain('a || b'), '<p>a || b</p>');
  });

  test('links in a plain body: every scheme, not in code nor in Markdown links', () {
    expect(_plain('mail a@b.org or geo:1,2'), contains('<a href="mailto:a@b.org">a@b.org</a>'));
    expect(_plain('mail a@b.org or geo:1,2'), contains('<a href="geo:1,2">geo:1,2</a>'));
    expect(_plain('`https://code.example`'), isNot(contains('<a')));
    expect(_plain('[docs](https://docs.example/a_b_c)'), '<p><a href="https://docs.example/a_b_c">docs</a></p>');
    expect(_plain('https://example.org/a_b_c_'), contains('href="https://example.org/a_b_c"'));
    expect(_plain('@me@room.example and @roomba and #@room:example.org'), isNot(contains('<mention')));
  });

  test('what the tile needs to know: only custom emoji, and where links go', () {
    const cat = '<img data-mx-emoticon src="mxc://x/cat" alt=":cat:">';
    expect(messageDoc(body: ':cat: :cat: 🎉', html: '$cat $cat 🎉').onlyEmotes, isTrue);
    expect(messageDoc(body: 'ship it :cat:', html: 'ship it $cat').onlyEmotes, isFalse);
    expect(messageDoc(body: '🎉').onlyEmotes, isFalse, reason: 'plain emoji are the SDK\'s call');
    expect(
      messageDoc(
        body: 'Mira, read the docs and this message',
        html:
            '<a href="matrix:u/mira:example.org">Mira</a>, read <a href=\'https://docs.example/x?a=1&amp;b=2\'>the docs</a> '
            'and <a href="https://matrix.to/#/!r:example.org/%24ev">this message</a>',
      ).links,
      ['https://docs.example/x?a=1&b=2', 'https://matrix.to/#/!r:example.org/%24ev'],
      reason: 'links to messages stay links; to people and rooms, they\'re mentions',
    );
  });

  test('an edit starts from the message as it would have been typed', () {
    final edit = editableText(
      body: 'ask Mira in #dev & co about [Spoiler]',
      html:
          'ask <a href="https://matrix.to/#/@mira:example.org">Mira</a> in '
          '<a href="https://matrix.to/#/%23dev%3Aexample.org?via=x">#dev &amp; co</a> about '
          '<span data-mx-spoiler><strong>the end</strong></span>, see <a href="https://example.org">site</a> '
          'or https://example.org/raw, <u>under</u> <del>gone</del> <code>x()</code> '
          '<img data-mx-emoticon src="mxc://x/cat" alt=":cat:"> @room',
    );
    expect(
      edit.text,
      'ask @Mira in #dev & co about ||**the end**||, see [site](https://example.org) '
      'or https://example.org/raw, __under__ ~~gone~~ `x()` :cat: @room',
    );
    expect(edit.mentions, {
      '@Mira': 'https://matrix.to/#/@mira:example.org',
      '#dev & co': 'https://matrix.to/#/%23dev:example.org',
    });
  });

  test('formulas Element sends come through as math, inline or on their own, and edit back as typed', () {
    const html =
        'so <span data-mx-maths="e^{i\\pi}"><code>e^{i\\pi}</code></span>, and'
        '<div data-mx-maths="\\frac{a}{b}"><code>\\frac{a}{b}</code></div>';
    final doc = messageDoc(body: '', html: html);
    final maths = <md.Element>[];
    void walk(md.Node n) {
      if (n is! md.Element) return;
      if (n.tag == 'math') maths.add(n);
      n.children?.forEach(walk);
    }

    doc.blocks.forEach(walk);
    expect(
      [for (final m in maths) (m.attributes['tex'], m.attributes['display'])],
      [('e^{i\\pi}', 'false'), ('\\frac{a}{b}', 'true')],
    );
    expect(editableText(body: '', html: html).text, 'so \$e^{i\\pi}\$, and\n\n\$\$\\frac{a}{b}\$\$');
    // Dollars that only look like a formula are kept as typed.
    expect(editableText(body: 'from \$5 to \$6').text, 'from \$5 to \$6');
    // And text that would, isn't.
    expect(editableText(body: r'costs $x$ each').text, r'costs \$x\$ each');
  });

  testWidgets('a formula is drawn, and TeX that can\'t be read shows as code', (tester) async {
    await _open(
      tester,
      _FormattedClient(
        'x^2 and bad',
        'area <span data-mx-maths="\\pi r^2"><code>\\pi r^2</code></span>, '
            'broken <span data-mx-maths="\\frac{"><code>\\frac{</code></span>',
      ),
    );
    expect(find.byKey(const ValueKey('math:\\pi r^2')), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is Semantics && w.properties.label == '\\pi r^2'),
      findsOneWidget,
      reason: 'screen readers read the TeX',
    );
    expect(find.text('\\frac{'), findsOneWidget, reason: 'the TeX itself, as code');
  });

  test('a role mention edits as it was picked', () {
    final edit = editableText(
      body: 'ping @Moderators',
      html: 'ping <span data-miscord-role="!mods" data-mx-color="#3ba55d">@Moderators</span>',
    );
    expect(edit.text, 'ping @Moderators');
    expect(edit.mentions, {'@Moderators': 'miscord-role:!mods'});
  });

  test('an edit keeps blocks, and text that only looks like Markdown', () {
    expect(
      editableText(
        body: '',
        html:
            '<h2>Plan</h2><blockquote><p>quoted</p></blockquote><ol start="3"><li>three<ul><li>inner</li></ul></li>'
            '<li>four</li></ol><pre><code class="language-rust">fn main() {}\n</code></pre><p>one<br>two</p>',
      ).text,
      '## Plan\n\n> quoted\n\n3. three\n   - inner\n4. four\n\n```rust\nfn main() {}\n```\n\none\ntwo',
    );
    expect(
      editableText(body: '', html: r'*not bold* snake_case_name C:\path').text,
      r'\*not bold\* snake_case_name C:\path',
    );
    expect(editableText(body: 'plain\nlines').text, 'plain\nlines');
  });

  testWidgets('a message is drawn from its HTML, not its plain body', (tester) async {
    await _open(tester, _FormattedClient('Release notes: bold move', '<h1>Release notes</h1><p><u>bold</u> move</p>'));
    expect(find.text('Release notes: bold move'), findsNothing);
    expect(_styleOf(tester, 'Release notes')?.fontSize, 24);
    expect(_styleOf(tester, 'bold')?.decoration, TextDecoration.underline);
  });

  testWidgets('an emote is italic throughout, not only its sender\'s name', (tester) async {
    await _open(tester, _FormattedClient('shakes his head', null, emote: true));
    // Name and words alike, so drawn as one.
    expect(_styleOf(tester, 'Kai shakes his head')?.fontStyle, FontStyle.italic);
  });

  testWidgets('a spoiler is hidden until tapped', (tester) async {
    await _open(tester, _FormattedClient('It was the butler', 'It was <span data-mx-spoiler>the butler</span>'));
    final hidden = _styleOf(tester, 'the butler')!;
    expect(hidden.color, hidden.backgroundColor);

    final state = _editable(tester, 'the butler');
    final start = state.textEditingValue.text.indexOf('the butler');
    final boxes = state.renderEditable.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + 'the butler'.length),
    );
    await tester.tapAt(state.renderEditable.localToGlobal(boxes.first.toRect().center));
    await _settle(tester);
    final shown = _styleOf(tester, 'the butler')!;
    expect(shown.color, isNot(shown.backgroundColor));
  });
}
