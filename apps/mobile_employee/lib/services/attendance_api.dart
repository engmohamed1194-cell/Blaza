import 'package:cloud_functions/cloud_functions.dart';

const kFunctionsRegion = 'us-central1';

class AttendanceApi {
  AttendanceApi._();

  static HttpsCallable get _submit =>
      FirebaseFunctions.instanceFor(region: kFunctionsRegion).httpsCallable('submitAttendance');

  static Future<Map<String, dynamic>> submit({
    required String type,
    required String branchId,
    required double lat,
    required double lng,
    required double accuracyM,
    required int tsClientMs,
    required String source,
    required String clientRecordId,
    required bool mockLocationEnabled,
  }) async {
    final res = await _submit.call(<String, dynamic>{
      'type': type,
      'branchId': branchId,
      'lat': lat,
      'lng': lng,
      'accuracyM': accuracyM,
      'tsClientMs': tsClientMs,
      'source': source,
      'clientRecordId': clientRecordId,
      'mockLocationEnabled': mockLocationEnabled,
    });
    final data = res.data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{};
  }
}
