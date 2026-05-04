import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const kFunctionsRegion = 'us-central1';

class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  Map<String, dynamic>? _claims;

  @override
  void initState() {
    super.initState();
    _refreshClaims();
  }

  Future<void> _refreshClaims() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    final t = await u.getIdTokenResult(true);
    setState(() => _claims = t.claims);
  }

  bool get _isAdmin => _claims?['admin'] == true;
  bool get _isManager => _claims?['manager'] == true;

  @override
  Widget build(BuildContext context) {
    if (_claims == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_isAdmin && !_isManager) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('This dashboard is for admins/managers only.'),
              TextButton(onPressed: () => FirebaseAuth.instance.signOut(), child: const Text('Sign out')),
            ],
          ),
        ),
      );
    }

    final tabCount = _isAdmin ? 6 : 3;
    return DefaultTabController(
      length: tabCount,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Blaza Admin'),
          actions: [
            IconButton(onPressed: _refreshClaims, icon: const Icon(Icons.refresh)),
            IconButton(onPressed: () => FirebaseAuth.instance.signOut(), icon: const Icon(Icons.logout)),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              if (_isAdmin) const Tab(text: 'Tenant'),
              const Tab(text: 'Branches'),
              const Tab(text: 'Staff'),
              const Tab(text: 'Attendance'),
              if (_isAdmin) const Tab(text: 'Payroll'),
              if (_isAdmin) const Tab(text: 'Rules'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            if (_isAdmin) const _TenantTab(),
            _BranchesTab(isAdmin: _isAdmin),
            _StaffTab(isAdmin: _isAdmin),
            _AttendanceTab(isAdmin: _isAdmin),
            if (_isAdmin) const _PayrollTab(),
            if (_isAdmin) const _RulesTab(),
          ],
        ),
      ),
    );
  }
}

class _TenantTab extends StatefulWidget {
  const _TenantTab();

  @override
  State<_TenantTab> createState() => _TenantTabState();
}

class _TenantTabState extends State<_TenantTab> {
  final _repo = TextEditingController();
  final _company = TextEditingController();

