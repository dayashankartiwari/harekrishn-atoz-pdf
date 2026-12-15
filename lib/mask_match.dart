/// Finds fields to hide in recognised text. Plain Dart, no plugins.
library;

class Box {
  const Box(this.left, this.top, this.right, this.bottom);

  final double left, top, right, bottom;
  double get width => right - left;
  double get height => bottom - top;

  Box union(Box o) => Box(left < o.left ? left : o.left, top < o.top ? top : o.top,
      right > o.right ? right : o.right, bottom > o.bottom ? bottom : o.bottom);
}

class Word {
  const Word(this.text, this.box);

  final String text;
  final Box box;
}

/// One printed line of a page, as words left to right.
class TextLineOfWords {
  const TextLineOfWords(this.words);

  final List<Word> words;
}

/// Kinds of field that can be found automatically.
enum MaskPreset {
  idNumber('12-digit ID number (Aadhaar style)', true),
  pan('PAN number', true),
  cardNumber('Card number (13 to 19 digits)', true),
  phone('Phone number', true),
  longNumber('Any long number (9 to 18 digits)', true),
  email('Email address', false),
  date('Date (dd/mm/yyyy)', false);

  const MaskPreset(this.label, this.keepsLastDigits);

  final String label;

  /// Whether the "keep last N" setting applies to this kind of field.
  final bool keepsLastDigits;

  RegExp get pattern => switch (this) {
        // 4-4-4 digits, not part of a longer number such as a 16-digit VID.
        idNumber => RegExp(r'(?<!\d)(?<!\d )\d{4} ?\d{4} ?\d{4}(?! ?\d)'),
        pan => RegExp(r'(?<![A-Za-z0-9])[A-Z]{5}\d{4}[A-Z](?![A-Za-z0-9])'),
        cardNumber => RegExp(r'(?<!\d)(?<!\d[ -])\d{4}[ -]?\d{4}[ -]?\d{4}[ -]?\d{1,7}(?![ -]?\d)'),
        phone => RegExp(r'(?<!\d)(?:\+\d{1,3}[ -]?)?[6-9]\d{9}(?!\d)'),
        longNumber => RegExp(r'(?<!\d)\d{9,18}(?!\d)'),
        email => RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+'),
        date => RegExp(r'(?<!\d)\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4}(?!\d)'),
      };
}

class MaskRule {
  const MaskRule(this.pattern, {this.keepLast = 0});

  /// Matches [text] as written, ignoring upper or lower case.
  MaskRule.literal(String text) : this(RegExp(RegExp.escape(text), caseSensitive: false));

  final RegExp pattern;

  /// How many characters at the end of each match stay visible.
  final int keepLast;
}

List<MaskRule> rulesFor(Set<MaskPreset> presets, {int keepLast = 4, List<String> custom = const []}) => [
      for (final p in presets) MaskRule(p.pattern, keepLast: p.keepsLastDigits ? keepLast : 0),
      for (final c in custom.map((e) => e.trim()).where((e) => e.isNotEmpty)) MaskRule.literal(c),
    ];

/// Boxes covering every match of every rule, with the last [MaskRule.keepLast]
/// characters of each match left visible.
List<Box> findMaskBoxes(List<TextLineOfWords> lines, List<MaskRule> rules) {
  final out = <Box>[];
  for (final line in lines) {
    if (line.words.isEmpty) continue;
    final starts = <int>[];
    final sb = StringBuffer();
    for (final w in line.words) {
      if (sb.isNotEmpty) sb.write(' ');
      starts.add(sb.length);
      sb.write(w.text);
    }
    final text = sb.toString();
    for (final rule in rules) {
      for (final m in rule.pattern.allMatches(text)) {
        var end = m.end, left = rule.keepLast;
        while (left > 0 && end > m.start) {
          end--;
          if (text[end] != ' ' && text[end] != '-') left--;
        }
        if (end <= m.start) continue;
        final box = _boxOfRange(line.words, starts, m.start, end);
        if (box != null) out.add(box);
      }
    }
  }
  return out;
}

Box? _boxOfRange(List<Word> words, List<int> starts, int from, int to) {
  Box? box;
  for (var i = 0; i < words.length; i++) {
    final ws = starts[i], we = ws + words[i].text.length;
    if (we <= from || ws >= to || words[i].text.isEmpty) continue;
    final a = (from > ws ? from : ws) - ws, b = (to < we ? to : we) - ws;
    final w = words[i].box, len = words[i].text.length;
    final part = Box(w.left + w.width * a / len, w.top, w.left + w.width * b / len, w.bottom);
    box = box == null ? part : box.union(part);
  }
  return box;
}
