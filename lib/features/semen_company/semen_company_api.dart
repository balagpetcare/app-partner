import 'dart:math';

import '../../core/network/partner_api.dart';

/// A semen company's invitation (or active link) to this technician.
class SemenCompanyLink {
  const SemenCompanyLink({
    required this.linkId,
    required this.organizationNameBn,
    required this.organizationNameEn,
    required this.status,
    required this.invitedAt,
    required this.visibility,
    this.internalCode,
    this.acceptedAt,
    this.endedAt,
  });

  final String linkId;
  final String organizationNameBn;
  final String organizationNameEn;
  final String status;
  final String invitedAt;
  final String? internalCode;
  final String? acceptedAt;
  final String? endedAt;

  /// Exactly what the company is allowed to see — shown before the technician accepts.
  final List<String> visibility;

  bool get isInvitation => status == 'INVITED';
  bool get isActive => status == 'ACTIVE';

  factory SemenCompanyLink.fromJson(Json json) => SemenCompanyLink(
    linkId: '${json['linkId']}',
    organizationNameBn: '${json['organizationNameBn'] ?? ''}',
    organizationNameEn: '${json['organizationNameEn'] ?? ''}',
    status: '${json['status'] ?? 'UNKNOWN'}',
    invitedAt: '${json['invitedAt'] ?? ''}',
    internalCode: json['internalCode']?.toString(),
    acceptedAt: json['acceptedAt']?.toString(),
    endedAt: json['endedAt']?.toString(),
    visibility: [
      for (final entry in (json['visibility'] as List? ?? const []))
        '$entry',
    ],
  );
}

/// One delivery of straws from a company to this technician.
class SemenCompanyIssue {
  const SemenCompanyIssue({
    required this.issueId,
    required this.batchNo,
    required this.quantityIssued,
    required this.status,
    required this.issuedAt,
    this.quantityConfirmed,
    this.bullCode,
    this.disputeReason,
    this.confirmedAt,
  });

  final String issueId;
  final String batchNo;
  final String? bullCode;
  final int quantityIssued;
  final int? quantityConfirmed;
  final String status;
  final String issuedAt;
  final String? confirmedAt;
  final String? disputeReason;

  bool get inTransit => status == 'IN_TRANSIT';

  factory SemenCompanyIssue.fromJson(Json json) => SemenCompanyIssue(
    issueId: '${json['issueId']}',
    batchNo: '${json['batchNo'] ?? ''}',
    bullCode: json['bullCode']?.toString(),
    quantityIssued: _int(json['quantityIssued']),
    quantityConfirmed: json['quantityConfirmed'] == null
        ? null
        : _int(json['quantityConfirmed']),
    status: '${json['status'] ?? 'UNKNOWN'}',
    issuedAt: '${json['issuedAt'] ?? ''}',
    confirmedAt: json['confirmedAt']?.toString(),
    disputeReason: json['disputeReason']?.toString(),
  );
}

/// One lot on the technician's own shelf, with the company that issued it.
///
/// The bull's name travels with the lot because the stock screens name the bull next to every straw, and a code
/// alone cannot be read back to a farmer who knows the bull by name.
class SemenStockLot {
  const SemenStockLot({
    required this.lotId,
    required this.onHand,
    required this.reserved,
    required this.used,
    this.batchNo,
    this.bullCode,
    this.bullNameBn,
    this.bullNameEn,
    this.expiresOn,
    this.companyNameBn,
    this.companyNameEn,
    this.batchId,
    this.minStock,
    this.isActive = true,
    this.storageNote,
    this.movements = const [],
  });

  final String lotId;
  final int onHand;
  final int reserved;
  final int used;
  final String? batchNo;
  final String? bullCode;
  final String? bullNameBn;
  final String? bullNameEn;
  final String? expiresOn;
  final String? companyNameBn;
  final String? companyNameEn;
  final String? batchId;
  final int? minStock;
  final bool isActive;
  final String? storageNote;

  /// Empty on the list endpoint; filled by the lot detail endpoint only.
  final List<SemenLotMovement> movements;

  /// The bull in one line: name and code, or whichever exists.
  String get bullLine {
    final name = (bullNameBn ?? bullNameEn)?.trim() ?? '';
    final code = bullCode?.trim() ?? '';
    if (name.isEmpty) return code;
    if (code.isEmpty) return name;
    return '$name ($code)';
  }

  bool get expired {
    final at = DateTime.tryParse(expiresOn ?? '');
    return at != null && at.isBefore(DateTime.now());
  }

  bool get usable => isActive && onHand > 0 && !expired;

  /// Why this lot cannot be chosen in the record flow, or null when it can.
  String? unusableReason(bool english) {
    if (!isActive) return english ? 'Inactive lot' : 'লটটি নিষ্ক্রিয়';
    if (expired) return english ? 'Expired' : 'মেয়াদ শেষ';
    if (onHand <= 0) return english ? 'No straws left' : 'স্ট্র নেই';
    return null;
  }

