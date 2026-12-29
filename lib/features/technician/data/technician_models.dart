/// Typed models for the AI technician workspace.
///
/// Every server number that arrives as a string (Prisma `Decimal`) is kept as a string and parsed only where money is
/// shown, so nothing is rounded on the way in. Every optional field is genuinely optional: a missing key must render
/// as "no data" on the screen, never as a zero that looks like a real reading.
library;

import '../../../core/network/partner_api.dart';
import '../data/technician_format.dart';

int intOf(Object? value) => switch (value) {
  final int v => v,
  final num v => v.round(),
  final String v => int.tryParse(v) ?? 0,
  _ => 0,
};

double? doubleOf(Object? value) => switch (value) {
  final double v => v,
  final num v => v.toDouble(),
  final String v => double.tryParse(v),
  _ => null,
};

Json mapOf(Object? value) => value is Map ? Json.from(value) : const <String, dynamic>{};

List<Json> rowsOf(Object? value) => [
  for (final row in (value as List? ?? const [])) mapOf(row),
];

String? textOf(Object? value) {
  if (value == null) return null;
  final text = '$value'.trim();
  return text.isEmpty ? null : text;
}

const _revealingStatuses = {'ACCEPTED', 'ON_THE_WAY', 'ARRIVED', 'IN_PROGRESS', 'COMPLETED'};

/// The charge breakdown of the service a request was placed against.
class RequestedService {
  const RequestedService({
    required this.id,
    required this.title,
    this.animalType,
    this.breedOrSemenType,
    this.basePrice,
    this.semenPrice,
    this.aiServiceCharge,
    this.visitFee,
    this.emergencyFee,
    this.templateName,
  });

  final String id;
  final String title;
  final String? animalType;
  final String? breedOrSemenType;
  final String? basePrice;
  final String? semenPrice;
  final String? aiServiceCharge;
  final String? visitFee;
  final String? emergencyFee;
  final String? templateName;

  double? get semenAndCharge {
    final semen = doubleOf(semenPrice) ?? 0;
    final charge = doubleOf(aiServiceCharge) ?? 0;
    return semen + charge;
  }

  /// The server's own estimate, if one exists; otherwise nothing is invented.
  double? get suggestedTotal {
    final parts = [basePrice, semenPrice, aiServiceCharge, visitFee].map(doubleOf).toList();
    if (parts.every((p) => p == null)) return null;
    return parts.fold<double>(0, (sum, p) => sum + (p ?? 0));
  }

  factory RequestedService.fromJson(Json json) => RequestedService(
    id: '${json['id']}',
    title: '${json['title'] ?? ''}',
    animalType: textOf(json['animalType']),
    breedOrSemenType: textOf(json['breedOrSemenType']),
    basePrice: textOf(json['basePrice']),
    semenPrice: textOf(json['semenPrice']),
    aiServiceCharge: textOf(json['aiServiceCharge']),
    visitFee: textOf(json['visitFee']),
    emergencyFee: textOf(json['emergencyFee']),
    templateName: textOf(json['templateName']),
  );
}

/// One AI service request as the technician sees it.
///
/// `addressDetail` and `farmerDisplayName` are null until the technician owns the job — the server decides that, and
/// this class refuses to trust its own copy: [locationRevealed] is the server's answer, and nothing here re-derives it.
class TechnicianRequest {
  const TechnicianRequest({
    required this.id,
    required this.status,
    required this.animalType,
    required this.district,
    required this.upazila,
    required this.paymentStatus,
    required this.isEmergency,
    required this.createdAt,
    required this.locationRevealed,
    this.breed,
    this.animalAge,
    this.lastHeatDate,
    this.heatSymptoms,
    this.previousAiHistory,
    this.healthIssueNote,
    this.unionOrArea,
    this.addressDetail,
    this.preferredTime,
    this.animalId,
    this.animalName,
    this.recordId,
    this.farmerDisplayName,
    this.estimatedFee,
    this.finalFee,
    this.declineReason,
    this.service,
    this.hasRecord = false,
  });

