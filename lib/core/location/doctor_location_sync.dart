import 'package:flutter/services.dart';

import '../network/partner_api.dart';

class DoctorLocationSync {
  DoctorLocationSync(this.api);
  final PartnerApi api;
  static const channel = MethodChannel('pranidoctor/service-location');
  static bool _syncing = false;
  static const path = '/api/mobile/partner/doctor/location-sync';

  Future<Json> settings() => api.request('GET', path);
  Future<Json> capture({bool prompt = false}) async {
    final point = await channel.invokeMapMethod<String, dynamic>(
      prompt ? 'current' : 'currentIfGranted',
    );
    if (point == null || point['lat'] is! num || point['lng'] is! num) {
      throw const ApiFailure('Location unavailable');
    }
    return {'lat': point['lat'], 'lng': point['lng']};
  }

  Future<void> enable(bool value) async {
    if (!value) {
      await api.request('PUT', path, body: {'enabled': false});
      return;
    }
    // Ask for OS permission only after the user explicitly enables sharing.
    final point = await capture(prompt: true);
    await api.request('PUT', path, body: {'enabled': true});
    await api.request('POST', path, body: point);
  }

  Future<void> syncBookingLocation(String serviceRequestId) async {
    if (_syncing) return;
    _syncing = true;
    try {
      final state = await settings();
      if (state['enabled'] != true || state['active'] != true) return;
      final point = await capture();
      await api.request(
        'POST',
        path,
        body: {...point, 'serviceRequestId': serviceRequestId},
      );
    } finally {
      _syncing = false;
    }
  }

  Future<void> syncOnOpen() async {
    if (_syncing) return;
    _syncing = true;
    try {
      final state = await settings();
      if (state['enabled'] != true || state['active'] != true) return;
      final point = await capture();
      await api.request('POST', path, body: point);
    } finally {
      _syncing = false;
    }
  }
}
