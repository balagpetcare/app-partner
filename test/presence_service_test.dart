import 'package:flutter/services.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pranidoctor_partner/core/presence/presence_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'configures the Android presence service with its declared type',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const methods = MethodChannel(
        'id.flutter/background_service/android/method',
        JSONMethodCodec(),
      );
      const events = MethodChannel(
        'id.flutter/background_service/android/event',
        JSONMethodCodec(),
      );
      MethodCall? configuration;
      messenger.setMockMethodCallHandler(methods, (call) async {
        if (call.method == 'configure') configuration = call;
        return true;
      });
      messenger.setMockMethodCallHandler(events, (_) async => null);
      FlutterBackgroundServiceAndroid.registerWith();
      addTearDown(() {
        messenger.setMockMethodCallHandler(methods, null);
        messenger.setMockMethodCallHandler(events, null);
      });

      await PresenceService.initialize();
      final args = configuration!.arguments as Map;
      expect(args['foreground_service_types'], ['specialUse']);
      expect(args['notification_channel_id'], 'pranidoctor_presence');
      expect(args['auto_start_on_boot'], false);
      expect(args['auto_start'], false);
      expect(args['is_foreground_mode'], true);
    },
  );
}
