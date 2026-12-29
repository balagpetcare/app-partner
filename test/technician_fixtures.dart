/// Fixtures for the technician widget and golden tests.
///
/// The fake returns whatever the real routes return, shaped by hand: no live server, no clock, no randomness, and no
/// value copied from the design mock. Every number here is deliberately round and obviously made up, so a screenshot
/// that shows one is a screenshot of the fixture, not of a claim about the backend.
library;

import 'package:pranidoctor_partner/core/network/partner_api.dart';

/// What the fake should refuse, so the error state can be photographed and tested.
enum FakeFailure { none, server, notFound }

class FakeTechApi extends PartnerApi {
  FakeTechApi({
    this.failure = FakeFailure.none,
    this.empty = false,
    this.openRequest = false,
    this.detailStatus = 'ACCEPTED',
  });

  final FakeFailure failure;

  /// Every list comes back empty and every count is zero.
  final bool empty;

  /// The request detail is an open pool request: no farmer name, no address, still waiting for an accept.
  final bool openRequest;

  /// The status the request detail reports for a request that is already this technician's.
  final String detailStatus;

  /// Paths the screens asked for, in order, for tests that assert what was called.
  final List<String> calls = [];

  @override
  bool get configured => true;

  @override
  Future<bool> restore() async => false;

  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    Object? file,
    String? role,
    String? type,
  }) async {
    calls.add('$method $path');
    if (failure == FakeFailure.server) {
      throw const ApiFailure('সার্ভারে সমস্যা হয়েছে।', status: 500, code: 'SERVER_ERROR');
    }
    if (failure == FakeFailure.notFound) {
      throw const ApiFailure('পাওয়া যায়নি।', status: 404, code: 'NOT_FOUND');
    }
    final payload = _route(method, path);
    // The real client unwraps `{ok, data}` for mobile routes and returns telemed replies flat; the fake answers in the
    // same shape so a screen reading `data['items']` sees what the server would have sent.
    if (path.startsWith('/api/telemed/')) return payload;
    final data = payload['data'];
    return data is Map ? Json.from(data) : payload;
  }

  Json _route(String method, String path) {
    final route = path.split('?').first;
    if (route == '/api/mobile/ai-technician/dashboard') return {'ok': true, 'data': dashboard};
    if (route == '/api/mobile/ai-technician/me') {
      return {
        'ok': true,
        'data': {'profile': summary['profile']},
      };
    }
    if (route == '/api/mobile/ai-technician/earnings') {
      return {
        'ok': true,
        'data': {'earnings': earnings},
      };
    }
    if (route == '/api/mobile/ai-technician/requests') {
      final tab = Uri.parse('http://x$path').queryParameters['tab'];
      final rows = switch (tab) {
        'new' => empty ? const <Json>[] : [requestJson(open: true)],
        'ongoing' => empty ? const <Json>[] : [requestJson(status: 'ON_THE_WAY')],
        'accepted' => empty ? const <Json>[] : [requestJson(status: 'ACCEPTED')],
        'completed' => empty ? const <Json>[] : [requestJson(status: 'COMPLETED')],
        _ => empty
            ? const <Json>[]
            : [requestJson(open: true), requestJson(status: 'ON_THE_WAY')],
      };
      return {
        'ok': true,
        'data': {
          'items': rows,
          'truncated': false,
          'counts': {
            'new': empty ? 0 : 1,
            'accepted': empty ? 0 : 1,
            'ongoing': empty ? 0 : 1,
            'completed': empty ? 0 : 1,
            'cancelled': 0,
            'all': empty ? 0 : 4,
          },
        },
      };
    }
    if (route.startsWith('/api/mobile/ai-technician/requests/')) {
      return {
        'ok': true,
        'data': {
          'request': openRequest
              ? requestJson(open: true)
              : requestJson(status: detailStatus),
        },
      };
    }
    if (route == '/api/mobile/ai-technician/followups') {
      return {
        'ok': true,
        'data': {
          'items': empty ? const <Json>[] : followUps,
          'counts': {
            'overdue': empty ? 0 : 1,
            'today': empty ? 0 : 1,
            'upcoming': empty ? 0 : 1,
            'done': empty ? 0 : 1,
          },
          'total': empty ? 0 : 4,
        },
      };
    }
    if (route.startsWith('/api/mobile/ai-technician/records/')) {
      return {'ok': true, 'data': {'record': record}};
    }
    if (route == '/api/mobile/ai-technician/services') {
      return {
        'ok': true,
        'data': {
          'services': empty ? const <Json>[] : [
            {
              'id': 'svc-1',
              'title': 'কৃত্রিম প্রজনন',
              'animalType': 'CATTLE',
              'breedOrSemenType': 'ক্রসব্রিড',
              'status': 'APPROVED',
              'isAvailable': true,
              'basePrice': '1200',
              'semenPrice': '900',
              'aiServiceCharge': '300',
              'visitFee': '100',
            },
            {
              'id': 'svc-2',
              'title': 'ভ্রূণ পরীক্ষা',
              'animalType': 'CATTLE',
              'status': 'PENDING',
              'isAvailable': false,
              'basePrice': '500',
            },
          ],
        },
      };
    }
    if (route == '/api/mobile/ai-technician/semen-templates') {
      return {
        'ok': true,
        'data': {
          'templates': empty ? const <Json>[] : [
            {
              'id': 'tpl-1',
              'internalName': 'টেমপ্লেট এক',
              'animalType': 'CATTLE',
              'defaultBasePrice': '900',
              'semenProvider': {'name': 'প্রদানকারী'},
            },
          ],
        },
      };
    }
    if (route == '/api/mobile/ai-technician/semen-batches') {
      return {
        'ok': true,
        'data': {
          'batches': empty ? const <Json>[] : [
            {
              'id': 'batch-1',
              'batchNo': 'B-100',
              'providerName': 'প্রদানকারী',
              'expiresOn': '2027-06-30',
              'bull': {'code': 'BC-1', 'name': 'ষাঁড় এক'},
            },
          ],
        },
      };
    }
    if (route == '/api/mobile/ai-technician/company-links') {
      return {
        'ok': true,
        'data': {
          'items': empty ? const <Json>[] : [
            {
              'linkId': 'link-1',
              'organizationNameBn': 'কোম্পানি এক',
              'organizationNameEn': 'Company One',
              'status': 'ACTIVE',
              'invitedAt': '2026-12-01T04:00:00.000Z',
              'visibility': ['STOCK', 'USAGE'],
            },
          ],
        },
      };
    }
    if (route == '/api/mobile/ai-technician/joinable-companies') {
      return {
        'ok': true,
        'data': {
          'items': empty ? const <Json>[] : [
            {
              'organizationId': 'org-2',
              'nameBn': 'কোম্পানি দুই',
              'nameEn': 'Company Two',
              'linkState': 'NONE',
            },
          ],
        },
      };
    }
    if (route == '/api/mobile/ai-technician/company-issues') {
      return {
        'ok': true,
        'data': {
          'items': empty ? const <Json>[] : [
            {
              'issueId': 'issue-1',
              'batchNo': 'B-100',
              'bullCode': 'BC-1',
              'quantityIssued': 10,
              'status': 'IN_TRANSIT',
              'issuedAt': '2026-12-22T04:00:00.000Z',
            },
          ],
        },
      };
    }
    if (route == '/api/mobile/ai-technician/company-stock') {
      return {
        'ok': true,
        'data': {'items': empty ? const <Json>[] : [lot, expiredLot]},
      };
    }
    if (route.startsWith('/api/mobile/ai-technician/company-stock/')) {
      return {
        'ok': true,
        'data': {
          'lot': {...lot, 'movements': movements},
        },
      };
    }
    if (route == '/api/mobile/ai-technician/notifications' ||
        route == '/api/mobile/partner/notifications') {
      return {
        'ok': true,
        'data': {
          'items': empty ? const <Json>[] : notifications,
        },
      };
    }
    if (route == '/api/mobile/ai-technician/reviews') {
      return {
        'ok': true,
        'data': {'items': const <Json>[]},
      };
    }
    if (route == '/api/mobile/partner/availability') {
      return {
        'ok': true,
        'data': {
          'online': true,
          'withinSchedule': true,
          'emergencyEnabled': true,
          'canDoEmergency': true,
          'slots': [
            {'weekday': 0, 'startMinute': 480, 'endMinute': 1140},
            {'weekday': 1, 'startMinute': 480, 'endMinute': 1140},
          ],
        },
      };
    }
    if (route == '/api/mobile/partner/area') {
      return {
        'ok': true,
        'data': {
          'role': 'AI_TECHNICIAN',
          'roles': ['AI_TECHNICIAN'],
          'pending': null,
          'profileActive': true,
          'limits': {'districts': 6, 'upazilas': 12},
          'selected': [
            {'id': 'upa-1', 'type': 'UPAZILA', 'name': 'Sadar', 'nameBn': 'সদর', 'parentId': null},
          ],
          'districts': [
            {'id': 'dis-1', 'name': 'District One', 'nameBn': 'জেলা এক'},
          ],
        },
      };
    }
    if (route == '/api/telemed/chat/consultations/dm_1/conversation') {
      return {
        'id': 'conv-1',
        'consultationId': 'dm_1',
        'lastSeq': 2,
        'readUpTo': 2,
        'status': 'ACCEPTED',
        'canMessage': true,
        'callsConfigured': false,
        'peer': {'displayName': 'খামারি এক'},
      };
    }
    if (route.startsWith('/api/telemed/chat/conversations/')) {
      return {'messages': empty ? const <Json>[] : messages};
    }
    if (route == '/api/mobile/support/help') {
      return {
        'ok': true,
        'data': {
          'faq': const <Json>[],
          'contact': {
            'phone': '0000000000',
            'whatsapp': null,
            'email': empty ? null : 'help@example.test',
          },
          'quickActions': const <Json>[],
        },
      };
    }
    return {'ok': true, 'data': <String, dynamic>{}};
  }

  // ── fixtures ────────────────────────────────────────────────────────────────────────────────────────────

  Json get summary => {
    'primaryRole': 'AI_TECHNICIAN',
    'profiles': [
      {'role': 'AI_TECHNICIAN', 'status': 'APPROVED'},
    ],
    'user': {'id': 'user-1'},
    'profileStatus': 'PUBLISHED',
    'isPublished': true,
    'providerStatus': 'ACTIVE',
    'acceptsEmergency': true,
    'acceptsEmergencyWork': true,
    'todayRequestsCount': 2,
    'pendingRequestsCount': 3,
    'completedServicesCount': 9,
    'totalEarningsBdt': '0',
    'ratingAverage': 4.8,
    'ratingCount': 37,
    'recentReviews': const <Json>[],
    'activeServices': [
      {
        'id': 'svc-1',
        'title': 'কৃত্রিম প্রজনন',
        'animalType': 'CATTLE',
        'status': 'ACTIVE',
        'isAvailable': true,
        'basePrice': '1200',
      },
    ],
    'profile': {
      'id': 'tech-1',
      'displayName': 'পরীক্ষা কর্মী',
      'photoUrl': null,
      'documents': [
        {'id': 'doc-1', 'type': 'NID', 'reviewStatus': 'APPROVED'},
      ],
      'divisionCoverageAreas': [
        {'id': 'area-1', 'district': 'জেলা এক', 'upazila': 'সদর'},
      ],
    },
    'aiEarnings': earnings,
  };

  Json get dashboard => {
    ...summary,
    'profileStatus': 'PUBLISHED',
    'isPublished': true,
    'providerStatus': 'ACTIVE',
  };

  Json get earnings => {
    'perServiceFeeBdt': 50,
    'perServiceFeePercent': null,
    'monthlyFeeBdt': 1500,
    'monthlyFeeDueBdt': 1500,
    'waiverTarget': 60,
    'waiverRemaining': 12,
    'waiverReached': false,
    'todayCompleted': 2,
    'weekCompleted': 5,
    'monthCompleted': 48,
    'todayCashReceivedBdt': 2400,
    'weekCashReceivedBdt': 6000,
    'monthCashReceivedBdt': 57600,
    'monthDueBdt': 1200,
    'today': {'completedCount': 2, 'collectedBdt': 2400, 'dueBdt': 0},
    'week': {'completedCount': 5, 'collectedBdt': 6000, 'dueBdt': 0},
    'month': {'completedCount': 48, 'collectedBdt': 57600, 'dueBdt': 1200},
    'daily': [
      for (var day = 0; day < 7; day++)
        {
          'date': '2026-12-${(17 + day).toString().padLeft(2, '0')}',
          'completedCount': day,
          'collectedBdt': day * 1200,
        },
    ],
    'recent': [
      {
        'requestId': 'req-1',
        'recordId': 'rec-1',
        'serviceDate': '2026-12-23T04:00:00.000Z',
        'animalName': 'গরু এক',
        'finalFeeBdt': 1200,
        'paymentStatus': 'CASH_PAID',
      },
    ],
  };

  Json requestJson({bool open = false, String status = 'PENDING'}) => {
    'id': 'req-1',
    'status': status,
    'animalType': 'CATTLE',
    'breed': 'ক্রসব্রিড',
    'animalAge': '3',
    'district': 'জেলা এক',
    'upazila': 'সদর',
    'unionOrArea': 'ইউনিয়ন এক',
    'addressDetail': open ? null : 'বাড়ি ১, রাস্তা ২',
    'farmerDisplayName': open ? null : 'খামারি এক',
    'animalName': 'গরু এক',
    'isEmergency': false,
    'paymentStatus': 'UNPAID',
    'estimatedFee': '1300',
    'createdAt': '2026-12-23T03:00:00.000Z',
    'locationRevealed': !open,
    'recordId': status == 'COMPLETED' ? 'rec-1' : null,
    'service': {
      'id': 'svc-1',
      'title': 'কৃত্রিম প্রজনন',
      'animalType': 'CATTLE',
      'semenPrice': '900',
      'aiServiceCharge': '300',
      'visitFee': '100',
    },
  };

  List<Json> get followUps => [
    {
      'recordId': 'rec-1',
      'requestId': 'req-1',
      'animalName': 'গরু এক',
      'animalType': 'CATTLE',
      'farmerDisplayName': 'খামারি এক',
      'district': 'জেলা এক',
      'upazila': 'সদর',
      'bullCode': 'BC-1',
      'bullNameBn': 'ষাঁড় এক',
      'serviceDate': '2026-12-01T04:00:00.000Z',
      'pregnancyCheckDate': '2026-12-20T04:00:00.000Z',
      'result': null,
    },
    {
      'recordId': 'rec-2',
      'requestId': 'req-2',
      'animalName': 'গরু দুই',
      'animalType': 'CATTLE',
      'farmerDisplayName': 'খামারি দুই',
      'district': 'জেলা এক',
      'upazila': 'সদর',
      'bullCode': 'BC-2',
      'bullNameBn': 'ষাঁড় দুই',
      'serviceDate': '2026-12-05T04:00:00.000Z',
      'pregnancyCheckDate': null,
      'result': null,
    },
    {
      'recordId': 'rec-3',
      'requestId': 'req-3',
      'animalName': null,
      'animalType': 'CATTLE',
      'farmerDisplayName': null,
      'district': 'জেলা এক',
      'upazila': 'সদর',
      'bullCode': null,
      'bullNameBn': null,
      'serviceDate': '2026-12-10T04:00:00.000Z',
      'pregnancyCheckDate': '2026-12-23T04:00:00.000Z',
      'result': null,
    },
  ];

  Json get record => {
    'id': 'rec-1',
    'aiServiceRequestId': 'req-1',
    'serviceDate': '2026-12-01T04:00:00.000Z',
    'animalType': 'CATTLE',
    'serviceNote': 'পরীক্ষা নোট',
    'paymentStatus': 'CASH_PAID',
    'breedOrSemenType': 'ক্রসব্রিড',
    'semenBatchNo': 'B-100',
    'bullCode': 'BC-1',
    'bullNameBn': 'ষাঁড় এক',
    'strawCount': 2,
    'totalFee': '1200',
    'pregnancyCheckDate': '2026-12-20T04:00:00.000Z',
    'pregnancyChecks': const <Json>[],
  };

  Json get lot => {
    'lotId': 'lot-1',
    'onHand': 12,
    'reserved': 1,
    'used': 4,
    'batchNo': 'B-100',
    'bullCode': 'BC-1',
    'bullNameBn': 'ষাঁড় এক',
    'expiresOn': '2027-06-30',
    'companyNameBn': 'কোম্পানি এক',
    'minStock': 5,
    'isActive': true,
    'storageNote': 'নাইট্রোজেন ট্যাংকে',
  };

  Json get expiredLot => {
    'lotId': 'lot-2',
    'onHand': 0,
    'reserved': 0,
    'used': 8,
    'batchNo': 'B-200',
    'bullCode': 'BC-2',
    'bullNameBn': 'ষাঁড় দুই',
    'expiresOn': '2026-01-01',
    'isActive': true,
  };

  List<Json> get movements => [
    {
      'movementId': 'mv-2',
      'type': 'USED',
      'quantityDelta': -2,
      'balanceAfter': 12,
      'createdAt': '2026-12-01T04:00:00.000Z',
      'reason': 'সেবায় ব্যবহৃত',
    },
    {
      'movementId': 'mv-1',
      'type': 'ISSUE_IN',
      'quantityDelta': 18,
      'balanceAfter': 14,
      'createdAt': '2026-11-20T04:00:00.000Z',
      'reason': 'কোম্পানির ডেলিভারি',
    },
  ];

  List<Json> get notifications => [
    {
      'id': 'not-1',
      'title': 'নতুন অনুরোধ',
      'body': 'একটি নতুন প্রজনন অনুরোধ এসেছে।',
      'createdAt': '2026-12-23T04:00:00.000Z',
      'readAt': null,
      'metadataJson': {'recordId': 'rec-1'},
    },
    {
      'id': 'not-2',
      'title': 'স্টক কম',
      'body': 'একটি লটে স্ট্র কমে এসেছে।',
      'createdAt': '2026-12-22T04:00:00.000Z',
      'readAt': '2026-12-22T05:00:00.000Z',
      'metadataJson': {'lotId': 'lot-1'},
    },
  ];

  List<Json> get messages => [
    {
      'seq': 1,
      'text': 'আসসালামু আলাইকুম',
      'createdAt': '2026-12-23T04:00:00.000Z',
      'mine': true,
    },
    {
      'seq': 2,
      'text': 'ওয়া আলাইকুম',
      'createdAt': '2026-12-23T04:01:00.000Z',
      'mine': false,
    },
  ];
}
