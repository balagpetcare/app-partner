import 'dart:typed_data';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

typedef Json = Map<String, dynamic>;

/// Test seam: replaces the HTTP layer of [PartnerApi]. Receives the same
/// (method, path, body) the real client would send and must return the
/// unwrapped `{ data: ... }` payload for success, or throw [ApiFailure] to
/// simulate a failed request. Never used in production.
typedef PartnerTransport = Future<dynamic> Function(
  String method,
  String path,
  Map<String, dynamic>? body,
);

class PartnerRuntimeConfig {
  static String _devUrl = '';
  static const _channel = MethodChannel('pranidoctor/partner_dev');

  static Future<void> initialize() async {
    if (!kDebugMode || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final host = await _channel.invokeMethod<String>('host') ?? '';
      if (InternetAddress.tryParse(host)?.type == InternetAddressType.IPv4 &&
          host.split('.').length == 4 &&
          !host.startsWith('127.')) {
        _devUrl = 'http://$host:3000';
      }
    } on PlatformException {
      // The configuration screen remains visible if discovery fails.
    } on MissingPluginException {
      // Non-Android test environments may not provide the channel.
    }
  }

  static String get apiUrl {
    const explicit = String.fromEnvironment('PARTNER_API_URL');
    return explicit.isNotEmpty ? explicit : (kDebugMode ? _devUrl : '');
  }

  static bool isDebugLanUrl(String url) {
    if (!kDebugMode) return false;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'http') return false;
    final octets = uri.host.split('.').map(int.tryParse).toList();
    return octets.length == 4 &&
        octets.every((n) => n != null && n >= 0 && n <= 255) &&
        (octets[0] == 10 ||
            (octets[0] == 192 && octets[1] == 168) ||
            (octets[0] == 172 && octets[1]! >= 16 && octets[1]! <= 31) ||
            uri.host == '127.0.0.1');
  }
}

/// Sign-in needs a second step: the code sent to the partner's phone. [data] holds the challenge.
class OtpRequired implements Exception {
  const OtpRequired(this.data);
  final Json data;
}

class ApiFailure implements Exception {
  const ApiFailure(this.message, {this.status = 0, this.code, this.details});
  final String message;
  final int status;
  final String? code;
  final Map<String, dynamic>? details;
}

class PartnerApi {
  PartnerApi({
    String? baseUrl,
    FlutterSecureStorage? storage,
    PartnerTransport? transport,
  }) : baseUrl = baseUrl ?? PartnerRuntimeConfig.apiUrl,
       _storage = storage ?? const FlutterSecureStorage(),
       // ignore: prefer_initializing_formals
       _transport = transport;

  final String baseUrl;
  final FlutterSecureStorage _storage;
  final PartnerTransport? _transport;
  String? _access;
  String? _refresh;
  Future<bool>? _refreshing;

  /// True while a partner session is held. Changes when a session is saved,
  /// restored or cleared (a token refresh does not change it), so a screen can
  /// react to a sign-in that happens after it was built.
  final ValueNotifier<bool> signedIn = ValueNotifier<bool>(false);

  static const _onboardingLaterKey = 'partner_onboarding_later';

  bool _testSession = true;

  /// Test-only: sets whether a test transport counts as signed in, and
  /// notifies listeners like a real sign-in or sign-out would.
  @visibleForTesting
  set testSession(bool value) {
    _testSession = value;
    signedIn.value = value;
  }

