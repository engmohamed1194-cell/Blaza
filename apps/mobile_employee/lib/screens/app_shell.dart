import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/attendance_api.dart';
import '../services/fcm_service.dart';
import '../services/offline_queue_service.dart';
import '../services/update_check_service.dart';
import 'home_employee_screen.dart';
import 'login_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  @override
  void initState() {
    super.initState();
    _connSub = Connectivity().onConnectivityChanged.listen((List<ConnectivityResult> results) {
      if (!results.contains(ConnectivityResult.none)) {
        _syncOffline();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await FcmService.init();
      } catch (_) {
        // FCM may fail on emulators / missing Play services; attendance still works.
      }
      if (FirebaseAuth.instance.currentUser != null) {
        await _maybePromptUpdate();
        await _syncOffline();
      }
    });
  }

  @override
  void dispose() {
    _connSub?.cancel();
    super.dispose();
  }

  Future<void> _syncOffline() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final results = await Connectivity().checkConnectivity();
    if (results.contains(ConnectivityResult.none)) return;

    final pending = await OfflineQueueService.pending();
    for (final p in pending) {
      try {
        await AttendanceApi.submit(
          type: p['type'] as String,
          branchId: p['branchId'] as String,
          lat: (p['lat'] as num).toDouble(),
          lng: (p['lng'] as num).toDouble(),
          accuracyM: (p['accuracyM'] as num?)?.toDouble() ?? 0,
          tsClientMs: p['tsClientMs'] as int,
          source: 'offline_sync',
          clientRecordId: p['clientRecordId'] as String,
          mockLocationEnabled: p['mockLocationEnabled'] as bool? ?? false,
        );
        await OfflineQueueService.remove(p['clientRecordId'] as String);
      } catch (_) {
        break;
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _maybePromptUpdate() async {
    final r = await UpdateCheckService.checkForUpdate();
    if (!r.hasUpdate || !mounted) return;
    final l = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.updateAvailable),
        content: SingleChildScrollView(
          child: Text(l.latestVersionBody(r.tagName ?? '', r.body ?? '')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.later)),
          FilledButton(
            onPressed: () async {
              final url = r.apkUrl ?? r.releaseUrl;
              if (url != null && url.isNotEmpty) {
                final uri = Uri.parse(url);
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(l.download),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.hasError) {
          return _SessionErrorScaffold(message: snap.error.toString());
        }
        final user = snap.data;
        if (user == null) {
          return LoginScreen(onLoggedIn: () async {
            await _maybePromptUpdate();
            await _syncOffline();
          });
        }
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('users').doc(user.uid).snapshots(),
          builder: (context, userSnap) {
            if (userSnap.hasError) {
              return _SessionErrorScaffold(
                message: userSnap.error.toString(),
              );
            }
            if (!userSnap.hasData) {
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            final data = userSnap.data!.data();
            final status = data?['status'] as String? ?? 'active';
            if (status == 'disabled') {
              return const _DisabledScreen();
            }
            return FutureBuilder(
              future: user.getIdTokenResult(true),
              builder: (context, tokenSnap) {
                if (tokenSnap.hasError) {
                  return _SessionErrorScaffold(
                    message: tokenSnap.error.toString(),
                  );
                }
                if (!tokenSnap.hasData) {
                  return const Scaffold(body: Center(child: CircularProgressIndicator()));
                }
                final claims = tokenSnap.data!.claims;
                final isEmployee = claims?['employee'] == true;
                if (!isEmployee) {
                  return const _WrongRoleScreen();
                }
                return HomeEmployeeScreen(onSyncRequested: _syncOffline);
              },
            );
          },
        );
      },
    );
  }
}

class _DisabledScreen extends StatelessWidget {
  const _DisabledScreen();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.block, size: 64, color: Colors.redAccent),
              const SizedBox(height: 16),
              Text(l.accountDisabled, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(l.contactAdministrator),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => FirebaseAuth.instance.signOut(),
                child: Text(l.signOut),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SessionErrorScaffold extends StatelessWidget {
  const _SessionErrorScaffold({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: Colors.orange),
              const SizedBox(height: 16),
              Text(
                l.sessionLoadFailed,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                l.sessionLoadFailedHint,
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => FirebaseAuth.instance.signOut(),
                child: Text(l.signOut),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WrongRoleScreen extends StatelessWidget {
  const _WrongRoleScreen();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.employeesOnlyApp),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => FirebaseAuth.instance.signOut(),
                child: Text(l.signOut),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
