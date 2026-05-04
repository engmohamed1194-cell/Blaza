import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// English + Arabic strings for the employee app (RTL handled by Flutter for `ar`).
abstract class AppLocalizations {
  /// Resolves localized strings for [context].
  ///
  /// Uses a synchronous delegate ([_AppLocalizationsDelegate.load]) so this is
  /// non-null on the first frame. A fallback avoids release-only crashes: `assert`
  /// is stripped in release mode, so the old `assert` + `return loc!` pattern
  /// could throw when delegates had not populated yet (blank screen).
  static AppLocalizations of(BuildContext context) {
    final loc = Localizations.of<AppLocalizations>(context, AppLocalizations);
    if (loc != null) return loc;
    final code = Localizations.localeOf(context).languageCode;
    return code == 'ar' ? AppLocalizationsAr() : AppLocalizationsEn();
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  static const List<Locale> supportedLocales = [Locale('en'), Locale('ar')];

  String get appTitle;
  String get employeeLogin;
  String get email;
  String get password;
  String get signIn;
  String get language;
  String get english;
  String get arabic;
  String get accountDisabled;
  String get contactAdministrator;
  String get signOut;
  String get employeesOnlyApp;
  String get syncOfflineTooltip;
  String get logoutTooltip;
  String helloName(String name);
  String branchWithId(String branchId);
  String get locationUnavailable;
  String get offlineSavedWillSync;
  String get success;
  String queuedForSyncWithError(String error);
  String get checkInGps;
  String get checkOutGps;
  String get attendanceHistory;
  String get last30Records;
  String get payslips;
  String get attendanceTitle;
  String get noRecordsYet;
  String get noPayslipsYet;
  String netWithAmount(String amount);
  String get pdfNotAvailable;
  String get updateAvailable;
  String latestVersionBody(String version, String notes);
  String get later;
  String get download;
  String get dashPlaceholder;
  String get sessionLoadFailed;
  String get sessionLoadFailedHint;
  String recordAtTime(String type, String time);
  String get typeCheckin;
  String get typeCheckout;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'en' || locale.languageCode == 'ar';

  @override
  Future<AppLocalizations> load(Locale locale) {
    switch (locale.languageCode) {
      case 'ar':
        return SynchronousFuture<AppLocalizations>(AppLocalizationsAr());
      default:
        return SynchronousFuture<AppLocalizations>(AppLocalizationsEn());
    }
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

class AppLocalizationsEn extends AppLocalizations {
  @override
  String get appTitle => 'Blaza Staff';

  @override
  String get employeeLogin => 'Employee login';

  @override
  String get email => 'Email';

  @override
  String get password => 'Password';

  @override
  String get signIn => 'Sign in';

  @override
  String get language => 'Language';

  @override
  String get english => 'English';

  @override
  String get arabic => 'Arabic';

  @override
  String get accountDisabled => 'Account disabled';

  @override
  String get contactAdministrator => 'Contact your administrator.';

  @override
  String get signOut => 'Sign out';

  @override
  String get employeesOnlyApp => 'This app is for employees only.';

  @override
  String get syncOfflineTooltip => 'Sync offline queue';

  @override
  String get logoutTooltip => 'Sign out';

  @override
  String helloName(String name) => 'Hello, $name';

  @override
  String branchWithId(String branchId) => 'Branch: $branchId';

  @override
  String get locationUnavailable => 'Location unavailable';

  @override
  String get offlineSavedWillSync => 'Offline: saved. Will sync when online.';

  @override
  String get success => 'Success';

  @override
  String queuedForSyncWithError(String error) => 'Queued for sync ($error)';

  @override
  String get checkInGps => 'Check in (GPS)';

  @override
  String get checkOutGps => 'Check out (GPS)';

  @override
  String get attendanceHistory => 'Attendance history';

  @override
  String get last30Records => 'Last 30 records';

  @override
  String get payslips => 'Payslips';

  @override
  String get attendanceTitle => 'Attendance';

  @override
  String get noRecordsYet => 'No records yet';

  @override
  String get noPayslipsYet => 'No payslips yet';

  @override
  String netWithAmount(String amount) => 'Net: $amount';

  @override
  String get pdfNotAvailable => 'PDF not available';

  @override
  String get updateAvailable => 'Update available';

  @override
  String latestVersionBody(String version, String notes) => 'Latest: v$version\n\n$notes';

  @override
  String get later => 'Later';

  @override
  String get download => 'Download';

  @override
  String get dashPlaceholder => '—';

  @override
  String get sessionLoadFailed => 'Could not load your session';

  @override
  String get sessionLoadFailedHint => 'Check your connection and try signing in again.';

  @override
  String recordAtTime(String type, String time) => '$type @ $time';

  @override
  String get typeCheckin => 'Check-in';

  @override
  String get typeCheckout => 'Check-out';
}

class AppLocalizationsAr extends AppLocalizations {
  @override
  String get appTitle => 'موظفو بلازا';

  @override
  String get employeeLogin => 'تسجيل دخول الموظف';

  @override
  String get email => 'البريد الإلكتروني';

  @override
  String get password => 'كلمة المرور';

  @override
  String get signIn => 'تسجيل الدخول';

  @override
  String get language => 'اللغة';

  @override
  String get english => 'الإنجليزية';

  @override
  String get arabic => 'العربية';

  @override
  String get accountDisabled => 'الحساب معطّل';

  @override
  String get contactAdministrator => 'تواصل مع المشرف.';

  @override
  String get signOut => 'تسجيل الخروج';

  @override
  String get employeesOnlyApp => 'هذا التطبيق للموظفين فقط.';

  @override
  String get syncOfflineTooltip => 'مزامنة الطابور غير المتصل';

  @override
  String get logoutTooltip => 'تسجيل الخروج';

  @override
  String helloName(String name) => 'مرحبًا، $name';

  @override
  String branchWithId(String branchId) => 'الفرع: $branchId';

  @override
  String get locationUnavailable => 'الموقع غير متاح';

  @override
  String get offlineSavedWillSync => 'غير متصل: تم الحفظ. سيتم المزامنة عند الاتصال.';

  @override
  String get success => 'تم بنجاح';

  @override
  String queuedForSyncWithError(String error) => 'في قائمة المزامنة ($error)';

  @override
  String get checkInGps => 'تسجيل حضور (GPS)';

  @override
  String get checkOutGps => 'تسجيل انصراف (GPS)';

  @override
  String get attendanceHistory => 'سجل الحضور';

  @override
  String get last30Records => 'آخر 30 حدثًا';

  @override
  String get payslips => 'كشوف الرواتب';

  @override
  String get attendanceTitle => 'الحضور';

  @override
  String get noRecordsYet => 'لا توجد سجلات بعد';

  @override
  String get noPayslipsYet => 'لا توجد كشوف بعد';

  @override
  String netWithAmount(String amount) => 'الصافي: $amount';

  @override
  String get pdfNotAvailable => 'ملف PDF غير متاح';

  @override
  String get updateAvailable => 'يتوفر تحديث';

  @override
  String latestVersionBody(String version, String notes) => 'الأحدث: v$version\n\n$notes';

  @override
  String get later => 'لاحقًا';

  @override
  String get download => 'تنزيل';

  @override
  String get dashPlaceholder => '—';

  @override
  String get sessionLoadFailed => 'تعذر تحميل جلستك';

  @override
  String get sessionLoadFailedHint => 'تحقق من الاتصال ثم أعد تسجيل الدخول.';

  @override
  String recordAtTime(String type, String time) => '$type @ $time';

  @override
  String get typeCheckin => 'حضور';

  @override
  String get typeCheckout => 'انصراف';
}