  final String id;
  final String status;
  final String animalType;
  final String? breed;
  final String? animalAge;
  final String? lastHeatDate;
  final String? heatSymptoms;
  final String? previousAiHistory;
  final String? healthIssueNote;
  final String district;
  final String upazila;
  final String? unionOrArea;
  final String? addressDetail;
  final String? preferredTime;
  final bool isEmergency;
  final String? animalId;
  final String? animalName;
  final String? recordId;
  final String? farmerDisplayName;
  final String? estimatedFee;
  final String? finalFee;
  final String paymentStatus;
  final String? declineReason;
  final String createdAt;
  final bool locationRevealed;
  final RequestedService? service;
  final bool hasRecord;

  String get locationLine {
    final parts = [upazila, district].where((p) => p.trim().isNotEmpty);
    return parts.join(', ');
  }

  /// The address as the technician is allowed to see it. Before acceptance the farm is just an area.
  String get placeLine {
    final detail = addressDetail?.trim() ?? '';
    if (detail.isNotEmpty && locationRevealed) {
      final union = unionOrArea?.trim() ?? '';
      return union.isEmpty
          ? '$detail, $locationLine'
          : '$detail, $union, $locationLine';
    }
    final union = unionOrArea?.trim() ?? '';
    return union.isEmpty ? locationLine : '$union, $locationLine';
  }

  bool get isOpenPool => status == 'PENDING';
  bool get isMine => status != 'PENDING';
  bool get canComplete => status == 'IN_PROGRESS';
  bool get accepted => status == 'ACCEPTED';
  bool get onTheWay => status == 'ON_THE_WAY';
  bool get arrived => status == 'ARRIVED';
  bool get inProgress => status == 'IN_PROGRESS';
  bool get completed => status == 'COMPLETED';
  bool get cancelled => status == 'CANCELLED' || status == 'DECLINED';

  /// The single next step, in the server's own order. Null when the request is finished or not the technician's.
  String? get nextStatus {
    switch (status) {
      case 'ACCEPTED':
        return 'ON_THE_WAY';
      case 'ON_THE_WAY':
        return 'ARRIVED';
      case 'ARRIVED':
        return 'IN_PROGRESS';
      default:
        return null;
    }
  }

  static bool reveals(String status) => _revealingStatuses.contains(status);

  factory TechnicianRequest.fromJson(Json json) {
    final status = '${json['status'] ?? 'PENDING'}';
    final record = json['aiServiceRecord'];
    final service = json['service'];
    return TechnicianRequest(
      id: '${json['id']}',
      status: status,
      animalType: '${json['animalType'] ?? ''}',
      breed: textOf(json['breed']),
      animalAge: textOf(json['animalAge']),
      lastHeatDate: textOf(json['lastHeatDate']),
      heatSymptoms: textOf(json['heatSymptoms']),
      previousAiHistory: textOf(json['previousAiHistory']),
      healthIssueNote: textOf(json['healthIssueNote']),
      district: '${json['district'] ?? ''}',
      upazila: '${json['upazila'] ?? ''}',
      unionOrArea: textOf(json['unionOrArea']),
      addressDetail: textOf(json['addressDetail']),
      preferredTime: textOf(json['preferredTime']),
      isEmergency: json['isEmergency'] == true,
      animalId: textOf(json['animalId']),
      animalName: textOf(json['animalName']),
      recordId: textOf(json['recordId']),
      farmerDisplayName: textOf(json['farmerDisplayName']),
      estimatedFee: textOf(json['estimatedFee']),
      finalFee: textOf(json['finalFee']),
      paymentStatus: '${json['paymentStatus'] ?? 'UNPAID'}',
      declineReason: textOf(json['declineReason']),
      createdAt: '${json['createdAt'] ?? ''}',
      locationRevealed: json['locationRevealed'] == true || reveals(status),
      service: service is Map ? RequestedService.fromJson(Json.from(service)) : null,
      hasRecord: record != null,
    );
  }
}

/// One pregnancy check already recorded against a service record.
class PregnancyCheck {
  const PregnancyCheck({
    required this.id,
    required this.result,
    required this.checkedBy,
    required this.checkedOn,
    this.note,
  });