  @override
  void dispose() {
    _repo.dispose();
    _company.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.doc('tenants/default').snapshots(),
        builder: (context, snap) {
          final d = snap.data?.data() ?? {};
          if (_repo.text.isEmpty) _repo.text = (d['githubRepo'] as String?) ?? '';
          if (_company.text.isEmpty) _company.text = (d['companyName'] as String?) ?? '';
          return ListView(
            children: [
              Text('Tenant settings', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              TextField(controller: _company, decoration: const InputDecoration(labelText: 'Company name')),
              const SizedBox(height: 12),
              TextField(
                controller: _repo,
                decoration: const InputDecoration(
                  labelText: 'GitHub repo (owner/name)',
                  helperText: 'Used by employee app update check + optional Functions proxy',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  final callable = FirebaseFunctions.instanceFor(region: kFunctionsRegion).httpsCallable('upsertTenant');
                  await callable.call(<String, dynamic>{
                    'tenantId': 'default',
                    'githubRepo': _repo.text.trim(),
                    'companyName': _company.text.trim(),
                  });
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
                  }
                },
                child: const Text('Save tenant'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BranchesTab extends StatelessWidget {
  const _BranchesTab({required this.isAdmin});
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('branches').orderBy('name').snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs;
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            if (isAdmin)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: () => showBranchUpsertDialog(context),
                  icon: const Icon(Icons.add),
                  label: const Text('Add / edit branch'),
                ),
              ),
            ...docs.map((d) {
              final m = d.data();
              return Card(
                child: ListTile(
                  title: Text(m['name']?.toString() ?? d.id),
                  subtitle: Text('lat=${m['lat']} lng=${m['lng']} r=${m['radiusMeters']}m active=${m['isActive']}'),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

Future<void> showCreateUserDialog(BuildContext context, {String? suggestedBranchId}) async {
  final email = TextEditingController();
  final password = TextEditingController();
  final displayName = TextEditingController();
  final phone = TextEditingController();
  final branchId = TextEditingController(text: suggestedBranchId ?? '');
  final baseSalary = TextEditingController(text: '0');
  var kind = 'employee';

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: const Text('Create user'),
        content: SingleChildScrollView(
          child: Column(
            children: [
              DropdownButtonFormField<String>(
                value: kind,
                items: const [
                  DropdownMenuItem(value: 'employee', child: Text('Employee')),
                  DropdownMenuItem(value: 'manager', child: Text('Branch manager')),
                ],
                onChanged: (v) => setLocal(() => kind = v ?? 'employee'),
                decoration: const InputDecoration(labelText: 'Role'),
              ),
              TextField(controller: email, decoration: const InputDecoration(labelText: 'Email')),
              TextField(controller: password, decoration: const InputDecoration(labelText: 'Password (min 6)')),
              TextField(controller: displayName, decoration: const InputDecoration(labelText: 'Display name')),
              TextField(controller: phone, decoration: const InputDecoration(labelText: 'Phone')),
              TextField(controller: branchId, decoration: const InputDecoration(labelText: 'branchId')),
              if (kind == 'employee')
                TextField(controller: baseSalary, decoration: const InputDecoration(labelText: 'Base salary (fixed)')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final fn = FirebaseFunctions.instanceFor(region: kFunctionsRegion);
              if (kind == 'manager') {
                final callable = fn.httpsCallable('createManager');
                await callable.call(<String, dynamic>{
                  'email': email.text.trim(),
                  'password': password.text,
                  'displayName': displayName.text.trim(),
                  'phone': phone.text.trim(),
                  'branchId': branchId.text.trim(),
                });
              } else {
                final callable = fn.httpsCallable('createEmployee');
                await callable.call(<String, dynamic>{
                  'email': email.text.trim(),
                  'password': password.text,
                  'displayName': displayName.text.trim(),
                  'phone': phone.text.trim(),
                  'branchId': branchId.text.trim(),
                  'salaryType': 'fixed',
                  'baseSalary': double.tryParse(baseSalary.text.trim()) ?? 0,
                });
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    ),
  );
}

Future<void> showBranchUpsertDialog(BuildContext context) async {
  final id = TextEditingController();
  final name = TextEditingController();
  final lat = TextEditingController();
  final lng = TextEditingController();
  final r = TextEditingController(text: '150');
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Upsert branch'),
      content: SingleChildScrollView(
        child: Column(
          children: [
            TextField(controller: id, decoration: const InputDecoration(labelText: 'branchId (optional)')),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
            TextField(controller: lat, decoration: const InputDecoration(labelText: 'lat')),
            TextField(controller: lng, decoration: const InputDecoration(labelText: 'lng')),
            TextField(controller: r, decoration: const InputDecoration(labelText: 'radius meters')),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
          onPressed: () async {
            final callable = FirebaseFunctions.instanceFor(region: kFunctionsRegion).httpsCallable('upsertBranch');
            await callable.call(<String, dynamic>{
              if (id.text.trim().isNotEmpty) 'branchId': id.text.trim(),
              'name': name.text.trim(),
              'lat': double.tryParse(lat.text.trim()) ?? 0,
              'lng': double.tryParse(lng.text.trim()) ?? 0,
              'radiusMeters': double.tryParse(r.text.trim()) ?? 150,
            });
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

class _StaffTab extends StatelessWidget {
  const _StaffTab({required this.isAdmin});
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final authUid = FirebaseAuth.instance.currentUser!.uid;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').doc(authUid).snapshots(),
      builder: (context, userSnap) {
        final myBranch = userSnap.data?.data()?['branchId'] as String?;
        Query<Map<String, dynamic>> q = FirebaseFirestore.instance.collection('users').limit(500);
        if (!isAdmin && myBranch != null && myBranch.isNotEmpty) {
          q = q.where('branchId', isEqualTo: myBranch);
        }
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: q.snapshots(),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs;
            return Scaffold(
              floatingActionButton: isAdmin
                  ? FloatingActionButton.extended(
                      onPressed: () => showCreateUserDialog(context, suggestedBranchId: myBranch),
                      icon: const Icon(Icons.person_add),
                      label: const Text('Add user'),
                    )
                  : null,
              body: ListView.builder(
                itemCount: docs.length,
                itemBuilder: (context, i) {
                  final d = docs[i];
                  final m = d.data();
                  final role = m['role']?.toString() ?? '';
                  final status = m['status']?.toString() ?? '';
                  return ListTile(
                    title: Text(m['displayName']?.toString() ?? d.id),
                    subtitle: Text('$role • $status • branch=${m['branchId']}'),
                    trailing: isAdmin && role == 'employee'
                        ? IconButton(
                            icon: Icon(status == 'disabled' ? Icons.check_circle : Icons.block),
                            onPressed: () async {
                              final callable =
                                  FirebaseFunctions.instanceFor(region: kFunctionsRegion).httpsCallable('setUserStatus');
                              await callable.call(<String, dynamic>{
                                'uid': d.id,
                                'status': status == 'disabled' ? 'active' : 'disabled',
                              });
                            },
                          )
                        : null,
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}

class _AttendanceTab extends StatelessWidget {
  const _AttendanceTab({required this.isAdmin});
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final authUid = FirebaseAuth.instance.currentUser!.uid;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').doc(authUid).snapshots(),
      builder: (context, userSnap) {
        final branchId = userSnap.data?.data()?['branchId'] as String?;
        Query<Map<String, dynamic>> q =
            FirebaseFirestore.instance.collection('attendanceRecords').orderBy('tsServer', descending: true).limit(200);
        if (!isAdmin && branchId != null && branchId.isNotEmpty) {
          q = q.where('branchId', isEqualTo: branchId);
        }
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: q.snapshots(),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs;
            return ListView.builder(
              itemCount: docs.length,
              itemBuilder: (context, i) {
                final m = docs[i].data();
                final ts = (m['tsServer'] as Timestamp?)?.toDate().toIso8601String() ?? '';
                return ListTile(
                  title: Text('${m['type']} • ${m['uid']}'),
                  subtitle: Text(ts),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _PayrollTab extends StatefulWidget {
  const _PayrollTab();

  @override
  State<_PayrollTab> createState() => _PayrollTabState();
}

class _PayrollTabState extends State<_PayrollTab> {
  final _month = TextEditingController(text: '2026-05');

  @override
  void dispose() {
    _month.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          TextField(controller: _month, decoration: const InputDecoration(labelText: 'Month (yyyy-MM)')),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () async {
              final callable = FirebaseFunctions.instanceFor(region: kFunctionsRegion).httpsCallable('runPayroll');
              await callable.call(<String, dynamic>{'month': _month.text.trim()});
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Payroll run started/completed')));
              }
            },
            child: const Text('Run payroll (all active employees)'),
          ),
          const Divider(height: 32),
          const Text('Open payslip PDF (admin)'),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance.collection('payslips').orderBy('month', descending: true).limit(50).snapshots(),
            builder: (context, snap) {
              if (!snap.hasData) return const SizedBox.shrink();
              final docs = snap.data!.docs;
              return Column(
                children: docs.map((d) {
                  final m = d.data();
                  final uid = m['uid'] as String? ?? '';
                  final month = m['month'] as String? ?? '';
                  return ListTile(
                    title: Text('$uid • $month'),
                    trailing: IconButton(
                      icon: const Icon(Icons.picture_as_pdf),
                      onPressed: () async {
                        final callable =
                            FirebaseFunctions.instanceFor(region: kFunctionsRegion).httpsCallable('getPayslipDownloadUrl');
                        final res = await callable.call(<String, dynamic>{'uid': uid, 'month': month});
                        final raw = res.data;
                        final map = raw is Map ? Map<String, dynamic>.from(raw as Map) : <String, dynamic>{};
                        final url = map['url'] as String?;
                        if (url != null && await canLaunchUrl(Uri.parse(url))) {
                          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
                        }
                      },
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RulesTab extends StatefulWidget {
  const _RulesTab();

  @override
  State<_RulesTab> createState() => _RulesTabState();
}

class _RulesTabState extends State<_RulesTab> {
  final _name = TextEditingController(text: 'Late fee');
  final _type = TextEditingController(text: 'late');
  final _amount = TextEditingController(text: '50');

  @override
  void dispose() {
    _name.dispose();
    _type.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          Text('Penalty rules', style: Theme.of(context).textTheme.titleLarge),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name')),
          TextField(controller: _type, decoration: const InputDecoration(labelText: 'type: late|early_leave|absent|manual')),
          TextField(controller: _amount, decoration: const InputDecoration(labelText: 'amount')),
          FilledButton(
            onPressed: () async {
              final callable = FirebaseFunctions.instanceFor(region: kFunctionsRegion).httpsCallable('upsertPenaltyRule');
              await callable.call(<String, dynamic>{
                'name': _name.text.trim(),
                'type': _type.text.trim(),
                'amount': double.tryParse(_amount.text.trim()) ?? 0,
              });
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved rule')));
            },
            child: const Text('Save rule'),
          ),
          const Divider(height: 32),
          const Text('Manual adjustment'),
          Builder(
            builder: (context) {
              final uid = TextEditingController();
              final month = TextEditingController(text: '2026-05');
              final amount = TextEditingController();
              final reason = TextEditingController();
              return Column(
                children: [
                  TextField(controller: uid, decoration: const InputDecoration(labelText: 'Employee uid')),
                  TextField(controller: month, decoration: const InputDecoration(labelText: 'Month yyyy-MM')),
                  TextField(controller: amount, decoration: const InputDecoration(labelText: 'Amount')),
                  TextField(controller: reason, decoration: const InputDecoration(labelText: 'Reason')),
                  FilledButton.tonal(
                    onPressed: () async {
                      final callable = FirebaseFunctions.instanceFor(region: kFunctionsRegion).httpsCallable('addAdjustment');
                      await callable.call(<String, dynamic>{
                        'uid': uid.text.trim(),
                        'month': month.text.trim(),
                        'kind': 'penalty',
                        'amount': double.tryParse(amount.text.trim()) ?? 0,
                        'reason': reason.text.trim(),
                      });
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Adjustment added')));
                      }
                    },
                    child: const Text('Add penalty adjustment'),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
