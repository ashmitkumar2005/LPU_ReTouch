import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/design_tokens.dart';

// ════════════════════════════════════════════════════════════════════════════
//  MESSAGE BODY — HTML → styled, tappable text
//
//  UMS message bodies are HTML. The official app (a Capacitor web app) wrote
//  them straight into the DOM and then ran a linkify pass over the plain text,
//  tagging:
//     URLs        → <a class="clickable-link">    (orange + underline)
//     dates       → <span class="highlight-date"> (orange + semibold)
//     times       → <span class="highlight-time">
//     room codes  → <span class="highlight-room">
//     phone nums  → <a href="tel:.." class="highlight-phone">
//
//  All of them use #f5821f. This file reproduces that behaviour with Flutter
//  TextSpans so links are tappable and those tokens are emphasised.
// ════════════════════════════════════════════════════════════════════════════

/// Month names, matching the official app's `getMonthRegex()`.
const String _month =
    r'(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|'
    r'Jul(?:y)?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?|'
    r'Dec(?:ember)?)';

/// Ported from the official app's `formatPlainText()`. Group order matters:
/// 1 = URL, 2 = date, 3 = time, 4 = room, 5 = phone.
const String _urlPart = r'(?:https?:\/\/[^\s<>"]+|www\.[^\s<>"]+)';

const String _datePart = r'\b\d{1,2}(?:st|nd|rd|th)?\s*(?:to|\u2013|\u2014)\s*'
    r'\d{1,2}(?:st|nd|rd|th)?\s+' +
    _month +
    r'(?:\s*,?\s*\d{4})?\b' +
    r'|\b\d{1,2}(?:st|nd|rd|th)?\s*-\s*\d{1,2}(?:st|nd|rd|th)?\s+' +
    _month +
    r'(?:\s*,?\s*\d{4})?\b' +
    r'|\b\d{1,2}(?:st|nd|rd|th)?\s+' +
    _month +
    r'(?:\s*,?\s*\d{4})?\b' +
    r'|\b' +
    _month +
    r'\s+\d{1,2}(?:st|nd|rd|th)?(?:\s*,?\s*\d{4})?\b' +
    r'|\b' +
    _month +
    r'\s+\d{4}\b' +
    r'|\b\d{1,2}\/\d{1,2}\/\d{2,4}\b' +
    r'|\b\d{1,2}\.\d{1,2}\.\d{2,4}\b' +
    r'|\b\d{1,2}-\d{1,2}-\d{4}\b' +
    r'|\b\d{4}[\/.-]\d{1,2}[\/.-]\d{1,2}\b';

const String _timePart =
    r'\b(?:0?[1-9]|1[0-2])(?::[0-5]\d)?\s*(?:AM|PM)\s*(?:to|-|\u2013|\u2014)\s*'
    r'(?:0?[1-9]|1[0-2])(?::[0-5]\d)?\s*(?:AM|PM)\b'
    r'|\b(?:0?[1-9]|1[0-2])(?::[0-5]\d)?\s*(?:to|\u2013|\u2014)\s*'
    r'(?:0?[1-9]|1[0-2])(?::[0-5]\d)?\s*(?:AM|PM)\b'
    r'|\b(?:0?[1-9]|1[0-2])(?::[0-5]\d)?\s*(?:AM|PM)\b';

const String _roomPart = r'\b\d{1,3}\s*-\s*\d{2,4}[A-Za-z]?\b'
    r'|\b[A-Za-z]\s*-\s*\d{2,4}[A-Za-z]?\b';

const String _phonePart = r'\+?(?:\d[\s().-]?){8,14}\d';

final RegExp _tokenRegex = RegExp(
  '($_urlPart)|($_datePart)|($_timePart)|($_roomPart)|($_phonePart)',
  caseSensitive: false,
);

/// Tags we understand. Anything else is dropped but its text is kept.
const Set<String> _boldTags = {'b', 'strong'};
const Set<String> _italicTags = {'i', 'em'};
const Set<String> _underlineTags = {'u', 'ins'};
const Set<String> _blockTags = {'p', 'div', 'li', 'tr', 'ul', 'ol', 'table'};

/// A single run of styled text.
class _Seg {
  final String text;
  final bool bold;
  final bool italic;
  final bool underline;
  final String? href; // non-null → tappable
  final Color? color;