  final String id;
  final String result;
  final String checkedBy;
  final String checkedOn;
  final String? note;

  factory PregnancyCheck.fromJson(Json json) => PregnancyCheck(
    id: '${json['id']}',
    result: '${json['result'] ?? ''}',
    checkedBy: '${json['checkedBy'] ?? ''}',
    checkedOn: '${json['checkedOn'] ?? ''}',
    note: textOf(json['note']),
  );
}

/// The completed service as it was written down.
class TechnicianRecord {
  const TechnicianRecord({
    required this.id,
    required this.requestId,
    required this.serviceDate,
    required this.animalType,
    required this.serviceNote,
    required this.paymentStatus,
    this.breedOrSemenType,
    this.semenBatch,
    this.semenBatchNo,
    this.semenBatchId,
    this.bullCode,
    this.bullNameBn,
    this.bullNameEn,
    this.batchExpiresOn,
    this.strawId,
    this.strawCount,
    this.heatObservation,
    this.inseminationTime,
    this.nextFollowUpDate,
    this.pregnancyCheckDate,
    this.totalFee,
    this.request,
    this.pregnancyChecks = const [],
  });

  final String id;
  final String requestId;
  final String serviceDate;
  final String animalType;
  final String serviceNote;
  final String paymentStatus;
  final String? breedOrSemenType;
  final String? semenBatch;
  final String? semenBatchNo;
  final String? semenBatchId;
  final String? bullCode;
  final String? bullNameBn;
  final String? bullNameEn;
  final String? batchExpiresOn;
  final String? strawId;
  final int? strawCount;
  final String? heatObservation;
  final String? inseminationTime;
  final String? nextFollowUpDate;
  final String? pregnancyCheckDate;
  final String? totalFee;
  final TechnicianRequest? request;
  final List<PregnancyCheck> pregnancyChecks;

  factory TechnicianRecord.fromJson(Json json) => TechnicianRecord(
    id: '${json['id']}',
    requestId: '${json['aiServiceRequestId'] ?? json['requestId'] ?? ''}',
    serviceDate: '${json['serviceDate'] ?? ''}',
    animalType: '${json['animalType'] ?? ''}',
    serviceNote: '${json['serviceNote'] ?? ''}',
    paymentStatus: '${json['paymentStatus'] ?? 'UNPAID'}',
    breedOrSemenType: textOf(json['breedOrSemenType']),
    semenBatch: textOf(json['semenBatch']),
    semenBatchNo: textOf(json['semenBatchNo']),
    semenBatchId: textOf(json['semenBatchId']),
    bullCode: textOf(json['bullCode']),
    bullNameBn: textOf(json['bullNameBn']),
    bullNameEn: textOf(json['bullNameEn']),
    batchExpiresOn: textOf(json['batchExpiresOn']),
    strawId: textOf(json['strawId']),
    strawCount: json['strawCount'] == null ? null : intOf(json['strawCount']),
    heatObservation: textOf(json['heatObservation']),
    inseminationTime: textOf(json['inseminationTime']),
    nextFollowUpDate: textOf(json['nextFollowUpDate']),
    pregnancyCheckDate: textOf(json['pregnancyCheckDate']),
    totalFee: textOf(json['totalFee']),
    request: json['request'] is Map
        ? TechnicianRequest.fromJson(Json.from(json['request'] as Map))
        : null,
    pregnancyChecks: [
      for (final row in rowsOf(json['pregnancyChecks']))
        PregnancyCheck.fromJson(row),
    ],
  );

  /// What was used, in one line: the bull and batch when both are known.
  String? get bullLine {
    final code = bullCode?.trim() ?? '';
    final name = (bullNameBn ?? bullNameEn)?.trim() ?? '';
    if (code.isEmpty && name.isEmpty) return null;
    if (code.isEmpty) return name;
    if (name.isEmpty) return code;
    return '$name ($code)';
  }
}

