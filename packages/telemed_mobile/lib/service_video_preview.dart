import 'package:flutter/services.dart';

/// Opens an HLS service preview in the Android media viewer.
Future<bool> openServiceVideo(Uri url) async {
  if (url.scheme != 'https' && url.scheme != 'http') return false;
  try {
    return await const MethodChannel('pranidoctor/service_video')
        .invokeMethod<bool>('open', {'url': url.toString()}) ?? false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}
