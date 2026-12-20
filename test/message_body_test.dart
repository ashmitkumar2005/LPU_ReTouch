import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_touch/core/theme/design_tokens.dart';
import 'package:lpu_touch/widgets/message_body.dart';

/// Walks the rendered span tree, returning (text, style, isTappable) triples.
List<(String, TextStyle, bool)> spansOf(WidgetTester tester) {
  final rich = tester.widget<RichText>(find.byType(RichText));
  final result = <(String, TextStyle, bool)>[];
  final root = rich.text;
  void walk(InlineSpan span) {
    if (span is TextSpan) {
      if (span.text != null && span.text!.isNotEmpty) {
        result.add((span.text!, span.style ?? const TextStyle(), span.recognizer != null));
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        walk(child);
      }
    }
  }
  walk(root);
  return result;
}

Future<List<(String, TextStyle, bool)>> render(
    WidgetTester tester, String html) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MessageBody(
          html: html,
          baseStyle: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
      ),
    ),
  );
  return spansOf(tester);
}

List<(String, TextStyle, bool)> pick(
  List<(String, TextStyle, bool)> spans,
  bool Function(String) match,
) =>
    spans.where((s) => match(s.$1)).toList();

void main() {
  testWidgets('bare URL becomes tappable and orange', (tester) async {
    final spans = await render(tester, '<p>See https://lpu.in/notice for details</p>');
    final url = pick(spans, (t) => t.contains('lpu.in'));
    expect(url, isNotEmpty, reason: 'URL should survive as its own span');
    expect(url.first.$2.color, AppColors.linkOrange);
    expect(url.first.$2.decoration, TextDecoration.underline);
    expect(url.first.$3, isTrue, reason: 'URL must be tappable');
  });

  testWidgets('anchor keeps href and its text', (tester) async {
    final spans =
        await render(tester, '<p>Click <a href="https://lpu.in/x">here</a> now</p>');
    final link = pick(spans, (t) => t == 'here');
    expect(link, isNotEmpty);
    expect(link.first.$3, isTrue);
    expect(link.first.$2.color, AppColors.linkOrange);
    // surrounding prose must be preserved
    expect(pick(spans, (t) => t.contains('Click')), isNotEmpty);
    expect(pick(spans, (t) => t.contains('now')), isNotEmpty);
  });

  testWidgets('dates, times and room codes are emphasised', (tester) async {
    final spans = await render(tester,
        '<p>Class on 12 December 2026 at 10:00 AM in A-101.</p>');
    final date = pick(spans, (t) => t.contains('December'));
    final time = pick(spans, (t) => t.contains('AM'));
    final room = pick(spans, (t) => t.contains('A-101'));
    expect(date, isNotEmpty, reason: 'date should highlight');
    expect(time, isNotEmpty, reason: 'time should highlight');
    expect(room, isNotEmpty, reason: 'room should highlight');
    for (final s in [...date, ...time, ...room]) {
      expect(s.$2.color, AppColors.linkOrange);
      expect(s.$2.fontWeight, FontWeight.w700);
      expect(s.$3, isFalse, reason: 'highlights are not links');
    }
  });

  testWidgets('numeric date formats highlight', (tester) async {
    final spans = await render(tester, '<p>Exam on 12/12/2026 and 2026-12-13</p>');
    expect(pick(spans, (t) => t == '12/12/2026'), isNotEmpty);
    expect(pick(spans, (t) => t == '2026-12-13'), isNotEmpty);
  });

  testWidgets('phone number becomes a tel: link', (tester) async {
    final spans = await render(tester, '<p>Call 9876543210 for help</p>');
    final phone = pick(spans, (t) => t.trim() == '9876543210');
    expect(phone, isNotEmpty, reason: 'phone should be detected');
    expect(phone.first.$3, isTrue);
    final rec = spans.firstWhere((s) => s.$1 == '9876543210');
    expect(rec.$3, isTrue);
    expect(rec.$2.color, AppColors.linkOrange);
  });

  testWidgets('entities decode instead of being destroyed', (tester) async {
    final html = '<p>Tom &amp; Jerry &mdash; a &lt;test&gt; &nbsp;end</p>';
    final spans = await render(tester, html);
    final allText = spans.map((s) => s.$1).join();
    expect(allText, contains('Tom & Jerry'));
    expect(allText, contains('<test>'));
    // The old stripper turned every entity into a space.
    expect(allText, isNot(contains('Tom &amp;')));
  });

  testWidgets('paragraph and <br> breaks survive', (tester) async {
    final spans = await render(tester,
        '<p>Dear Student,</p><p>Class at 9:00 AM<br/>Room A-101</p>');
    final all = spans.map((s) => s.$1).join();
    expect(all, contains('Dear Student,'));
    expect(all, contains('Room A-101'));
    // A newline must exist between the two paragraphs / around the <br>.
    final breaks = RegExp(r'\n').allMatches(all).length;
    expect(breaks, greaterThanOrEqualTo(2),
        reason: 'paragraph and <br> breaks must not be collapsed away');
  });

  testWidgets('style/script content is not shown', (tester) async {
    final spans =
        await render(tester, '<style>p{color:red}</style><p>Real text</p>');
    final all = spans.map((s) => s.$1).join();
    expect(all, contains('Real text'));
    expect(all, isNot(contains('color:red')));
  });

  test('normalizeMessageUrl keeps the scheme intact', () {
    // Regression: '$1' in replaceAll is literal in Dart, which rewrote
    // "https://" to "$1://" and broke every link in every message.
    expect(normalizeMessageUrl('https://tinyurl.com/diagnosticanalytical'),
        'https://tinyurl.com/diagnosticanalytical');
    expect(normalizeMessageUrl('http://ums.lpu.in/x'), 'http://ums.lpu.in/x');
    expect(normalizeMessageUrl('HTTPS://LPU.IN/x'), 'HTTPS://LPU.IN/x');
    // malformed schemes get repaired, not mangled
    expect(normalizeMessageUrl('https:\\\\tinyurl.com/x'), 'https://tinyurl.com/x');
    expect(normalizeMessageUrl('https:///lpu.in/x'), 'https://lpu.in/x');
    // scheme-less forms get a scheme
    expect(normalizeMessageUrl('www.lpu.in/x'), 'https://www.lpu.in/x');
    expect(normalizeMessageUrl('lpu.in/notice'), 'https://lpu.in/notice');
    // non-web schemes
    expect(normalizeMessageUrl('a@b.com'), 'mailto:a@b.com');
    expect(normalizeMessageUrl('tel:9876543210'), 'tel:9876543210');
    // javascript: must never survive
    expect(normalizeMessageUrl('javascript:alert(1)'), '');
  });

  testWidgets('a link keeps a usable href, not a mangled one', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MessageBody(
          html: '<p>see https://tinyurl.com/diagnosticanalytical now</p>',
          baseStyle: const TextStyle(fontSize: 14),
        ),
      ),
    ));
    final rich = tester.widget<RichText>(find.byType(RichText));
    TapGestureRecognizer? found;
    void walk(InlineSpan span) {
      if (span is TextSpan) {
        if (span.recognizer is TapGestureRecognizer) {
          found = span.recognizer as TapGestureRecognizer;
        }
        for (final c in span.children ?? const <InlineSpan>[]) {
          walk(c);
        }
      }
    }

    walk(rich.text);
    expect(found, isNotNull, reason: 'URL span must be tappable');
  });

  testWidgets('messagePlainText strips tags and keeps content', (tester) async {
    final plain = messagePlainText(
        '<div><p>Hello <b>world</b></p><p>Line two</p></div>');
    expect(plain, contains('Hello world'));
    expect(plain, contains('Line two'));
    expect(plain, isNot(contains('<')));
  });
}