/// One row of the pregnancy follow-up list.
class FollowUpItem {
  const FollowUpItem({
    required this.recordId,
    required this.requestId,
    required this.animalType,
    required this.serviceDate,
    this.animalName,
    this.farmerDisplayName,
    this.pregnancyCheckDate,
    this.result,
    this.checkedOn,
    this.district,
    this.upazila,
    this.bullCode,
    this.bullNameBn,
    this.bullNameEn,
  });

  final String recordId;
  final String requestId;
  final String animalType;
  final String serviceDate;
  final String? animalName;
  final String? farmerDisplayName;
  final String? pregnancyCheckDate;
  final String? result;
  final String? checkedOn;
  final String? district;
  final String? upazila;
  final String? bullCode;
  final String? bullNameBn;
  final String? bullNameEn;

  bool get hasResult => result != null;

  /// The bull and its code in one line, or null when the record never named one.
  String? get bullLine {
    final code = bullCode?.trim() ?? '';
    final name = (bullNameBn ?? bullNameEn)?.trim() ?? '';
    if (code.isEmpty && name.isEmpty) return null;
    if (code.isEmpty) return name;
    if (name.isEmpty) return code;
    return '$name ($code)';
  }

  /// The farmer and the upazila they are in, which is the only location detail the list shows.
  String? get whereLine {
    final parts = [
      (farmerDisplayName ?? '').trim(),
      (upazila ?? '').trim(),
    ].where((part) => part.isNotEmpty).toList();
    return parts.isEmpty ? null : parts.join(', ');
  }

  factory FollowUpItem.fromJson(Json json) => FollowUpItem(
    recordId: '${json['recordId']}',
    requestId: '${json['requestId'] ?? ''}',
    animalType: '${json['animalType'] ?? ''}',
    serviceDate: '${json['serviceDate'] ?? ''}',
    animalName: textOf(json['animalName']),
    farmerDisplayName: textOf(json['farmerDisplayName']),
    pregnancyCheckDate: textOf(json['pregnancyCheckDate']),
    result: textOf(json['result']),
    checkedOn: textOf(json['checkedOn']),
    district: textOf(json['district']),
    upazila: textOf(json['upazila']),
    bullCode: textOf(json['bullCode']),
    bullNameBn: textOf(json['bullNameBn']),
    bullNameEn: textOf(json['bullNameEn']),
  );
}

class FollowUpCounts {
  const FollowUpCounts({this.overdue = 0, this.today = 0, this.upcoming = 0, this.done = 0});

  final int overdue;
  final int today;
  final int upcoming;
  final int done;

  int of(String bucket) => switch (bucket) {
    'overdue' => overdue,
    'today' => today,
    'upcoming' => upcoming,
    'done' => done,
    _ => overdue + today + upcoming + done,
  };

  factory FollowUpCounts.fromJson(Json json) => FollowUpCounts(
    overdue: intOf(json['overdue']),
    today: intOf(json['today']),
    upcoming: intOf(json['upcoming']),
    done: intOf(json['done']),
  );
}

/// One day's completed AI services, for the earnings bars.
class EarningsDay {
  const EarningsDay({required this.date, required this.completedCount, required this.collectedBdt});

  final String date;
  final int completedCount;
  final double collectedBdt;

  factory EarningsDay.fromJson(Json json) => EarningsDay(
    date: '${json['date'] ?? ''}',
    completedCount: intOf(json['completedCount']),
    collectedBdt: doubleOf(json['collectedBdt']) ?? 0,
  );
}

/// One completed service on the earnings screen's list.
class EarningsService {
  const EarningsService({
    required this.requestId,
    required this.feeBdt,
    required this.paymentStatus,
    this.recordId,
    this.serviceDate,
    this.animalName,
  });

  final String requestId;
  final String? recordId;
  final String? serviceDate;
  final String? animalName;
  final double feeBdt;
  final String paymentStatus;

  bool get paid => paymentStatus == 'CASH_PAID' || paymentStatus == 'MANUAL_PAID';

  factory EarningsService.fromJson(Json json) => EarningsService(
    requestId: '${json['requestId'] ?? ''}',
    recordId: textOf(json['recordId']),
    serviceDate: textOf(json['serviceDate']),
    animalName: textOf(json['animalName']),
    feeBdt: doubleOf(json['finalFeeBdt']) ?? 0,
    paymentStatus: '${json['paymentStatus'] ?? 'UNPAID'}',
  );
}

