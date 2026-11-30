// Checks that assets/translations.json covers every tr('...') call in lib/.
//
// Run it after adding or changing UI text:  dart run tool/check_translations.dart
// Exits with 1 if a string is missing a language, a placeholder differs from
// the English text, or an entry is no longer used.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

/// Reads the Dart string literal starting at [i]. Returns (value, end) or
/// null when there is no plain literal there.
(String, int)? readLiteral(String src, int i) {
  var raw = false;
  if (src[i] == 'r') {
    raw = true;
    i++;
  }
  if (i >= src.length || (src[i] != "'" && src[i] != '"')) return null;
  final q = src[i];
  if (src.startsWith(q * 3, i)) return null; // triple quotes are not used
  final out = StringBuffer();
  i++;
  while (i < src.length && src[i] != q) {
    final c = src[i];
    if (c == r'$' && !raw) return null; // interpolation
    if (c == r'\' && !raw) {
      final n = src[i + 1];
      out.write(switch (n) {
        'n' => '\n',
        't' => '\t',
        'r' => '\r',
        _ => n,
      });
      i += 2;
      continue;
    }
    if (c == '\n') return null;
    out.write(c);
    i++;
  }
  return (out.toString(), i + 1);
}

void main() {
  final used = <String>{};
  final errors = <String>[];
  final call = RegExp(r'(?<![\w.])tr\(');
  for (final f in Directory(
    'lib',
  ).listSync(recursive: true).whereType<File>()) {
    if (!f.path.endsWith('.dart')) continue;
    final src = f.readAsStringSync();
    for (final m in call.allMatches(src)) {
      final lineStart = src.lastIndexOf('\n', m.start) + 1;
      if (src.substring(lineStart, m.start).trimLeft().startsWith('//')) {
        continue; // a comment
      }
      var i = m.end;
      while (i < src.length && ' \n\t'.contains(src[i])) {
        i++;
      }
      final lit = readLiteral(src, i);
      var end = lit?.$2 ?? i;
      while (end < src.length && ' \n\t'.contains(src[end])) {
        end++;
      }
      if (lit == null || (src[end] != ')' && src[end] != ',')) {
        final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
        if (!src.substring(lineStart, m.start).contains('String ')) {
          errors.add('tr() needs a single string literal (${f.path}:$line)');
        }
        continue;
      }
      used.add(lit.$1);
    }
  }

  final data =
      jsonDecode(File('assets/translations.json').readAsStringSync()) as Map;
  final languages = (data['languages'] as Map).keys
      .where((c) => c != 'en')
      .toList();
  final strings = (data['strings'] as Map).cast<String, Map>();
  for (final k in used.difference(strings.keys.toSet()).toList()..sort()) {
    errors.add('missing entry: ${jsonEncode(k)}');
  }
  for (final k in strings.keys.toSet().difference(used).toList()..sort()) {
    errors.add('unused entry: ${jsonEncode(k)}');
  }
  List<String> placeholders(String t) =>
      RegExp(r'\{\w+\}').allMatches(t).map((m) => m.group(0)!).toList()..sort();
  for (final e in strings.entries) {
    for (final code in languages) {
      final text = e.value[code] as String?;
      if (text == null || text.isEmpty) {
        errors.add('$code missing for: ${jsonEncode(e.key)}');
      } else if (placeholders(text).join() != placeholders(e.key).join()) {
        errors.add('$code placeholders differ for: ${jsonEncode(e.key)}');
      }
    }
  }
  print(
    errors.isEmpty
        ? 'OK: ${used.length} strings x ${languages.length} languages'
        : errors.join('\n'),
  );
  exit(errors.isEmpty ? 0 : 1);
}
