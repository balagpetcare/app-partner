import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';

typedef _Request = Future<Map<String, dynamic>> Function(
  String method,
  String path, [
  Map<String, dynamic>? body,
]);

final _notifications = FlutterLocalNotificationsPlugin();
const _initialization = InitializationSettings(
  android: AndroidInitializationSettings('ic_call_notification'),
);

class TelemedCallPresence {
  static int _pages = 0;
  static bool get active => _pages > 0;
  static void enter() {
    _pages++;
    unawaited(_save());
  }

  static void leave() {
    if (_pages > 0) _pages--;
    unawaited(_save());
  }

  static Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        'telemed.callOpenAt',
        active ? DateTime.now().millisecondsSinceEpoch : 0,
      );
    } on MissingPluginException {
      // Preferences are unavailable in some test environments.
    } on PlatformException {
      // Calls remain usable if local storage is unavailable.
    }
  }

  static Future<bool> backgroundActive() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final at = prefs.getInt('telemed.callOpenAt') ?? 0;
    return at > 0 &&
        DateTime.now().millisecondsSinceEpoch - at < 2 * 60 * 60 * 1000;
  }
}

int _notificationId(String id) {
  var hash = 2166136261;
  for (final unit in id.codeUnits) {
    hash = ((hash ^ unit) * 16777619) & 0x7fffffff;
  }
  return hash;
}

/// Ignore delayed call pushes after the server's ringing window has closed.
Duration incomingCallRemaining(RemoteMessage message, DateTime now) {
  final deadline = DateTime.tryParse(message.data['expiresAt'] ?? '');
  final seconds = int.tryParse(message.data['ringSeconds'] ?? '') ?? 30;
  final limit = Duration(seconds: seconds.clamp(1, 120));
  final sent = message.sentTime;
  final end = deadline ?? (sent == null ? now.add(limit) : sent.add(limit));
  final remaining = end.difference(now);
  if (remaining <= Duration.zero) return Duration.zero;
  return remaining > limit ? limit : remaining;
}

Future<void> _showChatAlert(RemoteMessage message) async {
  // The tap has to land on the conversation itself, so the payload carries the consultation id —
  // the only id every chat endpoint accepts.
  final id = message.data['consultationId'];
  if (id is! String || id.isEmpty) return;
  await _notifications.initialize(_initialization);
  await _notifications.show(
    _notificationId('chat_$id'),
    'প্রাণী ডাক্তার',
    'নতুন বার্তা এসেছে। দেখতে অ্যাপ খুলুন।',
    const NotificationDetails(
      android: AndroidNotificationDetails(
        'pranidoctor_chat',
        'Telemedicine messages',
        importance: Importance.high,
        priority: Priority.high,
      ),
    ),
    payload: 'chat_$id',
  );
}

Future<void> _showInboxAlert(String id) async {
  await _notifications.initialize(_initialization);
  await _notifications.show(
    _notificationId(id),
    'প্রাণী ডাক্তার',
    'নতুন নোটিফিকেশন এসেছে। বিস্তারিত দেখতে অ্যাপ খুলুন।',
    const NotificationDetails(
      android: AndroidNotificationDetails(
        'pranidoctor_updates',
        'Service updates',
        importance: Importance.high,
        priority: Priority.high,
        visibility: NotificationVisibility.private,
      ),
    ),
    payload: 'inbox_$id',
  );
}