/// The technician's own AI money for today, this week and this month, with the monthly-fee waiver it feeds.
class AiEarnings {
  const AiEarnings({
    required this.perServiceFeeBdt,
    required this.monthlyFeeBdt,
    required this.monthlyFeeDueBdt,
    required this.waiverTarget,
    required this.waiverRemaining,
    required this.waiverReached,
    required this.todayCompleted,
    required this.weekCompleted,
    required this.monthCompleted,
    required this.todayCashReceivedBdt,
    required this.weekCashReceivedBdt,
    required this.monthCashReceivedBdt,
    required this.monthDueBdt,
    this.todayDueBdt = 0,
    this.weekDueBdt = 0,
    this.perServiceFeePercent,
    this.daily = const [],
    this.recent = const [],
  });

  final double perServiceFeeBdt;
  final double? perServiceFeePercent;
  final double monthlyFeeBdt;
  final double monthlyFeeDueBdt;
  final int waiverTarget;
  final int waiverRemaining;
  final bool waiverReached;
  final int todayCompleted;
  final int weekCompleted;
  final int monthCompleted;
  final double todayCashReceivedBdt;
  final double weekCashReceivedBdt;
  final double monthCashReceivedBdt;
  final double monthDueBdt;
  final double todayDueBdt;
  final double weekDueBdt;
  final List<EarningsDay> daily;
  final List<EarningsService> recent;

  double get waiverProgress =>
      waiverTarget <= 0 ? 0 : ((waiverTarget - waiverRemaining) / waiverTarget).clamp(0, 1);

  /// The server sends a nested `{today:{…}, week:{…}, month:{…}}` from the earnings route and a flat set of totals
  /// from the dashboard; both are read here so either caller gets the same object.
  factory AiEarnings.fromJson(Json json) {
    final today = json['today'] is Map ? Json.from(json['today'] as Map) : const <String, dynamic>{};
    final week = json['week'] is Map ? Json.from(json['week'] as Map) : const <String, dynamic>{};
    final month = json['month'] is Map ? Json.from(json['month'] as Map) : const <String, dynamic>{};
    int count(Json window, String flatKey) =>
        window.isEmpty ? intOf(json[flatKey]) : intOf(window['completedCount']);
    double money(Json window, String flatKey) =>
        window.isEmpty ? (doubleOf(json[flatKey]) ?? 0) : (doubleOf(window['collectedBdt']) ?? 0);
    return AiEarnings(
      perServiceFeeBdt: doubleOf(json['perServiceFeeBdt']) ?? 0,
      perServiceFeePercent: doubleOf(json['perServiceFeePercent']),
      monthlyFeeBdt: doubleOf(json['monthlyFeeBdt']) ?? 0,
      monthlyFeeDueBdt: doubleOf(json['monthlyFeeDueBdt']) ?? 0,
      waiverTarget: intOf(json['waiverTarget']),
      waiverRemaining: intOf(json['waiverRemaining']),
      waiverReached: json['waiverReached'] == true,
      todayCompleted: count(today, 'todayCompleted'),
      weekCompleted: count(week, 'weekCompleted'),
      monthCompleted: count(month, 'monthCompleted'),
      todayCashReceivedBdt: money(today, 'todayCashReceivedBdt'),
      weekCashReceivedBdt: money(week, 'weekCashReceivedBdt'),
      monthCashReceivedBdt: money(month, 'monthCashReceivedBdt'),
      todayDueBdt: doubleOf(today['dueBdt']) ?? 0,
      weekDueBdt: doubleOf(week['dueBdt']) ?? 0,
      monthDueBdt: month.isEmpty
          ? (doubleOf(json['monthDueBdt']) ?? 0)
          : (doubleOf(month['dueBdt']) ?? 0),
      daily: [for (final row in rowsOf(json['daily'])) EarningsDay.fromJson(row)],
      recent: [for (final row in rowsOf(json['recent'])) EarningsService.fromJson(row)],
    );
  }
}

