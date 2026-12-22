/// Small XML reader for Word files. One pass, no dependencies, safe to run in an isolate.
/// Names and attribute names keep only the part after the colon (w:val becomes val).
class XNode {
  XNode(this.name, this.attrs);

  final String name;
  final Map<String, String> attrs;
  final List<XNode> children = [];
  final StringBuffer _text = StringBuffer();

  String get text => _text.toString();

  XNode? child(String n) {
    for (final c in children) {
      if (c.name == n) return c;
    }
    return null;
  }

  Iterable<XNode> all(String n) => children.where((c) => c.name == n);

  String? attr(String n) => attrs[n];
}

String _local(String s) {
  final i = s.indexOf(':');
  return i < 0 ? s : s.substring(i + 1);
}

String _unescape(String s) {
  if (!s.contains('&')) return s;
  return s.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|amp|lt|gt|quot|apos);'), (m) {
    final g = m[1]!;
    switch (g) {
      case 'amp':
        return '&';
      case 'lt':
        return '<';
      case 'gt':
        return '>';
      case 'quot':
        return '"';
      case 'apos':
        return "'";
    }
    final code = g.startsWith('#x') ? int.tryParse(g.substring(2), radix: 16) : int.tryParse(g.substring(1));
    return code == null ? m[0]! : String.fromCharCode(code);
  });
}

XNode parseXml(String src) {
  final root = XNode('#root', {});
  final stack = <XNode>[root];
  var i = 0;
  final n = src.length;
  final attrRe = RegExp(r'''([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''');
  while (i < n) {
    final lt = src.indexOf('<', i);
    if (lt < 0) break;
    if (lt > i && stack.length > 1) {
      stack.last._text.write(_unescape(src.substring(i, lt)));
    }
    if (src.startsWith('<!--', lt)) {
      final e = src.indexOf('-->', lt + 4);
      i = e < 0 ? n : e + 3;
    } else if (src.startsWith('<![CDATA[', lt)) {
      final e = src.indexOf(']]>', lt + 9);
      final end = e < 0 ? n : e;
      if (stack.length > 1) stack.last._text.write(src.substring(lt + 9, end));
      i = e < 0 ? n : e + 3;
    } else if (src.startsWith('<?', lt) || src.startsWith('<!', lt)) {
      final e = src.indexOf('>', lt + 2);
      i = e < 0 ? n : e + 1;
    } else if (src.startsWith('</', lt)) {
      final e = src.indexOf('>', lt + 2);
      if (stack.length > 1) stack.removeLast();
      i = e < 0 ? n : e + 1;
    } else {
      var e = lt + 1;
      var quote = '';
      while (e < n) {
        final c = src[e];
        if (quote.isNotEmpty) {
          if (c == quote) quote = '';
        } else if (c == '"' || c == "'") {
          quote = c;
        } else if (c == '>') {
          break;
        }
        e++;
      }
      var body = src.substring(lt + 1, e);
      final selfClose = body.endsWith('/');
      if (selfClose) body = body.substring(0, body.length - 1);
      var sp = 0;
      while (sp < body.length && !' \t\r\n'.contains(body[sp])) {
        sp++;
      }
      final name = _local(body.substring(0, sp));
      final attrs = <String, String>{};
      if (sp < body.length) {
        for (final m in attrRe.allMatches(body, sp)) {
          attrs[_local(m[1]!)] = _unescape(m[2] ?? m[3] ?? '');
        }
      }
      final node = XNode(name, attrs);
      stack.last.children.add(node);
      if (!selfClose) stack.add(node);
      i = e + 1;
    }
  }
  return root.children.isEmpty ? root : root.children.first;
}
