import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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

    return GestureDetector(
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
    );
  }
}
