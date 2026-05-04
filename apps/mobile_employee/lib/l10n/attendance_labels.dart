import 'package:flutter/widgets.dart';
import 'app_localizations.dart';

String attendanceTypeLabel(BuildContext context, String raw) {
  final l = Localizations.of<AppLocalizations>(context, AppLocalizations);
  if (l == null) return raw;
  switch (raw) {
    case 'checkin':
      return l.typeCheckin;
    case 'checkout':
      return l.typeCheckout;
    default:
      return raw;
  }
}
