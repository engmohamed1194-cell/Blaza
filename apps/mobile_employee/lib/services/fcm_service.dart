import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'attendance_api.dart';

class FcmService {
  FcmService._();

  static final FirebaseMessaging _m = FirebaseMessaging.instance;

  static Future<void> init() async {
    // Keep debug/emulator startup stable. FCM token registration is only needed
    // for production notifications.
    if (kDebugMode) return;
    await _m.requestPermission(alert: true, badge: true, sound: true);
    final token = await _m.getToken();
    if (token != null && token.isNotEmpty) {
      final callable = FirebaseFunctions.instanceFor(region: kFunctionsRegion).httpsCallable('setMyFcmToken');
      await callable.call(<String, dynamic>{'token': token});
    }
  }
}
