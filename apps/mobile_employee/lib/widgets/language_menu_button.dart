import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';

import 'locale_scope.dart';

/// Switches between English and Arabic; persists via parent [LocaleScope.setLocale].
class LanguageMenuButton extends StatelessWidget {
  const LanguageMenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scope = LocaleScope.of(context);
    final isAr = scope.locale.languageCode == 'ar';

    return PopupMenuButton<String>(
      tooltip: l.language,
      child: const Icon(Icons.language),
      onSelected: (code) {
        if (code == 'ar') {
          scope.setLocale(const Locale('ar'));
        } else {
          scope.setLocale(const Locale('en'));
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'en',
          child: Row(
            children: [
              if (!isAr) const Icon(Icons.check, size: 18) else const SizedBox(width: 18),
              const SizedBox(width: 8),
              Text(l.english),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'ar',
          child: Row(
            children: [
              if (isAr) const Icon(Icons.check, size: 18) else const SizedBox(width: 18),
              const SizedBox(width: 8),
              Text(l.arabic),
            ],
          ),
        ),
      ],
    );
  }
}
