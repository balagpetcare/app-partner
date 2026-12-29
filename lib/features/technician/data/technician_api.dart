/// The one client the technician workspace talks to.
///
/// Every call is scoped by the bearer token: no technician id, profile id or organisation id is ever sent from here,
/// because the server derives all of that from the session. A 404 from a scoped route means "not yours", which is
/// the same thing as "does not exist" — the screens treat both as "not found" on purpose.
library;

import 'dart:math';

import '../../../core/network/partner_api.dart';
import '../../semen_company/semen_company_api.dart';
import '../data/technician_models.dart';

// Every screen talks to one client and one set of models, so importing this file is enough: the json helpers, the
// models and the company stock shapes are re-exported rather than imported again at each call site.
export '../../../core/network/partner_api.dart' show Json;
export '../../semen_company/semen_company_api.dart';
export '../data/technician_models.dart';

/// A list plus whatever the server says about how complete it is.
class Paged<T> {
  const Paged({required this.items, this.total, this.truncated = false, this.extra});
  final List<T> items;
  final int? total;
  final bool truncated;
  final Json? extra;
}

class TechnicianApi {
  TechnicianApi(this._api);

  final PartnerApi _api;

  /// The underlying client, for the shared coverage picker that was written against it. Screens use the typed methods
  /// below; this exists so one widget that is already tested is not re-implemented here.
  PartnerApi get partner => _api;

  /// The company, stock and delivery routes already used by the semen company screens; the technician workspace reads
  /// the same shelf through the same client rather than a second one.
  late final SemenCompanyApi company = SemenCompanyApi(_api);

  static const _base = '/api/mobile/ai-technician';

  Future<TechnicianProfile> me() async {
    final data = await _api.request('GET', '$_base/me');
    final profile = data['profile'];
    return TechnicianProfile.fromJson(profile is Map ? Json.from(profile) : data);
  }

  /// The technician's own profile id, used only as the owner key of an offline draft. Cached after the first read so
  /// the record flow does not hit the network again just to name a storage key. Null when the profile cannot be read,
  /// and the draft is then simply not kept — a shared key would show one technician's note to another.
  Future<String?> ownerId() async {
    if (_ownerId != null) return _ownerId;
    try {
      final profile = await me();
      if (profile.id.isEmpty) return null;
      _ownerId = profile.id;
      return _ownerId;
    } catch (_) {
      return null;
    }
  }

  String? _ownerId;

  Future<TechnicianDashboard> dashboard() async =>
      TechnicianDashboard.fromJson(await _api.request('GET', '$_base/dashboard'));

  /// The whole money breakdown: today, this week, this month, the seven-day bars and the recent services.
  Future<AiEarnings> earnings() async => AiEarnings.fromJson(
    mapOf(mapOf(await _api.request('GET', '$_base/earnings'))['earnings']),
  );

  // ── requests ────────────────────────────────────────────────────────────────────────────────────────────

  /// `tab` is one of `new`, `accepted`, `ongoing`, `completed`, `cancelled`, or null for everything.
  ///
  /// `withCounts` asks the server for the totals behind each tab, for the numbers on the tab strip.
  Future<Paged<TechnicianRequest>> requests({
    String? tab,
    int limit = 30,
    int offset = 0,
    bool withCounts = false,
  }) async {
    final query = [
      if (tab != null && tab.isNotEmpty && tab != 'all') 'tab=$tab',
      'limit=$limit',
      'offset=$offset',
      if (withCounts) 'withCounts=true',
    ].join('&');
    final data = await _api.request('GET', '$_base/requests?$query');
    final counts = data['counts'];
    return Paged(
      items: [
        for (final row in rowsOf(data['items'])) TechnicianRequest.fromJson(row),
      ],
      truncated: data['truncated'] == true,
      extra: counts is Map ? Json.from(counts) : null,
    );
  }

  /// Per-tab totals, or null when the server did not send them.
  Future<RequestTabCounts?> requestCounts() async {
    final page = await requests(tab: 'all', limit: 1, withCounts: true);
    final counts = page.extra;
    return counts == null ? null : RequestTabCounts.fromJson(counts);
  }

  Future<TechnicianRequest> request(String id) async {
    final data = await _api.request('GET', '$_base/requests/${Uri.encodeComponent(id)}');
    final row = data['request'];
    return TechnicianRequest.fromJson(row is Map ? Json.from(row) : data);
  }

  Future<TechnicianRequest> accept(String id) async {
    final data = await _api.request('POST', '$_base/requests/${Uri.encodeComponent(id)}/accept');
    return TechnicianRequest.fromJson(mapOf(data['request']));
  }

