/// Compare semantic versions like "1.0.0" (no leading "v").
/// Returns negative if [a] < [b], zero if equal, positive if [a] > [b].
int compareSemver(String a, String b) {
  final pa = _parse(a);
  final pb = _parse(b);
  for (var i = 0; i < 3; i++) {
    final c = pa[i].compareTo(pb[i]);
    if (c != 0) return c;
  }
  return 0;
}

List<int> _parse(String v) {
  var s = v.trim();
  if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
  final parts = s.split('.');
  int p(int i) => i < parts.length ? int.tryParse(parts[i].split(RegExp(r'[^0-9]')).first) ?? 0 : 0;
  return [p(0), p(1), p(2)];
}

/// True if [remote] is newer than [local] (both semver strings, optional "v" prefix).
bool isRemoteNewer(String remote, String local) => compareSemver(remote, local) > 0;
