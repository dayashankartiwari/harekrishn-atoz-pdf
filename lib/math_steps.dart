import 'dart:math' as math;

import 'math_solve.dart';

/// The work shown to the user: the problem, the steps, and the answer.
class MathSolution {
  const MathSolution(this.problem, this.steps, this.answer);

  final String problem;
  final List<String> steps;
  final String answer;

  String get asText => [problem, '', ...steps.asMap().entries.map((e) => '${e.key + 1}. ${e.value}'), '', answer].join('\n');
}

/// Puts right the usual mistakes of reading print or handwriting: x read as r or z, a lost "=", a lost square.
/// The person still checks the text box, so this only does the changes that are very likely right.
String cleanMathText(String raw) {
  var s = raw.replaceAll('\n', ' ').trim();
  s = s.replaceAll(RegExp(r'[.,;:]+$'), '').replaceAll('—', '-').replaceAll('–', '-');
  final words = RegExp(r'[A-Za-z]{3,}').hasMatch(s);
  if (!words) {
    s = s.replaceAllMapped(RegExp(r'(?<=\d)[oO]|[oO](?=\d)'), (_) => '0');
    s = s.replaceAllMapped(RegExp(r'(?<=\d)[lI]|[lI](?=\d)'), (_) => '1');
    // Only one unknown is solved, so a stray r, z, y or k next to numbers and signs is the x.
    s = s.replaceAll(RegExp(r'[rzyk]'), 'x');
    if (!s.contains('=') && s.contains('x') && RegExp(r'[-−]\s*0$').hasMatch(s)) {
      s = s.replaceFirst(RegExp(r'[-−]\s*0$'), '= 0');
    }
    if (s.contains('=')) {
      s = s.replaceAllMapped(RegExp(r'x([23])(?=\s*[-+=)]|\s*$)'), (m) => 'x^${m[1]}');
    }
  }
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Solves with the steps. Throws [MathError] with a plain message when it cannot.
MathSolution solveWithSteps(String input) {
  final answer = solveMath(input);
  final s = normaliseMath(input);
  final problem = _pretty(input);
  if (!s.contains('x')) {
    if (!s.contains('=')) {
      final steps = _arithmetic(s);
      return MathSolution(problem, steps, answer);
    }
    final parts = s.split('=');
    return MathSolution(problem, [
      'Left side = ${_value(parts[0])}',
      'Right side = ${_value(parts[1])}',
    ], answer);
  }
  final k = equationCoefficients(s);
  final f = formatNumber;
  final steps = <String>[];
  final std = _standard(k.a, k.b, k.c);
  steps.add('Move everything to one side: $std = 0');
  if (k.a.abs() < 1e-12) {
    if (k.b.abs() < 1e-12) {
      steps.add(k.c.abs() < 1e-9 ? 'Every x makes it true' : 'It reduces to ${f(k.c)} = 0, which is false');
    } else {
      steps.add('${_term(k.b, 'x', true)} = ${f(-k.c)}');
      steps.add('x = ${f(-k.c)} ÷ ${_paren(k.b)} = ${f(-k.c / k.b)}');
    }
    return MathSolution(problem, steps, answer);
  }
  steps.add('a = ${f(k.a)}, b = ${f(k.b)}, c = ${f(k.c)}');
  final d = k.b * k.b - 4 * k.a * k.c;
  steps.add('D = b² − 4ac = ${_paren(k.b)}² − 4 × ${_paren(k.a)} × ${_paren(k.c)} = ${f(d)}');
  if (d < -1e-12) {
    steps.add('D is less than 0, so there is no real solution');
  } else if (d.abs() <= 1e-12) {
    steps.add('D = 0, so x = −b ÷ 2a = ${f(-k.b)} ÷ ${f(2 * k.a)} = ${f(-k.b / (2 * k.a))}');
  } else {
    final r = math.sqrt(d);
    steps.add('x = (−b ± √D) ÷ 2a');
    steps.add('x = (${f(-k.b)} + √${f(d)}) ÷ ${f(2 * k.a)} = ${f((-k.b + r) / (2 * k.a))}');
    steps.add('x = (${f(-k.b)} − √${f(d)}) ÷ ${f(2 * k.a)} = ${f((-k.b - r) / (2 * k.a))}');
  }
  return MathSolution(problem, steps, answer);
}

String _pretty(String input) => input.replaceAll('*', '×').replaceAll('/', '÷').replaceAll(RegExp(r'\s+'), ' ').trim();

String _paren(double v) => v < 0 ? '(${formatNumber(v)})' : formatNumber(v);

String _term(double c, String v, bool first) {
  final n = formatNumber(c.abs());
  final body = c.abs() == 1 ? v : '$n$v';
  return c < 0 ? '−$body' : (first ? body : '+ $body');
}

String _standard(double a, double b, double c) {
  final out = StringBuffer();
  var first = true;
  void add(double v, String name) {
    if (v.abs() < 1e-12) return;
    final t = name.isEmpty ? formatNumber(v.abs()) : (v.abs() == 1 ? name : '${formatNumber(v.abs())}$name');
    if (first) {
      out.write(v < 0 ? '−$t' : t);
    } else {
      out.write(v < 0 ? ' − $t' : ' + $t');
    }
    first = false;
  }

  add(a, 'x²');
  add(b, 'x');
  add(c, '');
  return first ? '0' : out.toString();
}

String _value(String expr) => formatNumber(_evalPlain(expr));

double _evalPlain(String expr) => double.parse(solveMath(expr).replaceAll(RegExp(r'[^0-9.\-eE]'), ''));

// ---- Step by step arithmetic ----

abstract class _N {}

class _Num extends _N {
  _Num(this.v);
  final double v;
}

class _Bin extends _N {
  _Bin(this.op, this.l, this.r);
  final String op;
  final _N l, r;
}

class _Neg extends _N {
  _Neg(this.x);
  final _N x;
}

class _Sqrt extends _N {
  _Sqrt(this.x);
  final _N x;
}

class _Group extends _N {
  _Group(this.x);
  final _N x;
}

class _Parser {
  _Parser(this.s);

  final String s;
  var i = 0;

  _N parse() {
    final n = _sum();
    if (i != s.length) throw const MathError('Could not read that as maths');
    return n;
  }

  _N _sum() {
    var n = _prod();
    while (i < s.length && (s[i] == '+' || s[i] == '-')) {
      final op = s[i++];
      n = _Bin(op, n, _prod());
    }
    return n;
  }

  _N _prod() {
    var n = _pow();
    while (i < s.length && (s[i] == '*' || s[i] == '/')) {
      final op = s[i++];
      n = _Bin(op, n, _pow());
    }
    return n;
  }

  _N _pow() {
    final b = _unary();
    if (i < s.length && s[i] == '^') {
      i++;
      return _Bin('^', b, _pow());
    }
    return b;
  }

  _N _unary() {
    if (i < s.length && s[i] == '-') {
      i++;
      return _Neg(_unary());
    }
    if (i < s.length && s[i] == '+') {
      i++;
      return _unary();
    }
    return _atom();
  }

  _N _atom() {
    if (s.startsWith('sqrt(', i)) {
      i += 5;
      final n = _sum();
      if (i >= s.length || s[i] != ')') throw const MathError('Could not read that as maths');
      i++;
      return _Sqrt(n);
    }
    if (i < s.length && s[i] == '(') {
      i++;
      final n = _sum();
      if (i >= s.length || s[i] != ')') throw const MathError('Could not read that as maths');
      i++;
      return _Group(n);
    }
    final m = RegExp(r'\d+(?:\.\d+)?').matchAsPrefix(s, i);
    if (m == null) throw const MathError('Could not read that as maths');
    i = m.end;
    return _Num(double.parse(m[0]!));
  }
}

String _show(_N n) {
  switch (n) {
    case _Num(:final v):
      return formatNumber(v);
    case _Neg(:final x):
      return '−${_show(x)}';
    case _Sqrt(:final x):
      return '√(${_show(x)})';
    case _Group(:final x):
      return '(${_show(x)})';
    case _Bin(:final op, :final l, :final r):
      String side(_N x) => x is _Num && x.v < 0 ? '(${_show(x)})' : _show(x);
      final sym = op == '*' ? '×' : (op == '/' ? '÷' : op);
      return op == '^' ? '${side(l)}^${side(r)}' : '${side(l)} $sym ${side(r)}';
  }
  throw StateError('unknown node');
}

int _prec(String op) => op == '^' ? 3 : (op == '*' || op == '/' ? 2 : 1);

/// The steps of working out a sum: brackets first, then powers and roots, then × and ÷, then + and −.
List<String> _arithmetic(String s) {
  var tree = _Parser(s).parse();
  final steps = <String>[];
  for (var guard = 0; guard < 60; guard++) {
    if (tree is _Num) break;
    final best = _pick(tree, 0);
    if (best == null) break;
    final node = best.node;
    final result = _compute(node);
    // A bracket around one number, or a minus in front of one, is only tidied up, not a step.
    if (node is! _Group && node is! _Neg) steps.add('${_show(node)} = ${formatNumber(result)}');
    tree = _replace(tree, node, _Num(result));
  }
  if (steps.length == 1 && tree is _Num) return steps;
  return steps;
}

class _Pick {
  _Pick(this.node, this.depth, this.prec);
  final _N node;
  final int depth, prec;
}

/// The next piece to work out: the deepest bracket first, then the strongest sign, then the leftmost.
_Pick? _pick(_N n, int depth) {
  _Pick? best;
  void consider(_Pick? p) {
    if (p == null) return;
    if (best == null || p.depth > best!.depth || (p.depth == best!.depth && p.prec > best!.prec)) best = p;
  }

  switch (n) {
    case _Num():
      return null;
    case _Group(:final x):
      if (x is _Num) return _Pick(n, depth, 9);
      return _pick(x, depth + 1);
    case _Neg(:final x):
      if (x is _Num) return _Pick(n, depth, 4);
      return _pick(x, depth);
    case _Sqrt(:final x):
      if (x is _Num) return _Pick(n, depth, 3);
      return _pick(x, depth + 1);
    case _Bin(:final op, :final l, :final r):
      consider(_pick(l, depth));
      consider(_pick(r, depth));
      if (_isLeaf(l) && _isLeaf(r)) consider(_Pick(n, depth, _prec(op)));
      return best;
  }
  return null;
}

bool _isLeaf(_N n) => n is _Num || (n is _Neg && n.x is _Num);

double _compute(_N n) {
  switch (n) {
    case _Num(:final v):
      return v;
    case _Group(:final x):
      return _compute(x);
    case _Neg(:final x):
      return -_compute(x);
    case _Sqrt(:final x):
      return math.sqrt(_compute(x));
    case _Bin(:final op, :final l, :final r):
      final a = _compute(l), b = _compute(r);
      return switch (op) {
        '+' => a + b,
        '-' => a - b,
        '*' => a * b,
        '/' => a / b,
        _ => math.pow(a, b).toDouble(),
      };
  }
  throw StateError('unknown node');
}

_N _replace(_N tree, _N target, _N with_) {
  if (identical(tree, target)) return with_;
  switch (tree) {
    case _Num():
      return tree;
    case _Group(:final x):
      // A bracket that holds one number is just that number.
      final inner = _replace(x, target, with_);
      return inner is _Num ? inner : _Group(inner);
    case _Neg(:final x):
      return _Neg(_replace(x, target, with_));
    case _Sqrt(:final x):
      return _Sqrt(_replace(x, target, with_));
    case _Bin(:final op, :final l, :final r):
      return _Bin(op, _replace(l, target, with_), _replace(r, target, with_));
  }
  return tree;
}

/// Other readings of the same text that fix the usual mistakes of reading a printed or photographed equation.
List<String> mathRepairs(String cleaned) {
  final out = <String>{cleaned};
  // Stray marks in front of the first number or bracket (a bullet, an E, a bar).
  final lead = cleaned.replaceFirst(RegExp(r'^[^0-9x(\-√]+'), '');
  out.add(lead);
  // x read as a, A, X or a cross.
  for (final c in [cleaned, lead]) {
    out.add(c.replaceAll(RegExp(r'[aAXχ]'), 'x'));
  }
  return [for (final c in out) if (c.trim().isNotEmpty) cleanMathText(c)];
}

/// Chooses the problem from several readings of one picture (each reading is a list of text lines).
/// A candidate that can really be solved wins; otherwise the one that looks most like maths.
String pickMathText(List<List<String>> readings) {
  final candidates = <String>[];
  for (final lines in readings) {
    for (final l in [...lines, lines.join(' ')]) {
      final c = cleanMathText(l);
      if (c.isEmpty) continue;
      candidates.addAll(mathRepairs(c));
    }
  }
  var best = '';
  var bestScore = -1.0;
  for (final c in candidates) {
    var score = 0.0;
    var solved = false;
    // Two numbers split by a space ("62 1") are a misread sign or letter. The solver would join them
    // into one number and give a wrong answer, so such a reading is never counted as solved.
    final split = RegExp(r'\d\s+\d').hasMatch(c);
    try {
      solveWithSteps(c);
      solved = !split;
    } catch (_) {}
    if (solved) {
      score = 100 + (c.contains('=') ? 5 : 0) + (c.contains('x') ? 3 : 0) + (c.length < 40 ? 2 : 0);
    } else {
      final mathy = RegExp(r'[0-9=+\-x^*/()√]').allMatches(c).length;
      final words = RegExp(r'[A-Za-z]{3,}').allMatches(c).length;
      score = mathy / (c.length + 1) * 10 - words * 3;
    }
    if (score > bestScore) {
      bestScore = score;
      best = c;
    }
  }
  return best;
}