  factory SemenStockLot.fromJson(Json json) => SemenStockLot(
    lotId: '${json['lotId'] ?? json['id'] ?? ''}',
    onHand: _int(json['onHand'] ?? json['currentQuantity']),
    reserved: _int(json['reserved'] ?? json['reservedQuantity']),
    used: _int(json['used'] ?? json['usedQuantity']),
    batchNo: json['batchNo']?.toString(),
    bullCode: json['bullCode']?.toString(),
    bullNameBn: json['bullNameBn']?.toString(),
    bullNameEn: json['bullNameEn']?.toString(),
    expiresOn: json['expiresOn']?.toString(),
    companyNameBn: json['companyNameBn']?.toString(),
    companyNameEn: json['companyNameEn']?.toString(),
    batchId: json['batchId']?.toString(),
    minStock: json['minStock'] == null ? null : _int(json['minStock']),
    isActive: json['isActive'] != false,
    storageNote: json['storageNote']?.toString(),
    movements: [
      for (final row in (json['movements'] as List? ?? const []))
        SemenLotMovement.fromJson(Json.from(row as Map)),
    ],
  );
}

/// One row of a lot's ledger — what moved, how much, and what the balance became.
class SemenLotMovement {
  const SemenLotMovement({
    required this.movementId,
    required this.type,
    required this.quantityDelta,
    required this.balanceAfter,
    required this.createdAt,
    this.reason = '',
    this.referenceType,
    this.referenceId,
  });

  final String movementId;
  final String type;
  final int quantityDelta;
  final int balanceAfter;
  final String createdAt;
  final String reason;
  final String? referenceType;
  final String? referenceId;

  factory SemenLotMovement.fromJson(Json json) => SemenLotMovement(
    movementId: '${json['movementId'] ?? ''}',
    type: '${json['type'] ?? ''}',
    quantityDelta: _int(json['quantityDelta']),
    balanceAfter: _int(json['balanceAfter']),
    createdAt: '${json['createdAt'] ?? ''}',
    reason: '${json['reason'] ?? ''}',
    referenceType: json['referenceType']?.toString(),
    referenceId: json['referenceId']?.toString(),
  );
}

int _int(Object? value) => switch (value) {
  final int v => v,
  final num v => v.round(),
  final String v => int.tryParse(v) ?? 0,
  _ => 0,
};

/// One approved bull + batch a technician may use — the catalogue is the batch list, because a batch is the
/// only thing that can actually be drawn out of a shelf.
class SemenBullBatch {
  const SemenBullBatch({
    required this.batchId,
    required this.batchNo,
    required this.providerName,
    this.bullId,
    this.bullCode,
    this.bullName,
    this.expiresOn,
  });

  final String batchId;
  final String batchNo;
  final String providerName;
  final String? bullId;
  final String? bullCode;
  final String? bullName;
  final String? expiresOn;

  factory SemenBullBatch.fromJson(Json json) {
    final bull = json['bull'] is Map ? Json.from(json['bull'] as Map) : const <String, dynamic>{};
    return SemenBullBatch(
      batchId: '${json['id']}',
      batchNo: '${json['batchNo'] ?? ''}',
      providerName: '${json['providerName'] ?? ''}',
      bullId: bull['id']?.toString(),
      bullCode: bull['code']?.toString(),
      bullName: bull['name']?.toString(),
      expiresOn: json['expiresOn']?.toString(),
    );
  }
}

/// One semen company this technician may ask to work for, with whatever link already exists.
class JoinableCompany {
  const JoinableCompany({
    required this.organizationId,
    required this.nameBn,
    required this.nameEn,
    required this.linkState,
    this.shortName,
    this.address,
  });

  final String organizationId;
  final String nameBn;
  final String nameEn;
  final String? shortName;
  final String? address;

  /// `NONE` means the technician can apply now; anything else is the state of an existing link.
  final String linkState;

  bool get canApply => linkState == 'NONE';

  factory JoinableCompany.fromJson(Json json) => JoinableCompany(
    organizationId: '${json['organizationId']}',
    nameBn: '${json['nameBn'] ?? ''}',
    nameEn: '${json['nameEn'] ?? ''}',
    shortName: json['shortName']?.toString(),
    address: json['address']?.toString(),
    linkState: '${json['linkState'] ?? 'NONE'}',
  );
}

/// Partner-app client for `/api/mobile/ai-technician/company-*`.
///
/// Every call is scoped by the bearer token; the technician's profile, and therefore the links and deliveries it
/// can see, is derived on the server. Nothing here sends an organisation or technician id.
class SemenCompanyApi {
  const SemenCompanyApi(this._api);

  final PartnerApi _api;

  static const _base = '/api/mobile/ai-technician';

