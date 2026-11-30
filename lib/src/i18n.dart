// UI translations. English text is the key everywhere (tr('Save QR'));
// assets/translations.json holds the other languages, and a missing entry
// falls back to the English text.
import 'dart:convert';

const defaultLanguage = 'en';

class I18n {
  I18n._();

  /// {code: native name}, English first.
  static Map<String, String> languages = {defaultLanguage: 'English'};
  static Map<String, Map<String, String>> _strings = {};
  static Map<String, String> _table = {};
  static String code = defaultLanguage;

  /// Loads translations.json content.
  static void load(String jsonText) {
    try {
      final data = jsonDecode(jsonText) as Map<String, dynamic>;
      final langs = Map<String, String>.from(
        (data['languages'] as Map?) ?? const {},
      );
      languages = {
        if (!langs.containsKey(defaultLanguage)) defaultLanguage: 'English',
        ...langs,
      };
      _strings = {
        for (final e in ((data['strings'] as Map?) ?? const {}).entries)
          e.key as String: Map<String, String>.from(e.value as Map),
      };
    } catch (_) {
      languages = {defaultLanguage: 'English'};
      _strings = {};
    }
    setLanguage(code);
  }

  /// Activates a language (unknown codes fall back to English).
  static String setLanguage(String? newCode) {
    final c = (newCode != null && languages.containsKey(newCode))
        ? newCode
        : defaultLanguage;
    code = c;
    _table = c == defaultLanguage
        ? {}
        : {
            for (final e in _strings.entries)
              if ((e.value[c] ?? '').isNotEmpty) e.key: e.value[c]!,
          };
    return c;
  }

  static String translate(String text) => _table[text] ?? text;
}

/// Translates [text] into the active language. Named placeholders are filled
/// in after translating: tr('Saved to {path}', {'path': p}).
String tr(String text, [Map<String, Object?>? values]) {
  final translated = I18n.translate(text);
  if (values == null || values.isEmpty) return translated;
  String fill(String s) => s.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) {
    final key = m.group(1)!;
    return values.containsKey(key) ? '${values[key]}' : m.group(0)!;
  });
  return fill(translated);
}
