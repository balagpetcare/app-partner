import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pranidoctor_partner/features/community/community_models.dart';
import 'package:pranidoctor_partner/features/community/community_share.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const channel = MethodChannel('pranidoctor/share');
  final post = CommunityPost.fromJson(const {
    'id': 'p1',
    'bodyText': 'গরুর যত্ন',
    'authorName': 'রহিম',
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  test('hands the post text to the system share sheet', () async {
    MethodCall? sent;
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent = call;
      return true;
    });
    expect(await shareCommunityPost(post), CommunityShareResult.opened);
    expect(sent?.method, 'text');
    expect(
      (sent?.arguments as Map)['text'],
      'গরুর যত্ন\n— রহিম\nপ্রাণী ডাক্তার কমিউনিটি',
    );
  });

  test('copies the text when no share sheet opens', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => false);
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    expect(await shareCommunityPost(post), CommunityShareResult.copied);
    expect(copied, contains('গরুর যত্ন'));
  });
}