@pragma('vm:entry-point')
Future<void> telemedBackgroundMessage(RemoteMessage message) async {
  if (!Platform.isAndroid) return;
  if (message.data['type'] == 'appointment_alert') {
    final id = message.data['alertId'];
    if (id is! String || id.isEmpty) return;
    final silent = await TelemedCallPresence.backgroundActive();
    final instant = message.data['alertType'] == 'instant';
    final deadline = DateTime.tryParse(message.data['expiresAt'] ?? '');
    final remaining = deadline?.difference(DateTime.now()).inMilliseconds;
    if (remaining != null && remaining <= 0) return;
    await _notifications.initialize(_initialization);
    await _notifications.show(
      _notificationId(id),
      message.data['alertType'] == 'instant'
          ? 'জরুরি পরামর্শের অনুরোধ'
          : 'পরামর্শের সময় হয়েছে',
      'অ্যাপয়েন্টমেন্ট দেখতে অ্যাপ খুলুন।',
      NotificationDetails(
        android: AndroidNotificationDetails(
          silent
              ? 'pranidoctor_appointments_silent'
              : instant
              ? 'pranidoctor_emergency'
              : 'pranidoctor_appointments',
          silent
              ? 'Silent appointment alerts'
              : instant
              ? 'Urgent consultations'
              : 'Appointment alerts',
          importance: Importance.high,
          priority: Priority.high,
          playSound: !silent,
          enableVibration: !silent,
          audioAttributesUsage: silent
              ? AudioAttributesUsage.notification
              : AudioAttributesUsage.notificationRingtone,
          additionalFlags: silent ? null : Int32List.fromList([4]),
          timeoutAfter: instant ? (remaining ?? 600000) : 45000,
          ongoing: !silent,
          autoCancel: true,
        ),
      ),
      payload: 'appointment_$id',
    );
    return;
  }
  if (message.data['type'] == 'direct_request') {
    final thread = message.data['threadId'];
    if (thread is! String || thread.isEmpty) return;
    await _notifications.initialize(_initialization);
    await _notifications.show(
      _notificationId(thread),
      'নতুন কথোপকথনের অনুরোধ',
      'বার্তা ও কল খুলুন',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'pranidoctor_requests',
          'Conversation requests',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: 'chat_$thread',
    );
    return;
  }
  final id = message.data['callId'];
  if (id is! String || id.isEmpty) return;
  await _notifications.initialize(_initialization);
  if (message.data['type'] == 'call_ended') {
    await _notifications.cancel(_notificationId(id));
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (prefs.getString('telemed.pendingCall')?.startsWith('$id|') == true) {
      await prefs.remove('telemed.pendingCall');
    }
    return;
  }
  if (message.data['type'] != 'incoming_call') return;
  final remaining = incomingCallRemaining(message, DateTime.now());
  if (remaining == Duration.zero) return;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(
    'telemed.pendingCall',
    '$id|${DateTime.now().add(remaining).millisecondsSinceEpoch}',
  );
  await _notifications.show(
    _notificationId(id),
    'আসছে কল',
    'কল গ্রহণ করতে খুলুন',
    NotificationDetails(
      android: AndroidNotificationDetails(
        'pranidoctor_calls',
        'Incoming calls',
        channelDescription: 'Incoming PraniDoctor calls',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.call,
        // Keep incoming calls out of Android's automatic notification groups.
        // An alert grouped under a silent summary can lose its full-screen intent.
        groupKey: 'pranidoctor_call_$id',
        groupAlertBehavior: GroupAlertBehavior.all,
        visibility: NotificationVisibility.private,
        audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
        fullScreenIntent: true,
        timeoutAfter: remaining.inMilliseconds,
        ongoing: true,
        autoCancel: true,
      ),
    ),
    payload: 'call_$id',
  );
}

/// Where a tapped notification should take the user.
///
/// Every push the app shows carries an id in its payload. Without this the tap only opened the app
/// on whatever page it was last on, and the user had to find the conversation, appointment,
/// prescription or notification again by hand.
enum TelemedLinkTarget {
  /// The dashboard: the app's own home screen, with any page above it closed.
  home,
  /// The telemedicine inbox (conversation list).
  inbox,
  /// One conversation. Needs [TelemedLink.consultationId].
  chat,
  /// The appointments page, optionally focused on one consultation.
  appointments,
  /// One shared prescription or question form inside a conversation.
  chatItem,
}

/// A tapped notification, resolved to a page.
class TelemedLink {
  const TelemedLink(
    this.target, {
    this.consultationId,
    this.messageId,
    this.messageType,
  });

  final TelemedLinkTarget target;