  /// Reads a small local value (never used with a test transport).
  Future<String?> readLocal(String key) async {
    if (_transport != null) return null;
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  /// Writes a small local value; failures are ignored (best effort).
  Future<void> writeLocal(String key, String value) async {
    if (_transport != null) return;
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {}
  }

  /// How long a skipped onboarding step stays hidden.
  static const onboardingLaterDuration = Duration(days: 7);

  /// True when the person skipped the optional onboarding step recently.
  /// Cleared with the session, so a different account is asked again.
  Future<bool> onboardingSnoozed({DateTime? now}) async {
    final stored = int.tryParse(await readLocal(_onboardingLaterKey) ?? '');
    if (stored == null) return false;
    final elapsed =
        (now ?? DateTime.now()).millisecondsSinceEpoch - stored;
    return elapsed >= 0 && elapsed < onboardingLaterDuration.inMilliseconds;
  }

  Future<void> snoozeOnboarding({DateTime? now}) => writeLocal(
    _onboardingLaterKey,
    '${(now ?? DateTime.now()).millisecondsSinceEpoch}',
  );

  bool get configured {
    final uri = Uri.tryParse(baseUrl);
    return uri != null &&
        (uri.scheme == 'https' ||
            PartnerRuntimeConfig.isDebugLanUrl(baseUrl)) &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment &&
        (uri.path.isEmpty || uri.path == '/');
  }

  Future<bool> restore() async {
    if (_transport != null) {
      // A test transport has no stored session; tests choose the state.
      signedIn.value = _testSession;
      return _testSession;
    }
    _access = await _storage.read(key: 'partner_access');
    _refresh = await _storage.read(key: 'partner_refresh');
    signedIn.value = _access != null;
    return _access != null;
  }

  Future<void> saveSession(Json data) async {
    final access = data['accessToken'];
    if (access is! String || access.isEmpty) {
      throw const ApiFailure('Invalid session response');
    }
    _access = access;
    _refresh = data['refreshToken'] as String?;
    await _storage.write(key: 'partner_access', value: _access);
    if (_refresh == null) {
      await _storage.delete(key: 'partner_refresh');
    } else {
      await _storage.write(key: 'partner_refresh', value: _refresh);
    }
    signedIn.value = true;
  }

  Future<void> clearSession() async {
    _access = null;
    _refresh = null;
    await _storage.delete(key: 'partner_access');
    await _storage.delete(key: 'partner_refresh');
    await _storage.delete(key: _onboardingLaterKey);
    signedIn.value = false;
  }

  Future<bool> _rotate() async {
    if (_refresh == null) return false;
    try {
      final data = await _send(
        'POST',
        '/api/mobile/auth/refresh',
        body: {'refreshToken': _refresh},
        authenticated: false,
      );
      await saveSession(data);
      return true;
    } on ApiFailure catch (e) {
      if (e.status == 401 || e.status == 403) await clearSession();
      return false;
    }
  }

  Future<Json> partnerOnboarding(String method, String path, {Json? body}) =>
      request(method, '/api/mobile/partner/onboarding$path', body: body);

  /// Partner password reset: step 'forgot' sends a code, 'reset' verifies it.
  Future<Json> passwordReset(String step, Json body) =>
      request('POST', '/api/mobile/auth/password/$step', body: body);

  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    try {
      return await _send(
        method,
        path,
        body: body,
        file: file,
        role: role,
        type: type,
      );
    } on ApiFailure catch (e) {
      if (e.status != 401 || _refresh == null) rethrow;
      final rotation = _refreshing ??= _rotate();
      final ok = await rotation;
      if (identical(_refreshing, rotation)) _refreshing = null;
      if (!ok) rethrow;
      return _send(
        method,
        path,
        body: body,
        file: file,
        role: role,
        type: type,
      );
    }
  }

  Future<Json> telemedRequest(String method, String path, [Json? body]) {
    if (!path.startsWith('/api/telemed/')) {
      throw ArgumentError('Invalid telemedicine path');
    }
    return request(method, path, body: body);
  }

