import 'package:flutter_test/flutter_test.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pranidoctor_partner/core/location/doctor_location_sync.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';

class _LocationApi extends PartnerApi {
  bool enabled = false, active = true;
  final calls = <(String, Json?)>[];
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    calls.add((method, body));
    if (method == 'GET') return {'enabled': enabled, 'active': active};
    if (method == 'PUT') enabled = body!['enabled'] == true;
    return {};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = DoctorLocationSync.channel;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final nativeCalls = <String>[];
  setUp(() {
    nativeCalls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      nativeCalls.add(call.method);
      return {'lat': 23.8, 'lng': 90.4};
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  test('opening never prompts or shares without consent', () async {
    final api = _LocationApi();
    await DoctorLocationSync(api).syncOnOpen();
    expect(nativeCalls, isEmpty);
    expect(api.calls.map((c) => c.$1), ['GET']);
  });
  test('opening shares a foreground fix after consent and approval', () async {
    final api = _LocationApi()..enabled = true;
    await DoctorLocationSync(api).syncOnOpen();
    expect(nativeCalls, ['currentIfGranted']);
    expect(api.calls.last.$1, 'POST');
    expect(api.calls.last.$2, {'lat': 23.8, 'lng': 90.4});
  });
  test('revocation does not request device location', () async {
    final api = _LocationApi()..enabled = true;
    await DoctorLocationSync(api).enable(false);
    expect(nativeCalls, isEmpty);
    expect(api.calls.single.$1, 'PUT');
    expect(api.calls.single.$2, {'enabled': false});
  });
}