  /// Consultation the notification is about, when the payload carries one.
  final String? consultationId;

  /// Chat message the notification is about (a question form or a prescription).
  final String? messageId;

  /// `FORM` or `RX` when [messageId] points at one; null for a plain message.
  final String? messageType;

  /// `/api/telemed/chat/conversations/:id` identifies a conversation by its id, while every other
  /// chat endpoint takes the consultation id. Only the consultation id is kept, so a link always
  /// resolves through one endpoint.
  static TelemedLink? fromPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    if (payload == 'app' || payload == 'home') {
      return const TelemedLink(TelemedLinkTarget.home);
    }
    if (payload.startsWith('chat_')) {
      final id = payload.substring(5);
      return id.isEmpty
          ? const TelemedLink(TelemedLinkTarget.inbox)
          : TelemedLink(TelemedLinkTarget.chat, consultationId: id);
    }
    if (payload.startsWith('appointment_')) {
      return const TelemedLink(TelemedLinkTarget.appointments);
    }
    // Older builds posted the conversation id here. A conversation id is not a consultation id, and
    // resolving one from the other is a round trip the tap should not wait for; the inbox is where
    // that conversation is listed.
    if (payload.startsWith('dm_')) {
      return const TelemedLink(TelemedLinkTarget.inbox);
    }
    return null;
  }

  static TelemedLink? fromData(Map<String, dynamic> data) {
    String text(String key) => data[key]?.toString() ?? '';
    switch (data['type']) {
      case 'chat_message':
        final consultation = text('consultationId');
        if (consultation.isEmpty) return const TelemedLink(TelemedLinkTarget.inbox);
        final messageId = text('messageId');
        final messageType = text('messageType');
        final item = messageType == 'FORM' || messageType == 'RX';
        return TelemedLink(
          item && messageId.isNotEmpty
              ? TelemedLinkTarget.chatItem
              : TelemedLinkTarget.chat,
          consultationId: consultation,
          messageId: messageId.isEmpty ? null : messageId,
          messageType: messageType.isEmpty ? null : messageType,
        );
      case 'direct_request':
        final thread = text('threadId');
        return thread.isEmpty
            ? const TelemedLink(TelemedLinkTarget.inbox)
            : TelemedLink(TelemedLinkTarget.chat, consultationId: thread);
      case 'appointment_alert':
        final consultation = text('consultationId');
        return TelemedLink(
          TelemedLinkTarget.appointments,
          consultationId: consultation.isEmpty ? null : consultation,
        );
      default:
        return null;
    }
  }
}

class TelemedPush {
  static final inboxRevision = ValueNotifier(0);
  static final openNotificationId = ValueNotifier<String?>(null);

  /// Set when a notification is tapped, cleared by whoever routes it. Survives being set while no
  /// page is listening yet — a tap on a signed-out app is routed once the dashboard is built.
  static final deepLink = ValueNotifier<TelemedLink?>(null);

  static void open(TelemedLink link) => deepLink.value = link;


  /// Wakes the authenticated monitor when FCM delivers a call or alert.
  static final incomingEvent = ValueNotifier(0);
  static DateTime? _callWakeUntil;
  static bool get callWakeActive =>
      _callWakeUntil?.isAfter(DateTime.now()) ?? false;
  static void finishCallWake() => _callWakeUntil = null;

  static void _wakeCall() {
    const wakeWindow = Duration(seconds: 30);
    final deadline = DateTime.now().add(wakeWindow);
    _callWakeUntil = deadline;
    incomingEvent.value++;
    unawaited(
      Future<void>.delayed(wakeWindow, () async {
        if (_callWakeUntil != deadline) return;
        _callWakeUntil = null;
        try {
          await const MethodChannel('pranidoctor/ringtone')
              .invokeMethod('clearLock');
        } catch (_) {}
      }),
    );
  }

  static bool ready = false;
  static bool registered = false;
  static bool _starting = false;
  static StreamSubscription<String>? _refresh;
  static String? _deviceKey;
  static Future<void>? _initializing;

