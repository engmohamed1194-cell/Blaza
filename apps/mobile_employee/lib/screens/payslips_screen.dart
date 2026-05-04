import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/attendance_api.dart';

class PayslipsScreen extends StatelessWidget {
  const PayslipsScreen({super.key});

  Future<void> _openPdf(BuildContext context, String month) async {
    final l = AppLocalizations.of(context);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final callable = FirebaseFunctions.instanceFor(region: kFunctionsRegion).httpsCallable('getPayslipDownloadUrl');
    final res = await callable.call(<String, dynamic>{'uid': uid, 'month': month});
    final raw = res.data;
    final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final url = data['url'] as String?;
    if (url == null || url.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.pdfNotAvailable)));
      }
      return;
    }
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return Scaffold(
      appBar: AppBar(title: Text(l.payslips)),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('payslips')
            .where('uid', isEqualTo: uid)
            .orderBy('month', descending: true)
            .snapshots(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) return Center(child: Text(l.noPayslipsYet));
          return ListView.builder(
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final d = docs[i].data();
              final month = d['month'] as String? ?? '';
              final net = d['net'];
              return ListTile(
                title: Text(month),
                subtitle: Text(l.netWithAmount('$net')),
                trailing: IconButton(
                  icon: const Icon(Icons.picture_as_pdf),
                  onPressed: () => _openPdf(context, month),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