  const _Seg(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.href,
    this.color,
  });
}

/// Converts message HTML into styled/segmented runs.
///
/// Pure function (no Flutter deps) so the parsing rules stay easy to reason
/// about and test.
List<_Seg> _buildSegments(String raw) {
  final out = <_Seg>[];
  if (raw.trim().isEmpty) return out;

  // ---- 1. Walk tags, tracking inline styles -------------------------------
  //
  // NOTE: do NOT use String.split(RegExp(r'(<[^>]+>)')) here — unlike
  // JavaScript, Dart's split discards capture groups, so the tags vanish and
  // every message collapses into a single unstyled blob (and <br>/<p> breaks
  // are lost). Walk the matches instead.
  final styleStack = <String>[];
  String? href;
  var skipDepth = 0; // inside <style>/<script>/<head>
  final buffer = StringBuffer();

  void flush() {
    if (buffer.isEmpty) return;
    final text = _decodeEntities(buffer.toString());
    buffer.clear();
    if (text.isEmpty) return;
    _emitLinkified(
      out,
      text,
      bold: styleStack.any(_boldTags.contains),
      italic: styleStack.any(_italicTags.contains),
      underline: href != null || styleStack.any(_underlineTags.contains),
      href: href,
    );
  }

  void handleTag(String part) {
    final m = RegExp(r'^<\s*/?\s*([a-zA-Z0-9]+)').firstMatch(part);
    final tag = (m?.group(1) ?? '').toLowerCase();
    final isClosing = RegExp(r'^<\s*/').hasMatch(part);

    // Inside <style>/<script>/<head> nothing should reach the reader.
    if (tag == 'style' || tag == 'script' || tag == 'head') {
      skipDepth = isClosing ? (skipDepth - 1).clamp(0, 99) : skipDepth + 1;
      return;
    }
    if (skipDepth > 0) return;

    if (tag == 'br') {
      flush();
      out.add(const _Seg('\n'));
      return;
    }
    if (_blockTags.contains(tag)) {
      flush();
      if (isClosing) out.add(const _Seg('\n'));
      return;
    }
    if (tag == 'a') {
      flush();
      if (isClosing) {
        href = null;
      } else {
        final h = RegExp(r'''href\s*=\s*["']([^"']*)["']''', caseSensitive: false)
            .firstMatch(part);
        href = normalizeMessageUrl(h?.group(1));
      }
      return;
    }
    if (_boldTags.contains(tag) ||
        _italicTags.contains(tag) ||
        _underlineTags.contains(tag)) {
      flush();
      if (isClosing) {
        styleStack.remove(tag);
      } else {
        styleStack.add(tag);
      }
      return;
    }
    // Unknown tag (span, font, img, ...): dropped, its text is kept.
  }

  final tagPattern = RegExp(r'<[^>]+>');
  var cursor = 0;
  for (final m in tagPattern.allMatches(raw)) {
    if (m.start > cursor && skipDepth == 0) {
      buffer.write(raw.substring(cursor, m.start));
    }
    handleTag(m.group(0)!);
    cursor = m.end;
  }
  if (cursor < raw.length && skipDepth == 0) {
    buffer.write(raw.substring(cursor));
  }
  flush();

  // ---- 2. Tidy up: collapse repeated blank lines --------------------------
  final tidied = <_Seg>[];
  for (final seg in out) {
    if (seg.text == '\n' && (tidied.isEmpty || tidied.last.text.endsWith('\n'))) {
      continue;
    }
    tidied.add(seg);
  }
  while (tidied.isNotEmpty && tidied.last.text == '\n') {
    tidied.removeLast();
  }
  return tidied;
}

