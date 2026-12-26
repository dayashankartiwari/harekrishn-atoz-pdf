/// A short summary made of the most important sentences of [text], kept in their order.
/// It counts how often each word appears and scores each sentence by the words in it. It runs on the phone
/// and works for any language that separates words with spaces.
String summarize(String text, {int sentences = 3}) {
  final parts = text
      .replaceAll(RegExp(r'\s+'), ' ')
      .split(RegExp(r'(?<=[.!?।])\s+'))
      .map((s) => s.trim())
      .where((s) => s.split(' ').length >= 4)
      .toList();
  if (parts.length <= sentences) return parts.join(' ');
  final freq = <String, int>{};
  List<String> words(String s) => RegExp(r"[\p{L}\p{N}']+", unicode: true)
      .allMatches(s.toLowerCase())
      .map((m) => m.group(0)!)
      .where((w) => w.length > 2 && !_stop.contains(w))
      .toList();
  for (final s in parts) {
    for (final w in words(s)) {
      freq[w] = (freq[w] ?? 0) + 1;
    }
  }
  final scored = <(int, double)>[];
  for (var i = 0; i < parts.length; i++) {
    final ws = words(parts[i]);
    if (ws.isEmpty) continue;
    var sum = 0.0;
    for (final w in ws) {
      sum += freq[w]!;
    }
    scored.add((i, sum / (ws.length < 8 ? 8 : ws.length)));
  }
  scored.sort((a, b) => b.$2.compareTo(a.$2));
  final keep = scored.take(sentences).map((e) => e.$1).toList()..sort();
  return keep.map((i) => parts[i]).join(' ');
}

const _stop = {
  'the', 'and', 'for', 'are', 'but', 'not', 'you', 'all', 'can', 'her', 'was', 'one', 'our', 'out', 'has', 'have',
  'had', 'this', 'that', 'with', 'from', 'they', 'will', 'would', 'there', 'their', 'what', 'about', 'which', 'when',
  'were', 'been', 'into', 'than', 'then', 'them', 'these', 'those', 'your', 'its', 'also', 'such', 'any', 'may',
};