  Future<Uint8List> documentPreview(String fileId) async {
    if (!configured ||
        _access == null ||
        !RegExp(r'^[a-zA-Z0-9_-]{1,100}$').hasMatch(fileId)) {
      throw const ApiFailure('Invalid document request');
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final uri = Uri.parse(baseUrl)
          .resolve('/api/mobile/uploads/$fileId?preview=1');
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_access');
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != 200) {
        throw const ApiFailure('Could not open document');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        if (bytes.length + chunk.length > 8 * 1024 * 1024) {
          throw const ApiFailure('File too large');
        }
        bytes.add(chunk);
      }
      return bytes.takeBytes();
    } on ApiFailure {
      rethrow;
    } catch (_) {
      throw const ApiFailure('Could not open document');
    } finally {
      client.close(force: true);
    }
  }

  Future<Uint8List> telemedDownload(String path) async {
    if (!configured ||
        _access == null ||
        !path.startsWith('/api/telemed/chat/attachments/')) {
      throw const ApiFailure('Invalid attachment request');
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(baseUrl).resolve(path));
      req.followRedirects = false;
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_access');
      final response = await req.close().timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) throw const ApiFailure('Download failed');
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        if (bytes.length + chunk.length > 7 * 1024 * 1024) {
          throw const ApiFailure('File too large');
        }
        bytes.add(chunk);
      }
      return bytes.takeBytes();
    } finally {
      client.close(force: true);
    }
  }

  /// A random id for this install, kept on the phone. The server uses it to tell a phone it knows from a new one.
  Future<String> deviceKey() async {
    final saved = await readLocal('partner_device_key');
    if (saved != null && saved.length >= 16) return saved;
    final rnd = Random.secure();
    final key = List.generate(32, (_) => rnd.nextInt(16).toRadixString(16)).join();
    await writeLocal('partner_device_key', key);
    return key;
  }

  /// First step of sign-in or sign-up. Answers the server's data as it is: either a session, or
  /// `{otpRequired: true, challengeId, ...}` when this phone must first prove it is the partner's.
  Future<Json> authStart(String path, Json body) async {
    final withDevice = {...body, 'deviceKey': await deviceKey(), 'platform': Platform.operatingSystem};
    return _send('POST', '/api/mobile/partner/$path', body: withDevice, authenticated: false);
  }

  /// Second step of sign-in on a new phone.
  Future<Json> authVerify(String challengeId, String code) =>
      _send('POST', '/api/mobile/partner/login/verify', body: {'challengeId': challengeId, 'code': code}, authenticated: false);

  /// Keeps the session from a finished sign-in and answers the partner summary.
  Future<Json> finishAuth(Json data) async {
    await saveSession(data);
    return data['partner'] is Map ? Json.from(data['partner'] as Map) : {};
  }

  /// Signs in or up. Throws [OtpRequired] when this phone must first enter the code the server sent.
  Future<Json> auth(String path, Json body) async {
    final data = await authStart(path, body);
    if (data['otpRequired'] == true) throw OtpRequired(data);
    return finishAuth(data);
  }

  Future<Json> _send(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
    bool authenticated = true,
  }) async {
    final transport = _transport;
    if (transport != null) {
      if (file != null) {
        throw const ApiFailure('File uploads are not supported with a test transport');
      }
      final result = await transport(method, path, body);
      if (result is! Map) throw const ApiFailure('Invalid server response');
      return Json.from(result);
    }
    if (!configured) throw const ApiFailure('API configuration required');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.openUrl(
        method,
        Uri.parse(baseUrl).resolve(path),
      );
      req.followRedirects = false;
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      req.headers.set(HttpHeaders.acceptLanguageHeader, 'bn-BD');
      if (authenticated && _access != null) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_access');
      }
      if (file != null) {
        final bytes = file.bytes;
        if (bytes == null || bytes.length > 8 * 1024 * 1024) {
          throw const ApiFailure('File must be at most 8 MB');
        }
        final ext = file.extension?.toLowerCase() ?? '';
        final mime = {
          'jpg': 'image/jpeg',
          'jpeg': 'image/jpeg',
          'png': 'image/png',
          'webp': 'image/webp',
          'pdf': 'application/pdf',
        }[ext];
        if (mime == null) throw const ApiFailure('Unsupported file type');
        final boundary = 'partner-${Random.secure().nextInt(1 << 32)}';
        req.headers.set(
          HttpHeaders.contentTypeHeader,
          'multipart/form-data; boundary=$boundary',
        );
        final fields =
            RegExp(r'^/api/mobile/partner/services/[^/]+/images(?:/[^/]+)?$')
                .hasMatch(path)
            ? <String, String>{}
            : path == '/api/mobile/partner/public-profile/media'
            ? {'kind': type!}
            : {
                'role': role!,
                'type': type!,
                if (path == '/api/mobile/partner/documents')
                  'title': String.fromCharCodes(
                    file.name
                        .replaceAll(RegExp(r'[\r\n]'), ' ')
                        .trim()
                        .runes
                        .take(120),
                  ),
              };
        for (final entry in fields.entries) {
          req.add(
            utf8.encode(
              '--$boundary\r\nContent-Disposition: form-data; name="${entry.key}"\r\n\r\n${entry.value}\r\n',
            ),
          );
        }
        req.add(
          utf8.encode(
            '--$boundary\r\nContent-Disposition: form-data; name="file"; filename="document.$ext"\r\nContent-Type: $mime\r\n\r\n',
          ),
        );
        req.add(bytes);
        req.add(utf8.encode('\r\n--$boundary--\r\n'));
      } else if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final response = await req.close().timeout(const Duration(seconds: 40));
      final raw = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 40));
      if (response.statusCode == 204 && path.startsWith('/api/telemed/')) {
        return {};
      }
      dynamic decoded;
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        throw ApiFailure(
          'Invalid server response',
          status: response.statusCode,
        );
      }
      if (decoded is! Map) throw const ApiFailure('Invalid server response');
      if (path.startsWith('/api/telemed/')) {
        if (response.statusCode < 200 || response.statusCode >= 300) {
          // Telemed routes reply flat: { error: 'CODE', message: '...' }.
          final errorField = decoded['error'];
          throw ApiFailure(
            decoded['message']?.toString() ??
                (errorField is String ? errorField : null) ??
                'Telemedicine request failed',
            status: response.statusCode,
            code: errorField is String ? errorField : null,
          );
        }
        return Json.from(decoded);
      }
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          (path.startsWith('/api/media/')
              ? decoded['success'] != true
              : decoded['ok'] != true)) {
        final error = decoded['error'];
        if (error is Map) {
          throw ApiFailure(
            (error['message'] as String? ?? 'Request failed'),
            status: response.statusCode,
            code: error['code'] as String?,
            details: error['details'] is Map
                ? Map<String, dynamic>.from(error['details'] as Map)
                : null,
          );
        }
        throw ApiFailure(
          'Request failed',
          status: response.statusCode,
        );
      }
      final data = decoded['data'];
      if (data is List &&
          path.startsWith('/api/mobile/partner/area/children?')) {
        return {'items': data};
      }
      if (data is! Map) throw const ApiFailure('Invalid server response');
      return Json.from(data);
    } on SocketException {
      throw const ApiFailure('Network unavailable');
    } on HandshakeException {
      throw const ApiFailure('Secure connection failed');
    } on HttpException {
      throw const ApiFailure('Network unavailable');
    } on TimeoutException {
      throw const ApiFailure('Connection timed out');
    } finally {
      client.close(force: true);
    }
  }
}