  /// Declines. An open-pool request is only hidden from this technician — `dismissed` says which happened.
  Future<({bool dismissed, TechnicianRequest request})> decline(
    String id, {
    String? reason,
  }) async {
    final data = await _api.request(
      'POST',
      '$_base/requests/${Uri.encodeComponent(id)}/decline',
      body: {if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim()},
    );
    return (
      dismissed: data['dismissed'] == true,
      request: TechnicianRequest.fromJson(mapOf(data['request'])),
    );
  }

  Future<TechnicianRequest> setStatus(String id, String status) async {
    final data = await _api.request(
      'POST',
      '$_base/requests/${Uri.encodeComponent(id)}/status',
      body: {'status': status},
    );
    return TechnicianRequest.fromJson(mapOf(data['request']));
  }

  Future<({TechnicianRequest request, TechnicianRecord record})> complete(
    String id,
    RecordDraft draft,
  ) async {
    final data = await _api.request(
      'POST',
      '$_base/requests/${Uri.encodeComponent(id)}/complete',
      body: draft.toJson(),
    );
    return (
      request: TechnicianRequest.fromJson(mapOf(data['request'])),
      record: TechnicianRecord.fromJson(mapOf(data['record'])),
    );
  }

  // ── records and follow-ups ──────────────────────────────────────────────────────────────────────────────

  Future<TechnicianRecord> record(String recordId) async {
    final data = await _api.request(
      'GET',
      '$_base/records/${Uri.encodeComponent(recordId)}',
    );
    return TechnicianRecord.fromJson(mapOf(data['record']));
  }

  /// Saves one pregnancy check. `result` is `CONFIRMED`, `NOT_PREGNANT` or `UNKNOWN`; nothing is preselected.
  Future<void> savePregnancyCheck(
    String recordId, {
    required String result,
    required DateTime checkedOn,
    String? note,
  }) => _api.request(
    'POST',
    '$_base/records/${Uri.encodeComponent(recordId)}/pregnancy-check',
    body: {
      'result': result,
      'checkedOn': checkedOn.toUtc().toIso8601String(),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    },
  );

  Future<({List<FollowUpItem> items, FollowUpCounts counts, int total})> followUps({
    String bucket = 'all',
    int limit = 30,
    int offset = 0,
  }) async {
    final data = await _api.request(
      'GET',
      '$_base/followups?bucket=$bucket&limit=$limit&offset=$offset',
    );
    return (
      items: [for (final row in rowsOf(data['items'])) FollowUpItem.fromJson(row)],
      counts: FollowUpCounts.fromJson(mapOf(data['counts'])),
      total: intOf(data['total']),
    );
  }

  // ── services the technician sells ───────────────────────────────────────────────────────────────────────

  Future<List<Json>> services() async {
    final data = await _api.request('GET', '$_base/services');
    return rowsOf(data['services']);
  }

  Future<Json> createService(Json body) async =>
      mapOf(await _api.request('POST', '$_base/services', body: body));

  Future<Json> updateService(String id, Json body) async => mapOf(
    await _api.request('PATCH', '$_base/services/${Uri.encodeComponent(id)}', body: body),
  );

  Future<void> deleteService(String id) =>
      _api.request('DELETE', '$_base/services/${Uri.encodeComponent(id)}');

  Future<Json> serviceFromTemplate(Json body) async => mapOf(
    await _api.request('POST', '$_base/services/from-template', body: body),
  );

  Future<List<Json>> semenTemplates() async {
    final data = await _api.request('GET', '$_base/semen-templates');
    return rowsOf(data['templates']);
  }

  /// One approved bull's dossier. Null when the station has no approved record for it, which is a normal answer.
  Future<Json?> bull(String bullId) async {
    try {
      final data = await _api.request('GET', '$_base/bulls/${Uri.encodeComponent(bullId)}');
      return data['bull'] is Map ? mapOf(data['bull']) : null;
    } on ApiFailure catch (failure) {
      if (failure.status == 404) return null;
      rethrow;
    }
  }

  /// The technician's approved batches and the providers a batch may be reported against.
  Future<Json> semenBatches({String? providerId}) async => _api.request(
    'GET',
    '$_base/semen-batches${providerId == null ? '' : '?providerId=${Uri.encodeQueryComponent(providerId)}'}',
  );

  /// Reports a batch the technician brought themselves. It is their record until the company verifies it.
  Future<Json> reportSemenBatch(Json body) async =>
      mapOf(await _api.request('POST', '$_base/semen-batches', body: body));

  /// Puts straws on a service's own shelf — the other way a lot arrives besides a company delivery.
  Future<Json> addSemenInventoryLot(String serviceId, Json body) async => mapOf(
    await _api.request(
      'POST',
      '$_base/services/${Uri.encodeComponent(serviceId)}/semen-inventory',
      body: body,
    ),
  );