  static Future<void> initialize(String packageName) =>
      _initializing ??= _initialize(packageName);

  static Future<void> _initialize(String packageName) async {
    if (!Platform.isAndroid) return;
    try {
      await Firebase.initializeApp(
        options: telemedFirebaseOptions(packageName),
      );
      try {
        await _notifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.createNotificationChannel(
              const AndroidNotificationChannel(
                'pranidoctor_updates',
                'Service updates',
                importance: Importance.high,
              ),
            );
      } catch (_) {
        // FCM can use the platform default channel if channel creation fails.
      }
      FirebaseMessaging.onBackgroundMessage(telemedBackgroundMessage);
      void selected(NotificationResponse response) {
        final payload = response.payload;
        if (payload == null || payload.isEmpty) return;
        if (payload.startsWith('inbox_')) {
          openNotificationId.value = payload.substring(6);
          return;
        }
        if (payload.startsWith('call_')) {
          _wakeCall();
          return;
        }
        final link = TelemedLink.fromPayload(payload);
        if (link != null) open(link);
      }

      await _notifications.initialize(
        _initialization,
        onDidReceiveNotificationResponse: selected,
      );
      final launch = await _notifications.getNotificationAppLaunchDetails();
      if (launch?.notificationResponse != null)
        selected(launch!.notificationResponse!);
      void opened(RemoteMessage message) {
        final link = TelemedLink.fromData(message.data);
        if (link != null) open(link);
        if (message.data['type'] == 'inbox_notification') {
          final id = message.data['notificationId'];
          if (id is String && id.isNotEmpty) openNotificationId.value = id;
        }
        if (message.data['type'] == 'incoming_call') {
          _wakeCall();
        }
      }

      FirebaseMessaging.onMessageOpenedApp.listen(opened);
      FirebaseMessaging.onMessage.listen((message) {
        final type = message.data['type'];
        if (type == 'inbox_notification') {
          inboxRevision.value++;
          final id = message.data['notificationId'];
          if (id is String && id.isNotEmpty) {
            unawaited(_showInboxAlert(id).catchError((Object _) {}));
          }
        }
        if (type == 'chat_message') {
          unawaited(_showChatAlert(message).catchError((Object _) {}));
        }
        if (type == 'incoming_call' ||
            type == 'call_ended' ||
            type == 'appointment_alert' ||
            type == 'direct_request') {
          incomingEvent.value++;
        }
      });
      final initial = await FirebaseMessaging.instance
          .getInitialMessage()
          .timeout(const Duration(seconds: 10), onTimeout: () => null);
      if (initial != null) opened(initial);
      ready = true;
    } catch (_) {
      ready = false;
    }
  }

  static Future<String> _key() async {
    if (_deviceKey != null) return _deviceKey!;
    final prefs = await SharedPreferences.getInstance();
    var key = prefs.getString('telemed.deviceKey');
    if (key == null) {
      final random = Random.secure();
      key = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      await prefs.setString('telemed.deviceKey', key);
    }
    return _deviceKey = key;
  }