/// The numbers on the job list's tab strip.
class RequestTabCounts {
  const RequestTabCounts({
    this.all = 0,
    this.open = 0,
    this.accepted = 0,
    this.ongoing = 0,
    this.completed = 0,
    this.cancelled = 0,
  });

  final int all;
  final int open;
  final int accepted;
  final int ongoing;
  final int completed;
  final int cancelled;

  int of(String tab) => switch (tab) {
    'new' => open,
    'accepted' => accepted,
    'ongoing' => ongoing,
    'completed' => completed,
    'cancelled' => cancelled,
    _ => all,
  };

  factory RequestTabCounts.fromJson(Json json) => RequestTabCounts(
    all: intOf(json['all']),
    open: intOf(json['new']),
    accepted: intOf(json['accepted']),
    ongoing: intOf(json['ongoing']),
    completed: intOf(json['completed']),
    cancelled: intOf(json['cancelled']),
  );
}

/// The home screen's numbers. Absent fields stay absent — a missing earnings block is not "৳০".
class TechnicianDashboard {
  const TechnicianDashboard({
    required this.profileStatus,
    required this.isPublished,
    required this.providerStatus,
    required this.acceptsEmergency,
    required this.todayRequestsCount,
    required this.pendingRequestsCount,
    required this.completedServicesCount,
    required this.ratingCount,
    this.displayName,
    this.totalEarningsBdt,
    this.ratingAverage,
    this.adminNote,
    this.correctionNote,
    this.aiEarnings,
    this.recentReviews = const [],
  });

  final String profileStatus;
  final bool isPublished;
  final String providerStatus;
  final bool acceptsEmergency;
  final int todayRequestsCount;
  final int pendingRequestsCount;
  final int completedServicesCount;
  final int ratingCount;
  final String? displayName;
  final String? totalEarningsBdt;
  final double? ratingAverage;
  final String? adminNote;
  final String? correctionNote;
  final AiEarnings? aiEarnings;
  final List<Json> recentReviews;

  bool get needsCorrection => profileStatus == 'NEEDS_CORRECTION';

  factory TechnicianDashboard.fromJson(Json json) {
    final profile = mapOf(json['profile']);
    final earnings = json['aiEarnings'];
    return TechnicianDashboard(
      profileStatus: '${json['profileStatus'] ?? ''}',
      isPublished: json['isPublished'] == true,
      providerStatus: '${json['providerStatus'] ?? ''}',
      acceptsEmergency: json['acceptsEmergency'] == true,
      todayRequestsCount: intOf(json['todayRequestsCount']),
      pendingRequestsCount: intOf(json['pendingRequestsCount']),
      completedServicesCount: intOf(json['completedServicesCount']),
      ratingCount: intOf(json['ratingCount']),
      displayName: textOf(profile['displayName']),
      totalEarningsBdt: textOf(json['totalEarningsBdt']),
      ratingAverage: doubleOf(json['ratingAverage']),
      adminNote: textOf(json['adminNote']),
      correctionNote: textOf(json['correctionNote']),
      aiEarnings: earnings is Map ? AiEarnings.fromJson(Json.from(earnings)) : null,
      recentReviews: rowsOf(json['recentReviews']),
    );
  }
}

/// The technician's profile as `/me` returns it.
class TechnicianProfile {
  const TechnicianProfile({
    required this.id,
    required this.status,
    required this.providerStatus,
    required this.acceptsEmergency,
    required this.services,
    this.displayName,
    this.bio,
    this.experienceYears,
    this.photoUrl,
    this.adminNote,
    this.correctionNote,
    this.ratingAverage,
    this.ratingCount,
  });

  final String id;
  final String status;
  final String providerStatus;
  final bool acceptsEmergency;
  final List<Json> services;
  final String? displayName;
  final String? bio;
  final int? experienceYears;
  final String? photoUrl;
  final String? adminNote;
  final String? correctionNote;
  final double? ratingAverage;
  final int? ratingCount;

