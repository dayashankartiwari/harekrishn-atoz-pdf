import 'dart:math' as math;

import 'package:math_expressions/math_expressions.dart';

/// Solves what a person writes: a sum such as `12 x 4 + 3`, or an equation in x
/// with up to x squared, such as `2x + 3 = 11` or `x^2 - 5x + 6 = 0`.
/// Throws [MathError] with a plain message when it cannot.
class MathError implements Exception {
  const MathError(this.message);

  final String message;
}

/// The text with the signs and the left-out times signs put in order, ready to be read as maths.
String normaliseMath(String input) {
  var s = input
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('−', '-')
      .replaceAll('²', '^2')
      .replaceAll('³', '^3')
      .replaceAll(RegExp(r'\s+'), '');
  s = s.replaceAllMapped(RegExp(r'√(\d+(?:\.\d+)?)'), (m) => 'sqrt(${m[1]})').replaceAll('√', 'sqrt');
  if (s.isEmpty) throw const MathError('Type or write something first');
  // A letter x between two numbers means times: 12x4. A lone x stays the unknown.
  s = s.replaceAllMapped(RegExp(r'(\d)[xX](?=\d)'), (m) => '${m[1]}*');
  s = s.replaceAll('X', 'x');
  // Insert the times sign that people leave out: 2x, 3(4+1), x(x+1).
  s = s.replaceAllMapped(RegExp(r'(\d|\))(?=[x(])'), (m) => '${m[1]}*');
  s = s.replaceAllMapped(RegExp(r'x(?=[\d(])'), (m) => 'x*');
  return s;
}

/// a, b and c of a x^2 + b x + c = 0, from the text of an equation in x. Throws [MathError] when it is not
/// an equation of that kind.
({double a, double b, double c}) equationCoefficients(String normalised) {
  final parts = normalised.split('=');
  if (parts.length != 2) throw const MathError('Only one = sign is allowed');
  final p = GrammarParser();
  double f(double x) => _eval(p, parts[0], x) - _eval(p, parts[1], x);
  final f0 = f(0), f1 = f(1), fm = f(-1), f2 = f(2);
  final c = f0, a = (f1 + fm) / 2 - c, b = (f1 - fm) / 2;
  final tol = 1e-7 * (1 + f0.abs() + f1.abs());
  if ((4 * a + 2 * b + c - f2).abs() > tol) {
    throw const MathError('Only equations up to x squared are supported');
  }
  return (a: a, b: b, c: c);
}

String solveMath(String input) {
  final s = normaliseMath(input);

  final parts = s.split('=');
  if (parts.length > 2) throw const MathError('Only one = sign is allowed');
  final p = GrammarParser();
  try {
    if (parts.length == 1) {
      if (s.contains('x')) throw const MathError('Add "= something" to solve for x');
      return _fmt(_eval(p, s, 0));
    }
    if (!s.contains('x')) {
      final l = _eval(p, parts[0], 0), r = _eval(p, parts[1], 0);
      return (l - r).abs() < 1e-9 ? 'True: both sides are ${_fmt(l)}' : 'False: ${_fmt(l)} is not ${_fmt(r)}';
    }
    double f(double x) => _eval(p, parts[0], x) - _eval(p, parts[1], x);
    final f0 = f(0), f1 = f(1), fm = f(-1), f2 = f(2);
    final c = f0, a = (f1 + fm) / 2 - c, b = (f1 - fm) / 2;
    final tol = 1e-7 * (1 + f0.abs() + f1.abs());
    if ((4 * a + 2 * b + c - f2).abs() > tol) {
      throw const MathError('Only equations up to x squared are supported');
    }
    if (a.abs() < 1e-12) {
      if (b.abs() < 1e-12) return c.abs() < 1e-9 ? 'Every x works' : 'No solution';
      return 'x = ${_fmt(-c / b)}';
    }
    final d = b * b - 4 * a * c;
    if (d < -1e-12) return 'No real solution';
    if (d.abs() <= 1e-12) return 'x = ${_fmt(-b / (2 * a))}';
    final r = math.sqrt(d);
    final x1 = (-b + r) / (2 * a), x2 = (-b - r) / (2 * a);
    return 'x = ${_fmt(math.min(x1, x2))} or x = ${_fmt(math.max(x1, x2))}';
  } on MathError {
    rethrow;
  } catch (_) {
    throw MathError('Could not read "$input" as maths');
  }
}

double _eval(GrammarParser p, String text, double x) {
  final ctx = ContextModel()..bindVariable(Variable('x'), Number(x));
  final v = p.parse(text).evaluate(EvaluationType.REAL, ctx);
  if (v is! num || v.isNaN || v.isInfinite) throw const MathError('The answer is not a number');
  return v.toDouble();
}

String formatNumber(double v) => _fmt(v);

String _fmt(double v) {
  if ((v - v.round()).abs() < 1e-9) return v.round().toString();
  return double.parse(v.toStringAsPrecision(10)).toString();
}
