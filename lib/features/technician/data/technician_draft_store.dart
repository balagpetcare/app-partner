/// The half-written service record, kept on the handset.
///
/// A technician writes the record standing in a shed with one bar of signal. Losing the note, the batch and the amount
/// because the screen closed or the connection dropped is the worst thing this app could do to them, so every field is
/// written here as it changes and read back when the screen opens.
///
/// The key carries the technician and the request, so two requests never overwrite each other and a draft cannot
/// surface under a different sign-in. Sign-out wipes every key with [prefix], which is why the prefix is a constant
/// rather than an implementation detail of this class.
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TechnicianDraftStore {
  TechnicianDraftStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const prefix = 'tech_draft_';

  final FlutterSecureStorage _storage;

  String _key(String owner, String requestId) => '$prefix${owner}_$requestId';

  /// Writes the draft. Failure is swallowed on purpose: a handset whose keystore refuses to unlock must not stop a
  /// technician from finishing the record, and the cost of a lost draft is one re-typed note.
  Future<void> save(String owner, String requestId, Map<String, dynamic> draft) async {
    try {
      await _storage.write(key: _key(owner, requestId), value: jsonEncode(draft));
    } on PlatformException {
      // ponytail: no draft on this handset; upgrade path is a file-backed fallback if a device ever needs it.
    } on MissingPluginException {
      // The same, for the test environment, which has no keystore at all.
    }
  }

  Future<Map<String, dynamic>?> load(String owner, String requestId) async {
    try {
      final raw = await _storage.read(key: _key(owner, requestId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Every draft this technician has on the handset, with the request id folded back into each one. The jobs list uses
  /// it to show what still has to be sent; a draft belonging to another technician is never returned, because the key
  /// carries the owner.
  Future<List<Map<String, dynamic>>> loadAll(String owner) async {
    final ownerPrefix = '$prefix${owner}_';
    try {
      final all = await _storage.readAll();
      final drafts = <Map<String, dynamic>>[];
      for (final entry in all.entries) {
        if (!entry.key.startsWith(ownerPrefix)) continue;
        try {
          final decoded = jsonDecode(entry.value);
          if (decoded is! Map) continue;
          drafts.add({
            ...Map<String, dynamic>.from(decoded),
            'requestId': entry.key.substring(ownerPrefix.length),
          });
        } on FormatException {
          continue;
        }
      }
      return drafts;
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  Future<void> clear(String owner, String requestId) async {
    try {
      await _storage.delete(key: _key(owner, requestId));
    } on PlatformException {
      // Nothing to lose: the record already reached the server.
    } on MissingPluginException {
      // Same.
    }
  }
}
