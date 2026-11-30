import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/theme.dart';
import '../providers/locale_provider.dart';

/// A compact language switcher button/toggle
class LanguageSwitcher extends StatelessWidget {
  final bool showLabel;
  final Color? iconColor;
  final Color? backgroundColor;

  const LanguageSwitcher({
    super.key,
    this.showLabel = false,
    this.iconColor,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final localeProvider = context.watch<LocaleProvider>();
    final isArabic = localeProvider.isArabic;

    return Tooltip(
      message: AppLocalizations.of(context).changeLanguage,
      child: GestureDetector(
        onTap: () => localeProvider.toggleLocale(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: backgroundColor ??
                Theme.of(context).colorScheme.surface.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppColors.accent.withValues(alpha: 0.3),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isArabic ? 'EN' : 'عربي',
                // The label is always the name of the language being switched
                // TO, in that language — so it must not inherit the Arabic
                // paragraph direction when the app is running in Arabic.
                textDirection: isArabic ? TextDirection.ltr : TextDirection.rtl,
                style: TextStyle(
                  color: iconColor ?? AppColors.accent,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              if (showLabel) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.language,
                  size: 18,
                  color: iconColor ?? AppColors.accent,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// [LanguageSwitcher] shaped for an [AppBar.actions] slot.
///
/// `actions` are stretched to the full toolbar height, which would pull the
/// pill into a tall rounded rectangle, so the switcher is centred inside the
/// slot and keeps the end padding an action row normally has.
class LanguageSwitcherAction extends StatelessWidget {
  const LanguageSwitcherAction({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsetsDirectional.only(end: 12),
      child: Center(
        widthFactor: 1,
        child: LanguageSwitcher(),
      ),
    );
  }
}