/// Splits plain text into normal runs plus URL / date / time / room / phone
/// runs — the official app's `formatPlainText()` behaviour.
void _emitLinkified(
  List<_Seg> out,
  String text, {
  required bool bold,
  required bool italic,
  required bool underline,
  String? href,
}) {
  // Inside an explicit <a href>, keep the whole run as one tappable segment.
  if (href != null && href.isNotEmpty) {
    out.add(_Seg(
      text,
      bold: bold,
      italic: italic,
      underline: true,
      href: href,
      color: AppColors.linkOrange,
    ));
    return;
  }

  var last = 0;
  for (final m in _tokenRegex.allMatches(text)) {
    if (m.start > last) {
      out.add(_Seg(
        text.substring(last, m.start),
        bold: bold,
        italic: italic,
        underline: underline,
      ));
    }

    var value = m.group(0)!;
    var lead = '';
    var tail = '';

    if (m.group(1) != null) {
      // URL — peel punctuation that isn't part of the link.
      while (value.isNotEmpty && RegExp(r'''^[([<"'`]''').hasMatch(value)) {
        lead += value[0];
        value = value.substring(1);
      }
      while (value.isNotEmpty &&
          RegExp(r'''[\])>"'`.,;!?]''').hasMatch(value[value.length - 1])) {
        tail = value[value.length - 1] + tail;
        value = value.substring(0, value.length - 1);
      }
      if (lead.isNotEmpty) {
        out.add(_Seg(lead, bold: bold, italic: italic, underline: underline));
      }
      if (value.isNotEmpty) {
        out.add(_Seg(
          value,
          bold: bold,
          italic: italic,
          underline: true,
          href: normalizeMessageUrl(value),
          color: AppColors.linkOrange,
        ));
      }
      if (tail.isNotEmpty) {
        out.add(_Seg(tail, bold: bold, italic: italic, underline: underline));
      }
      last = m.end;
      continue;
    }

    if (m.group(5) != null) {
      final digits = value.replaceAll(RegExp(r'\D'), '');
      if (digits.length >= 9 && digits.length <= 15) {
        final trimmed = value.trim();
        final tel = trimmed.startsWith('+') ? 'tel:+$digits' : 'tel:$digits';
        out.add(_Seg(
          value,
          bold: true,
          underline: true,
          href: tel,
          color: AppColors.linkOrange,
        ));
        last = m.end;
        continue;
      }
      out.add(_Seg(value, bold: bold, italic: italic, underline: underline));
      last = m.end;
      continue;
    }

    // date (2) / time (3) / room (4) → emphasised orange, no background.
    if (m.group(2) != null || m.group(3) != null || m.group(4) != null) {
      out.add(_Seg(
        value,
        bold: true,
        italic: italic,
        underline: underline,
        color: AppColors.linkOrange,
      ));
      last = m.end;
      continue;
    }

    out.add(_Seg(value, bold: bold, italic: italic, underline: underline));
    last = m.end;
  }

  if (last < text.length) {
    out.add(_Seg(
      text.substring(last),
      bold: bold,
      italic: italic,
      underline: underline,
    ));
  }
}

/// Ported from the official app's `cleanAndFixUrl()`.
///
/// Public so the URL-sanitising rules can be unit tested directly — a bug in
/// here silently breaks every link in every message.
String normalizeMessageUrl(String? input) {
  if (input == null) return '';
  var s = input.trim();
  s = s
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'&#x2F;', caseSensitive: false), '/')
      .replaceAll('&quot;', '')
      .replaceAll('&lt;', '')
      .replaceAll('&gt;', '');
  s = s.replaceAll(RegExp(r'[\r\n\t]'), '');
  s = s.replaceAll(RegExp(r'''^[([<"'`\s]+'''), '');
  s = s.replaceAll(RegExp(r'''[\])>"'`.,;!?\s]+$'''), '');
  // NOTE: Dart's String.replaceAll treats the replacement LITERALLY — '$1' is
  // not a group reference there (only replaceAllMapped substitutes). Using '$1'
  // here rewrote every URL's scheme to the literal text '$1', which made every
  // link unparseable and therefore unopenable.
  s = s.replaceAllMapped(
      RegExp(r'^(https?):\\+[\\]*', caseSensitive: false),
      (m) => '${m.group(1)}://');
  s = s.replaceAllMapped(RegExp(r'^(https?):\/+(?!\/)', caseSensitive: false),
      (m) => '${m.group(1)}://');
  s = s.replaceAllMapped(RegExp(r'^(https?):\/{3,}', caseSensitive: false),
      (m) => '${m.group(1)}://');

  if (s.isEmpty) return '';
  if (s.toLowerCase().startsWith('javascript:')) return '';
  if (RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(s)) {
    return s.toLowerCase().startsWith('mailto:') ? s : 'mailto:$s';
  }
  if (s.toLowerCase().startsWith('tel:')) {
    final digits = s.replaceAll(RegExp(r'\D'), '');
    return s.startsWith('+') ? 'tel:+$digits' : 'tel:$digits';
  }
  if (s.startsWith('www.')) return 'https://$s';
  if (RegExp(r'^[a-zA-Z0-9-]+\.[a-zA-Z]{2,}').hasMatch(s) &&
      !s.toLowerCase().startsWith('http')) {
    return 'https://$s';
  }
  return s;
}

