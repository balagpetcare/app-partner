/// An in-memory stand-in for the platform keystore.
///
/// `flutter_secure_storage` is a plugin, so a widget test has no channel behind it and every read returns null. The
/// offline draft is the one thing in the technician workspace that must survive a restart, so its tests run against the
/// real `TechnicianDraftStore` with a fake keystore rather than a fake store: the key format and the sign-out wipe are
/// part of what is being checked.
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

/// Installs the fake keystore and returns its backing map, so a test can seed or inspect it directly.
Map<String, String> installFakeSecureStorage() {
  final store = <String, String>{};
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_channel, (call) async {
    final arguments = call.arguments is Map
        ? Map<String, dynamic>.from(call.arguments as Map)
        : const <String, dynamic>{};
    final key = arguments['key'] as String?;
    switch (call.method) {
      case 'write':
        if (key != null) store[key] = '${arguments['value'] ?? ''}';
        return null;
      case 'read':
        return key == null ? null : store[key];
      case 'readAll':
        return Map<String, String>.from(store);
      case 'containsKey':
        return key != null && store.containsKey(key);
      case 'delete':
        if (key != null) store.remove(key);
        return null;
      case 'deleteAll':
        store.clear();
        return null;
    }
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  return store;
}