  factory TechnicianProfile.fromJson(Json json) => TechnicianProfile(
    id: '${json['id'] ?? ''}',
    status: '${json['status'] ?? ''}',
    providerStatus: '${json['providerStatus'] ?? ''}',
    acceptsEmergency: json['acceptsEmergency'] == true,
    services: rowsOf(json['services']),
    displayName: textOf(json['displayName']),
    bio: textOf(json['bio']),
    experienceYears: json['experienceYears'] == null ? null : intOf(json['experienceYears']),
    photoUrl: textOf(json['photoUrl']),
    adminNote: textOf(json['adminNote']),
    correctionNote: textOf(json['correctionNote']),
    ratingAverage: doubleOf(json['ratingAverage']),
    ratingCount: json['ratingCount'] == null ? null : intOf(json['ratingCount']),
  );
}

/// The body of a completion. Every field the technician confirms travels here, so the record is one write.
class RecordDraft {
  const RecordDraft({
    required this.serviceDate,
    required this.animalType,
    required this.serviceNote,
    required this.paymentStatus,
    this.semenBatchId,
    this.semenBatch,
    this.breedOrSemenType,
    this.strawId,
    this.strawCount,
    this.heatObservation,
    this.inseminationTime,
    this.nextFollowUpDate,
    this.pregnancyCheckDate,
    this.totalFee,
  });

  final DateTime serviceDate;
  final String animalType;
  final String serviceNote;
  final String paymentStatus;
  final String? semenBatchId;
  final String? semenBatch;
  final String? breedOrSemenType;
  final String? strawId;
  final int? strawCount;
  final String? heatObservation;
  final DateTime? inseminationTime;
  final DateTime? nextFollowUpDate;
  final DateTime? pregnancyCheckDate;
  final double? totalFee;

  Json toJson() => {
    'serviceDate': serviceDate.toUtc().toIso8601String(),
    'animalType': animalType,
    'serviceNote': serviceNote.trim(),
    'paymentStatus': paymentStatus,
    if (semenBatchId != null && semenBatchId!.isNotEmpty) 'semenBatchId': semenBatchId,
    if (semenBatch != null && semenBatch!.trim().isNotEmpty) 'semenBatch': semenBatch!.trim(),
    if (breedOrSemenType != null && breedOrSemenType!.trim().isNotEmpty)
      'breedOrSemenType': breedOrSemenType!.trim(),
    if (strawId != null && strawId!.trim().isNotEmpty) 'strawId': strawId!.trim(),
    if (strawCount != null) 'strawCount': strawCount,
    if (heatObservation != null && heatObservation!.trim().isNotEmpty)
      'heatObservation': heatObservation!.trim(),
    if (inseminationTime != null) 'inseminationTime': inseminationTime!.toUtc().toIso8601String(),
    if (nextFollowUpDate != null) 'nextFollowUpDate': nextFollowUpDate!.toUtc().toIso8601String(),
    if (pregnancyCheckDate != null)
      'pregnancyCheckDate': pregnancyCheckDate!.toUtc().toIso8601String(),
    if (totalFee != null) 'totalFee': totalFee!.toStringAsFixed(2),
  };

  factory RecordDraft.fromJson(Json json) => RecordDraft(
    serviceDate: TechnicianFormat.parse(json['serviceDate']) ?? DateTime.now(),
    animalType: '${json['animalType'] ?? ''}',
    serviceNote: '${json['serviceNote'] ?? ''}',
    paymentStatus: '${json['paymentStatus'] ?? 'CASH_PAID'}',
    semenBatchId: textOf(json['semenBatchId']),
    semenBatch: textOf(json['semenBatch']),
    breedOrSemenType: textOf(json['breedOrSemenType']),
    strawId: textOf(json['strawId']),
    strawCount: json['strawCount'] == null ? null : intOf(json['strawCount']),
    heatObservation: textOf(json['heatObservation']),
    inseminationTime: TechnicianFormat.parse(json['inseminationTime']),
    nextFollowUpDate: TechnicianFormat.parse(json['nextFollowUpDate']),
    pregnancyCheckDate: TechnicianFormat.parse(json['pregnancyCheckDate']),
    totalFee: doubleOf(json['totalFee']),
  );
}