/// Minimal HTML entity decoding. Note the previous implementation replaced
/// *every* `&…;` with a space, which silently destroyed URLs inside links.
String _decodeEntities(String input) {
  var s = input
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&#x27;', "'")
      .replaceAll(RegExp(r'&#x2F;', caseSensitive: false), '/')
      .replaceAll('&#47;', '/');
  s = s.replaceAllMapped(
      RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)));
  s = s.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'),
      (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)));
  return s;
}

/// Plain-text version of a message body (for previews and search).
String messagePlainText(String raw) {
  final buf = StringBuffer();
  for (final seg in _buildSegments(raw)) {
    buf.write(seg.text);
  }
  return buf.toString().replaceAll(RegExp(r'[ \t]{2,}'), ' ').trim();
}

/// Renders a message body with tappable links and orange emphasis on dates,
/// times, room codes and phone numbers.
class MessageBody extends StatefulWidget {
  final String html;
  final TextStyle baseStyle;
  final int? maxLines;

  const MessageBody({
    super.key,
    required this.html,
    required this.baseStyle,
    this.maxLines,
  });

  @override
  State<MessageBody> createState() => _MessageBodyState();
}

class _MessageBodyState extends State<MessageBody> {
  final List<TapGestureRecognizer> _recognizers = [];
  List<TextSpan> _spans = const [];

  @override
  void initState() {
    super.initState();
    _rebuildSpans();
  }

  @override
  void didUpdateWidget(MessageBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html ||
        oldWidget.baseStyle != widget.baseStyle) {
      _rebuildSpans();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  /// Builds the span list once per content change.
  ///
  /// Deliberately NOT done inside build(): disposing recognizers there tears
  /// down the recognizers still attached to the spans being painted, which
  /// silently makes links stop responding.
  void _rebuildSpans() {
    _disposeRecognizers();
    final spans = <TextSpan>[];

    for (final seg in _buildSegments(widget.html)) {
      var style = widget.baseStyle;
      if (seg.bold) style = style.copyWith(fontWeight: FontWeight.w700);
      if (seg.italic) style = style.copyWith(fontStyle: FontStyle.italic);
      if (seg.underline) {
        style = style.copyWith(decoration: TextDecoration.underline);
      }
      if (seg.color != null) style = style.copyWith(color: seg.color);

      TapGestureRecognizer? recognizer;
      if (seg.href != null && seg.href!.isNotEmpty) {
        recognizer = TapGestureRecognizer()..onTap = () => _open(seg.href!);
        _recognizers.add(recognizer);
      }

      spans.add(TextSpan(text: seg.text, style: style, recognizer: recognizer));
    }

    _spans = spans;
  }

  Future<void> _open(String url) async {
    print('[MESSAGE_LINK] tapped: $url');
    final uri = Uri.tryParse(url);
    if (uri == null) {
      print('[MESSAGE_LINK] unparseable: $url');
      return;
    }
    try {
      final can = await canLaunchUrl(uri);
      print('[MESSAGE_LINK] canLaunchUrl=$can url=$uri');
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      print('[MESSAGE_LINK] launchUrl -> $ok');
    } on PlatformException catch (e) {
      print('[MESSAGE_LINK] PlatformException ${e.code}: ${e.message}');
    } catch (e) {
      print('[MESSAGE_LINK] failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_spans.isEmpty) {
      return Text('', style: widget.baseStyle);
    }
    return Text.rich(
      TextSpan(children: _spans),
      maxLines: widget.maxLines,
      overflow:
          widget.maxLines != null ? TextOverflow.ellipsis : TextOverflow.clip,
    );
  }
}