  static Future<void> start(_Request request) async {
    await _initializing;
    if (!ready || registered || _starting) return;
    _starting = true;
    try {
      final settings = await FirebaseMessaging.instance
          .getNotificationSettings();
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional)
        return;
      try {
        await const MethodChannel('pranidoctor/ringtone')
            .invokeMethod('prepareCalls');
      } catch (_) {}
      Future<void> register(String token) async {
        await request('POST', '/api/telemed/push/register', {
          'deviceKey': await _key(),
          'pushToken': token,
          'platform': 'android',
        });
      }

      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      await register(token);
      registered = true;
      await _refresh?.cancel();
      _refresh = FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        unawaited(register(token).catchError((Object _) {}));
      });
    } catch (_) {
      // Registration is retried when alerts are enabled or the session starts.
    } finally {
      _starting = false;
    }
  }

  static Future<bool> enable(_Request request) async {
    await _initializing;
    if (!ready) return false;
    final settings = await FirebaseMessaging.instance.requestPermission();
    if (settings.authorizationStatus != AuthorizationStatus.authorized &&
        settings.authorizationStatus != AuthorizationStatus.provisional)
      return false;
    try {
      await _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestFullScreenIntentPermission();
    } catch (_) {}
    await start(request);
    return registered;
  }

  static Future<bool> notificationsAllowed() async {
    await _initializing;
    if (!ready) return false;
    try {
      final settings = await FirebaseMessaging.instance
          .getNotificationSettings();
      return settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> fullScreenAllowed() async {
    if (!Platform.isAndroid) return false;
    try {
      return await const MethodChannel('pranidoctor/ringtone')
              .invokeMethod<bool>('fullScreenAllowed') ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> stop() async {
    await _refresh?.cancel();
    _refresh = null;
    registered = false;
  }

  static Future<void> unregister(_Request request) async {
    if (!ready) return;
    await stop();
    try {
      await request('POST', '/api/telemed/push/unregister', {
        'deviceKey': await _key(),
      });
    } catch (_) {
      // Invalidate the local FCM token even when the API is unreachable.
    }
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  static Future<void> dismiss(String id) async {
    if (ready) {
      try {
        await _notifications.cancel(_notificationId(id));
      } catch (_) {}
    }
  }
}

/// Lets signed-in users explicitly enable Android call and message alerts.
class TelemedNotificationSettingsTile extends StatefulWidget {
  const TelemedNotificationSettingsTile({
    super.key,
    required this.request,
    required this.english,
  });

  final _Request request;
  final bool english;

  @override
  State<TelemedNotificationSettingsTile> createState() =>
      _TelemedNotificationSettingsTileState();
}

class _TelemedNotificationSettingsTileState
    extends State<TelemedNotificationSettingsTile>
    with WidgetsBindingObserver {
  bool? allowed;
  bool? fullScreen;
  bool busy = false;
  bool? registered;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      registered = null;
      refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> openSettings() async {
    try {
      await const MethodChannel('pranidoctor/ringtone')
          .invokeMethod<void>('notificationSettings');
    } catch (_) {}
  }

  Future<void> refresh() async {
    final result = await TelemedPush.notificationsAllowed();
    final screen = await TelemedPush.fullScreenAllowed();
    if (mounted) {
      setState(() {
        allowed = result;
        fullScreen = screen;
      });
    }
  }

  Future<void> enable() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final result = await TelemedPush.enable(widget.request);
      if (mounted) setState(() => registered = result);
      await refresh();
    } catch (_) {
      if (mounted) setState(() => registered = false);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.notifications_active_outlined),
    title: Text(
      t('টেলিমেডিসিন কল ও বার্তা', 'Telemedicine calls and messages'),
    ),
    subtitle: Text(
      registered == false
          ? t(
              'অনুমতি ও সংযোগ যাচাই করে আবার চেষ্টা করুন।',
              'Check permissions and connection, then retry.',
            )
          : allowed == null || fullScreen == null
          ? t('অনুমতি যাচাই হচ্ছে', 'Checking permission')
          : !allowed!
          ? t(
              'কল পেতে নোটিফিকেশনের অনুমতি দিন',
              'Allow notifications to receive calls',
            )
          : !fullScreen!
          ? t(
              'পূর্ণ পর্দার কলের অনুমতি চালু করুন।',
              'Enable full-screen calls in Android settings.',
            )
          : t(
              'নোটিফিকেশন ও পূর্ণ পর্দার কলের অনুমতি আছে।',
              'Notifications and full-screen calls are permitted.',
            ),
    ),
    trailing: busy
        ? const CircularProgressIndicator()
        : IconButton(
            tooltip: t(
              'অনুমতি যাচাই ও সক্রিয় করুন',
              'Configure notification permissions',
            ),
            onPressed: registered == false && allowed == false
                ? openSettings
                : enable,
            icon: const Icon(Icons.settings_outlined),
          ),
  );
}
