import 'package:flutter/services.dart';

import 'community_models.dart';

/// What happened after the member tapped share.
enum CommunityShareResult { opened, copied, failed }

/// Opens the phone's own share sheet for a post. Where that is not available
/// the text is copied, and the caller says so instead of claiming a share.
Future<CommunityShareResult> shareCommunityPost(CommunityPost post) async {
  final text = communityShareText(post);
  try {
    final opened = await const MethodChannel(
      'pranidoctor/share',
    ).invokeMethod<bool>('text', {'text': text});
    if (opened == true) return CommunityShareResult.opened;
  } on MissingPluginException {
    // No native side on this platform: copy instead.
  } on PlatformException {
    // Same.
  }
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return CommunityShareResult.copied;
  } catch (_) {
    return CommunityShareResult.failed;
  }
}

/// The text other apps receive: the post, its author and where it is from.
String communityShareText(CommunityPost post) {
  final body = (post.bodyText ?? '').trim();
  final author = (post.authorName ?? '').trim();
  return [
    if (body.isNotEmpty) body,
    if (author.isNotEmpty) '— $author',
    'প্রাণী ডাক্তার কমিউনিটি',
  ].join('\n');
}
