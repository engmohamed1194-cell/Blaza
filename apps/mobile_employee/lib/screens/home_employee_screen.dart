import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';

import '../l10n/attendance_labels.dart';
import '../services/attendance_api.dart';
import '../services/offline_queue_service.dart';
import '../widgets/language_menu_button.dart';
import 'payslips_screen.dart';

class HomeEmployeeScreen extends StatefulWidget {
  const HomeEmployeeScreen({super.key, required this.onSyncRequested});

  final Future<void> Function() onSyncRequested;

  @override
  State<HomeEmployeeScreen> createState() => _HomeEmployeeScreenState();
}

class _HomeEmployeeScreenState extends State<HomeEmployeeScreen> {
  var _busy = false;
  String? _message;

  Future<void> _submit(String type, String branchId) async {
    final l = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    final loc = await _ensureLocation();
    if (loc == null) {
      setState(() {
        _busy = false;
        _message = l.locationUnavailable;
      });
      return;
    }

    final ts = DateTime.now().millisecondsSinceEpoch;
    final id = const Uuid().v4();
    final payload = <String, dynamic>{
      'type': type,
      'branchId': branchId,
      'lat': loc.lat,
      'lng': loc.lng,
      'accuracyM': loc.accuracy,
      'tsClientMs': ts,
      'source': 'online',
      'clientRecordId': id,
      'mockLocationEnabled': loc.mock,
    };

    final connectivity = await Connectivity().checkConnectivity();
    final offline = connectivity.contains(ConnectivityResult.none);

    if (offline) {
      await OfflineQueueService.enqueue({...payload, 'source': 'offline_sync'});
      setState(() {
        _busy = false;
        _message = l.offlineSavedWillSync;
      });
      return;
    }

    try {
      await AttendanceApi.submit(
        type: type,
        branchId: branchId,
        lat: loc.lat,
        lng: loc.lng,
        accuracyM: loc.accuracy,
        tsClientMs: ts,
        source: 'online',
        clientRecordId: id,
        mockLocationEnabled: loc.mock,
      );
      setState(() => _message = l.success);
    } catch (e) {
      await OfflineQueueService.enqueue({...payload, 'source': 'offline_sync'});
      setState(() => _message = l.queuedForSyncWithError(e.toString()));
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<_LocSample?> _ensureLocation() async {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      return null;
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
    final mock = pos.isMocked;
    return _LocSample(pos.latitude, pos.longitude, pos.accuracy, mock);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.appTitle),
        actions: [
          Tooltip(
            message: l.syncOfflineTooltip,
            child: IconButton(
              onPressed: _busy ? null : widget.onSyncRequested,
              icon: const Icon(Icons.sync),
            ),
          ),
          const LanguageMenuButton(),
          Tooltip(
            message: l.logoutTooltip,
            child: IconButton(
              onPressed: () => FirebaseAuth.instance.signOut(),
              icon: const Icon(Icons.logout),
            ),
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final u = snap.data!.data() ?? {};
          final branchId = u['branchId'] as String? ?? '';
          final name = u['displayName'] as String? ?? '';
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(l.helloName(name), style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(l.branchWithId(branchId)),
              if (_message != null) ...[
                const SizedBox(height: 8),
                Text(_message!),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: (_busy || branchId.isEmpty) ? null : () => _submit('checkin', branchId),
                child: Text(l.checkInGps),
              ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: (_busy || branchId.isEmpty) ? null : () => _submit('checkout', branchId),
                child: Text(l.checkOutGps),
              ),
              const SizedBox(height: 24),
              ListTile(
                title: Text(l.attendanceHistory),
                subtitle: Text(l.last30Records),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => AttendanceHistoryScreen(branchId: branchId),
                  ),
                ),
              ),
              ListTile(
                title: Text(l.payslips),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PayslipsScreen())),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _LocSample {
  const _LocSample(this.lat, this.lng, this.accuracy, this.mock);
  final double lat;
  final double lng;
  final double accuracy;
  final bool mock;
}

class AttendanceHistoryScreen extends StatelessWidget {
  const AttendanceHistoryScreen({super.key, required this.branchId});

  final String branchId;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return Scaffold(
      appBar: AppBar(title: Text(l.attendanceTitle)),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('attendanceRecords')
            .where('uid', isEqualTo: uid)
            .orderBy('tsServer', descending: true)
            .limit(30)
            .snapshots(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) return Center(child: Text(l.noRecordsYet));
          return ListView.builder(
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final d = docs[i].data();
              final typeRaw = d['type'] as String? ?? '';
              final type = attendanceTypeLabel(context, typeRaw);
              final ts = (d['tsServer'] as Timestamp?)?.toDate().toIso8601String() ?? '';
              final flags = (d['flags'] as Map?)?.cast<String, dynamic>() ?? {};
              final flagStr = flags.entries.where((e) => e.value == true).map((e) => e.key).join(', ');
              return ListTile(
                title: Text(l.recordAtTime(type, ts)),
                subtitle: Text(flagStr.isEmpty ? l.dashPlaceholder : flagStr),
              );
            },
          );
        },
      ),
    );
  }
}
