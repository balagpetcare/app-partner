/// Converts the catalog's sanitized rich text to readable plain text for native fields.
String serviceDescriptionPlain(String? html) {
  if (html == null || html.isEmpty) return '';
  var text = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(?:p|li|div|h[1-6])\s*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '');
  const entities = {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' '};
  text = text.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);'), (match) {
    final key = match.group(1)!;
    if (key.startsWith('#')) {
      final hex = key.startsWith('#x');
      final n = int.tryParse(key.substring(hex ? 2 : 1), radix: hex ? 16 : 10);
      if (n != null && n > 0 && n <= 0x10ffff && !(n >= 0xd800 && n <= 0xdfff)) {
        return String.fromCharCode(n);
      }
    }
    return entities[key] ?? match.group(0)!;
  });
  return text.trim();
}
