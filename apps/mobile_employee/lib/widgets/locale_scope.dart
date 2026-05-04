import 'package:flutter/material.dart';

/// Provides [locale] + [setLocale] to descendants (placed inside [MaterialApp.builder]).
class LocaleScope extends InheritedWidget {
  const LocaleScope({
    super.key,
    required this.locale,
    required this.setLocale,
    required super.child,
  });

  final Locale locale;
  final ValueChanged<Locale> setLocale;

  static LocaleScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LocaleScope>();
    if (scope == null) {
      throw FlutterError(
        'LocaleScope.of() called with a context that does not contain a LocaleScope.',
      );
    }
    return scope;
  }

  @override
  bool updateShouldNotify(LocaleScope oldWidget) => oldWidget.locale != locale;
}
