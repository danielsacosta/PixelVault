import 'dart:convert';

/// Longest name a code or a sender card carries (UTF-8 bytes, like the engine).
const maxNameBytes = 40;

/// Why [raw] cannot be your name, or null if it can (after trimming).
String? nameError(String raw) {
  final name = raw.trim();
  if (name.isEmpty) return 'Escribe tu nombre.';
  if (utf8.encode(name).length > maxNameBytes) return 'Ese nombre es muy largo.';
  if (name.runes.any((r) => r < 0x20 || r == 0x7f)) return 'Usa solo letras, números y espacios.';
  return null;
}
