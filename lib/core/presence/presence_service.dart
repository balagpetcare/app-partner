import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:permission_handler/permission_handler.dart';

/// Keeps the doctor's "online" presence (and therefore emergency/instant
/// availability) alive on the server even while the partner app is in the
/// background, by running the heartbeat ping inside an Android foreground
/// service with a persistent notification.
///
/// iOS has no equivalent always-on background-execution model: Apple only
/// wakes a backgrounded app occasionally and briefly. On iOS the heartbeat
/// still mainly runs while the app is foregrounded; this file does its best
/// within that platform limit (an opportunistic background run), it does
/// not simulate a guarantee Apple does not provide.
@pragma('vm:entry-point')
class PresenceService {
  PresenceService._();

  static const _channelId = 'pranidoctor_presence';
  static const _lapseChannelId = 'pranidoctor_presence_alert';
  static const _lapseChannelName = 'উপস্থিতি সতর্কতা';

  /// Call once from main(), before runApp(). Cheap, safe to call every launch.
  static Future<void> initialize() async {
    final service = FlutterBackgroundService();
    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: _onStart,
        isForegroundMode: true,
        autoStart: false,
        autoStartOnBoot: false,
        foregroundServiceTypes: const [AndroidForegroundType.specialUse],
        notificationChannelId: _channelId,
        initialNotificationTitle: 'আপনি অনলাইনে আছেন',
        initialNotificationContent: 'জরুরি ও নির্ধারিত পরামর্শের জন্য সক্রিয়',
        foregroundServiceNotificationId: 9001,
      ),
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: _onStart,
        onBackground: _onIosBackground,
      ),
    );
  }

  /// Ask for the permissions the always-online service needs. Call this right
  /// before turning the "online" toggle on. A doctor who declines can still
  /// use the app as before — just without the background guarantee, same as
  /// today.
  static Future<void> requestPermissions() async {
    if (!Platform.isAndroid) return;
    try {
      await Permission.notification.request();
      final battery = await Permission.ignoreBatteryOptimizations.status;
      if (!battery.isGranted) {
        await Permission.ignoreBatteryOptimizations.request();
      }
    } catch (_) {
      // A denied or unavailable permission must not block going online;
      // the foreground-only heartbeat still works as a fallback.
    }
  }

  static Future<void> start() async {
    final service = FlutterBackgroundService();
    if (!await service.isRunning()) {
      await service.startService();
    }
  }

  static Future<void> stop() async {
    final service = FlutterBackgroundService();
    if (await service.isRunning()) {
      service.invoke('stop');
    }
  }

  @pragma('vm:entry-point')
  static void _onStart(ServiceInstance service) async {
    const storage = FlutterSecureStorage();
    const baseUrl = String.fromEnvironment('PARTNER_API_URL');
    const heartbeatPath = '/api/mobile/partner/availability/heartbeat';
    Timer? timer;
    DateTime? lastOk;
    var notifiedLapse = false;

    Future<void> beat() async {
      if (baseUrl.isEmpty) return;
      try {
        final access = await storage.read(key: 'partner_access');
        if (access == null) return;
        final client = HttpClient();
        try {
          final req = await client.postUrl(Uri.parse('$baseUrl$heartbeatPath'));
          req.headers.set('Authorization', 'Bearer $access');
          req.headers.set('Content-Type', 'application/json');
          req.add(utf8.encode('{}'));
          final res = await req.close();
          await res.drain<void>();
          if (res.statusCode >= 200 && res.statusCode < 300) {
            lastOk = DateTime.now();
            notifiedLapse = false;
          }
        } finally {
          client.close(force: true);
        }
      } catch (_) {
        // The next tick retries; a short network gap recovers on its own.
      }
    }

    if (service is AndroidServiceInstance) {
      service.on('stop').listen((_) {
        timer?.cancel();
        service.stopSelf();
      });
    }

    await beat();
    timer = Timer.periodic(const Duration(seconds: 25), (_) async {
      await beat();
      final stale =
          lastOk == null ||
          DateTime.now().difference(lastOk!) > const Duration(minutes: 3);
      if (stale && !notifiedLapse) {
        notifiedLapse = true;
        await _notifyLapse();
      }
    });
  }

  @pragma('vm:entry-point')
  static Future<bool> _onIosBackground(ServiceInstance service) async {
    return true;
  }

  static Future<void> _notifyLapse() async {
    try {
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      await plugin.show(
        9002,
        'অ্যাপে ফিরে আসুন',
        'ইন্টারনেট সংযোগ পাওয়া যাচ্ছে না — রোগীরা আপনাকে এখন অনলাইনে দেখছেন না।',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _lapseChannelId,
            _lapseChannelName,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        // Tapping this brings the doctor to the dashboard, not to whatever page was last open.
        payload: 'app',
      );
    } catch (_) {
      // Best-effort nudge only; a failure here must not crash the service.
    }
  }
}