  Future<void> updateSettings({bool? acceptsEmergency}) async {
    if (acceptsEmergency == null) return;
    await _api.request(
      'PATCH',
      '$_base/settings',
      body: {'acceptsEmergency': acceptsEmergency},
    );
  }

  // ── coverage, hours and the weekly schedule ─────────────────────────────────────────────────────────────

  /// The coverage tree the shared partner picker reads: districts, what is already selected, and the server's limits.
  Future<Json> area({String role = 'AI_TECHNICIAN'}) async =>
      _api.request('GET', '/api/mobile/partner/area?role=$role');

  Future<List<Json>> areaChildren(String parentId) async {
    final data = await _api.request(
      'GET',
      '/api/mobile/partner/area/children?parentId=${Uri.encodeQueryComponent(parentId)}',
    );
    return rowsOf(data['items']);
  }

  /// Adds one district, upazila or union to the technician's approved-or-pending coverage.
  Future<void> addServiceArea(Json body) async {
    await _api.request('POST', '$_base/service-areas', body: body);
  }

  /// Saves the whole coverage set through the shared partner route, which is the path the existing picker and the
  /// coverage index were built against.
  Future<void> saveAreas(List<String> areaIds, {String role = 'AI_TECHNICIAN'}) =>
      _api.request('PUT', '/api/mobile/partner/area', body: {'areaIds': areaIds, 'role': role});

  Future<void> removeServiceArea(String areaId) =>
      _api.request('DELETE', '$_base/service-areas/${Uri.encodeComponent(areaId)}');

  /// The weekly slots the partner availability routes already keep, plus the emergency flag beside them.
  Future<List<Json>> schedule() async {
    final data = await _api.request('GET', '/api/mobile/partner/availability');
    return rowsOf(data['slots']);
  }

  Future<void> saveSchedule(List<Json> slots) =>
      _api.request('PUT', '/api/mobile/partner/availability/schedule', body: {'slots': slots});

  /// Going offline for a set number of minutes is the temporary break; zero means "until I switch it back on".
  Future<bool> setOnlineWithBreak(bool online, {int? offlineMinutes}) async {
    final data = await _api.request(
      'PUT',
      '/api/mobile/partner/availability/online',
      body: {'online': online, 'offlineMinutes': ?offlineMinutes},
    );
    final next = data['online'] is bool ? data['online'] as bool : online;
    _onlineCache = next;
    return next;
  }

  bool? _onlineCache;

  /// The partner availability record. The online flag is cached so a tab that reloads does not flicker the switch.
  Future<bool> availabilityOnline() async {
    final data = await _api.request('GET', '/api/mobile/partner/availability');
    final online = data['online'] is bool
        ? data['online'] as bool
        : data['availability'] is Map && (data['availability'] as Map)['online'] is bool
        ? (data['availability'] as Map)['online'] as bool
        : false;
    _onlineCache = online;
    return online;
  }

  bool? get cachedOnline => _onlineCache;

  Future<bool> setOnline(bool online) async {
    final data = await _api.request(
      'PUT',
      '/api/mobile/partner/availability/online',
      body: {'online': online},
    );
    final next = data['online'] is bool ? data['online'] as bool : online;
    _onlineCache = next;
    return next;
  }

  /// Opens (or finds) the farmer chat thread for a job this technician holds.
  Future<String> chatThread(String requestId) async {
    final data = await _api.request(
      'POST',
      '$_base/requests/${Uri.encodeComponent(requestId)}/chat',
    );
    return '${data['threadId']}';
  }

  /// The telemed chat routes, used as they are: the technician↔farmer thread is a direct thread there.
  Future<Json> telemed(String method, String path, [Json? body]) =>
      _api.telemedRequest(method, path, body);

  // ── reviews and notifications ───────────────────────────────────────────────────────────────────────────

  Future<List<Json>> reviews() async {
    final data = await _api.request('GET', '$_base/reviews');
    return rowsOf(data['items'] ?? data['reviews']);
  }

  Future<List<Json>> notifications() async {
    final data = await _api.request('GET', '/api/mobile/partner/notifications');
    return rowsOf(data['items'] ?? data['notifications']);
  }

  Future<void> markAllNotificationsRead() =>
      _api.request('POST', '/api/mobile/partner/notifications/read-all');

  /// The app-wide help payload. It is unguarded, which is why a technician can read it while the customer-only
  /// support-ticket routes would answer 403.
  Future<Json> supportHelp() async {
    final data = await _api.request('GET', '/api/mobile/support/help');
    return mapOf(data);
  }

  /// A client-chosen key so a retried use or write-off cannot double-count. The server stores it on the movement.
  static String idempotencyKey(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 31)}';
}
