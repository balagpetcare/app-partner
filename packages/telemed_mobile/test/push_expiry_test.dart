import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telemed_mobile/telemed_push.dart';

void main() {
  final now = DateTime.utc(2026, 12, 18, 12);

  test('expired call alerts do not ring', () {
    final message = RemoteMessage(data: {
      'expiresAt': now.subtract(const Duration(seconds: 1)).toIso8601String(),
      'ringSeconds': '30',
    });
    expect(incomingCallRemaining(message, now), Duration.zero);
  });

  test('remaining time follows server deadline and is bounded', () {
    final message = RemoteMessage(data: {
      'expiresAt': now.add(const Duration(seconds: 12)).toIso8601String(),
      'ringSeconds': '30',
    });
    expect(incomingCallRemaining(message, now), const Duration(seconds: 12));
    expect(
      incomingCallRemaining(
        RemoteMessage(data: {
          'expiresAt': now.add(const Duration(hours: 1)).toIso8601String(),
          'ringSeconds': '30',
        }),
        now,
      ),
      const Duration(seconds: 30),
    );
  });
}