  Future<({List<SemenCompanyLink> items, int pending})> links() async {
    final data = await _api.request('GET', '$_base/company-links');
    return (
      items: [
        for (final row in (data['items'] as List? ?? const []))
          SemenCompanyLink.fromJson(Json.from(row as Map)),
      ],
      pending: _int(data['pending']),
    );
  }

  Future<void> respond(String linkId, {required bool accept}) => _api.request(
    'POST',
    '$_base/company-links/${Uri.encodeComponent(linkId)}/respond',
    body: {'accept': accept},
  );

  /// The companies that are open to applications. `q` matches either name or the short name.
  Future<List<JoinableCompany>> joinableCompanies({String? q}) async {
    final search = q?.trim() ?? '';
    final query = search.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(search)}';
    final data = await _api.request('GET', '$_base/joinable-companies$query');
    return [
      for (final row in (data['items'] as List? ?? const []))
        JoinableCompany.fromJson(Json.from(row as Map)),
    ];
  }

  /// Asks a company to take this technician on. The company answers from its portal; nothing is granted here.
  Future<void> applyToCompany(String organizationId, {String? note}) => _api.request(
    'POST',
    '$_base/company-links/apply',
    body: {
      'organizationId': organizationId,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    },
  );

  Future<void> endLink(String linkId, String reason) => _api.request(
    'POST',
    '$_base/company-links/${Uri.encodeComponent(linkId)}/end',
    body: {'reason': reason},
  );

  Future<({List<SemenCompanyIssue> items, int pending})> issues({
    String? status,
  }) async {
    final query = status == null ? '' : '?status=${Uri.encodeQueryComponent(status)}';
    final data = await _api.request('GET', '$_base/company-issues$query');
    return (
      items: [
        for (final row in (data['items'] as List? ?? const []))
          SemenCompanyIssue.fromJson(Json.from(row as Map)),
      ],
      pending: _int(data['pending']),
    );
  }

  Future<({String status, int quantityConfirmed})> confirmIssue(
    String issueId, {
    required int quantityConfirmed,
    String? disputeReason,
  }) async {
    final data = await _api.request(
      'POST',
      '$_base/company-issues/${Uri.encodeComponent(issueId)}/confirm',
      body: {
        'quantityConfirmed': quantityConfirmed,
        if (disputeReason != null && disputeReason.trim().isNotEmpty)
          'disputeReason': disputeReason.trim(),
      },
    );
    return (
      status: '${data['status']}',
      quantityConfirmed: _int(data['quantityConfirmed']),
    );
  }

  Future<({List<SemenStockLot> items, int totalOnHand})> stock() async {
    final data = await _api.request('GET', '$_base/company-stock');
    return (
      items: [
        for (final row in (data['items'] as List? ?? const []))
          SemenStockLot.fromJson(Json.from(row as Map)),
      ],
      totalOnHand: _int(data['totalOnHand']),
    );
  }

  /// Approved bulls and batches the technician may use — the pre-existing technician batch catalogue.
  Future<List<SemenBullBatch>> catalog() async {
    final data = await _api.request('GET', '$_base/semen-batches');
    return [
      for (final row in (data['batches'] as List? ?? const []))
        SemenBullBatch.fromJson(Json.from(row as Map)),
    ];
  }

  /// One lot with the ledger rows that built it — the detail screen's whole content in one call.
  Future<SemenStockLot> lot(String lotId) async {
    final data = await _api.request(
      'GET',
      '$_base/company-stock/${Uri.encodeComponent(lotId)}',
    );
    return SemenStockLot.fromJson(data);
  }

  /// Writes straws off the shelf. Not a use: nothing was inseminated, so no service record follows.
  /// `kind` is `DAMAGED` for straws broken or destroyed, `EXPIRED_WRITEOFF` for straws past their date.
  Future<({int onHand, int writtenOff})> damageStraws(
    String lotId, {
    required int quantity,
    required String reason,
    String kind = 'DAMAGED',
  }) async {
    final data = await _api.request(
      'POST',
      '$_base/company-stock/${Uri.encodeComponent(lotId)}/damage',
      body: {
        'quantity': quantity,
        'reason': reason.trim(),
        'kind': kind,
        'idempotencyKey':
            'damage-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 31)}',
      },
    );
    return (onHand: _int(data['onHand']), writtenOff: _int(data['writtenOff']));
  }

  /// Draws straws out of one of this technician's own lots. The lot carries the bull and the batch, so using the
  /// stock is the same act as naming them.
  Future<({int onHand, int used})> useStraws(
    String lotId, {
    required int quantity,
    required String reason,
  }) async {
    final data = await _api.request(
      'POST',
      '$_base/company-stock/${Uri.encodeComponent(lotId)}/use',
      body: {
        'quantity': quantity,
        'reason': reason.trim(),
        'idempotencyKey':
            'use-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 31)}',
      },
    );
    return (onHand: _int(data['onHand']), used: _int(data['used']));
  }
}
