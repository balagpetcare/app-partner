import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Disk cache for explicitly public, versioned mobile upload URLs only.
/// Private documents and signed URLs must use their authenticated download path.
class PublicMediaCache {
  PublicMediaCache({Directory? directory, HttpClient? client})
    : _directory =
          directory ??
          Directory(
            '${Directory.systemTemp.path}${Platform.pathSeparator}pranidoctor-public-media-v1',
          ),
      _client = client ?? HttpClient();

  static final instance = PublicMediaCache();
  static const maxItemBytes = 64 * 1024 * 1024;
  static const maxDiskBytes = 128 * 1024 * 1024;
  final Directory _directory;
  final HttpClient _client;
  final _pending = <Uri, Future<Uint8List>>{};
  Future<void> _diskQueue = Future.value();

  static bool eligible(Uri uri) =>
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      !uri.hasQuery &&
      !uri.hasFragment &&
      RegExp(r'^/api/mobile/uploads/[a-zA-Z0-9_-]{1,100}$').hasMatch(uri.path);

  Future<T> _disk<T>(Future<T> Function() action) {
    final result = _diskQueue.then((_) => action());
    _diskQueue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  // Stable filename, with the complete URL checked in metadata on every hit.
  String _key(Uri uri) {
    var a = 2166136261, b = 5381;
    for (final c in utf8.encode(uri.toString())) {
      a = ((a ^ c) * 16777619) & 0xffffffff;
      b = ((b * 33) ^ c) & 0xffffffff;
    }
    return '${a.toRadixString(16)}-${b.toRadixString(16)}';
  }

  File _file(Uri uri, String ext) =>
      File('${_directory.path}${Platform.pathSeparator}${_key(uri)}.$ext');

  Future<Uint8List?> _read(Uri uri) async {
    try {
      final meta = _file(uri, 'json'), data = _file(uri, 'bin');
      if (!await meta.exists() || !await data.exists()) return null;
      final info = jsonDecode(await meta.readAsString()) as Map;
      if (info['url'] != uri.toString() ||
          (info['expires'] as int) <= DateTime.now().millisecondsSinceEpoch)
        return null;
      final size = await data.length();
      if (size <= 0 || size > maxItemBytes || size != info['size']) return null;
      final bytes = await data.readAsBytes();
      await meta.setLastModified(DateTime.now());
      return bytes;
    } on Object {
      return null;
    }
  }

  Future<void> _write(Uri uri, Uint8List bytes, Duration ttl) async {
    try {
      await _directory.create(recursive: true);
      final data = _file(uri, 'bin'), meta = _file(uri, 'json');
      // Publish metadata last so interrupted writes cannot become cache hits.
      if (await meta.exists()) await meta.delete();
      await data.writeAsBytes(bytes, flush: true);
      await meta.writeAsString(
        jsonEncode({
          'url': uri.toString(),
          'expires': DateTime.now().add(ttl).millisecondsSinceEpoch,
          'size': bytes.length,
        }),
        flush: true,
      );
      final entries = <(File, File, DateTime, int)>[];
      await for (final entity in _directory.list()) {
        if (entity is! File || !entity.path.endsWith('.json')) continue;
        final bin = File(
          '${entity.path.substring(0, entity.path.length - 5)}.bin',
        );
        if (await bin.exists()) {
          entries.add((
            entity,
            bin,
            await entity.lastModified(),
            await bin.length(),
          ));
        }
      }
      entries.sort((a, b) => a.$3.compareTo(b.$3));
      var total = entries.fold<int>(0, (n, e) => n + e.$4);
      for (final entry in entries) {
        if (total <= maxDiskBytes) break;
        await entry.$1.delete();
        await entry.$2.delete();
        total -= entry.$4;
      }
    } on FileSystemException {
      // A full or unavailable cache must never prevent a successful download.
    }
  }

  Future<Uint8List> load(Uri uri) {
    if (!eligible(uri)) throw ArgumentError('Not a public media URL');
    return _pending.putIfAbsent(uri, () async {
      try {
        final hit = await _disk(() => _read(uri));
        if (hit != null) return hit;
        final request = await _client
            .getUrl(uri)
            .timeout(const Duration(seconds: 15));
        request.followRedirects = false;
        final response = await request.close().timeout(
          const Duration(seconds: 30),
        );
        if (response.statusCode != 200) {
          await response.drain<void>();
          throw HttpException('Media unavailable', uri: uri);
        }
        if (response.contentLength > maxItemBytes) {
          await response.drain<void>();
          throw const FormatException('Media exceeds cache limit');
        }
        final builder = BytesBuilder(copy: false);
        await for (final chunk in response.timeout(
          const Duration(seconds: 45),
        )) {
          if (builder.length + chunk.length > maxItemBytes) {
            throw const FormatException('Media exceeds cache limit');
          }
          builder.add(chunk);
        }
        final bytes = builder.takeBytes();
        final control =
            response.headers
                .value(HttpHeaders.cacheControlHeader)
                ?.toLowerCase() ??
            '';
        final maxAge = RegExp(r'(?:^|,)\s*max-age=(\d+)').firstMatch(control);
        if (bytes.isNotEmpty &&
            control.split(',').any((s) => s.trim() == 'public') &&
            !control.contains('no-store') &&
            !control.contains('no-cache') &&
            !control.contains('private') &&
            maxAge != null) {
          final seconds = int.tryParse(maxAge.group(1)!) ?? 0;
          final age = int.tryParse(response.headers.value('age') ?? '') ?? 0;
          final remaining = (seconds - age).clamp(0, 86400);
          if (remaining > 0) {
            await _disk(() => _write(uri, bytes, Duration(seconds: remaining)));
          }
        }
        return bytes;
      } finally {
        _pending.remove(uri);
      }
    });
  }

  /// Returns a reusable local file for public images, documents or videos.
  /// A null result means the server did not permit storage or disk was unavailable.
  Future<File?> cachedFile(Uri uri) async {
    await load(uri);
    return _disk(() async {
      try {
        final meta = _file(uri, 'json');
        final file = _file(uri, 'bin');
        if (!await meta.exists() || !await file.exists()) return null;
        final info = jsonDecode(await meta.readAsString()) as Map;
        if (info['url'] != uri.toString() ||
            (info['expires'] as int) <= DateTime.now().millisecondsSinceEpoch ||
            await file.length() != info['size'])
          return null;
        return file;
      } on Object {
        return null;
      }
    });
  }
}

/// Falls back to Flutter's standard provider for non-cacheable URLs.
ImageProvider publicMediaImage(String url) {
  final uri = Uri.tryParse(url);
  return uri != null && PublicMediaCache.eligible(uri)
      ? PublicMediaImageProvider(uri)
      : NetworkImage(url);
}

class PublicMediaImageProvider extends ImageProvider<(Uri, int)> {
  const PublicMediaImageProvider(this.uri);
  final Uri uri;

  @override
  Future<(Uri, int)> obtainKey(ImageConfiguration configuration) async =>
      (uri, DateTime.now().millisecondsSinceEpoch ~/ 300000);

  @override
  ImageStreamCompleter loadImage((Uri, int) key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(
        codec: _codec(decode),
        scale: 1,
        debugLabel: 'Public media',
      );

  Future<ui.Codec> _codec(ImageDecoderCallback decode) async {
    final bytes = await PublicMediaCache.instance.load(uri);
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }
}
