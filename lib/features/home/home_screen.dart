import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/services/services.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/providers/providers.dart';
import '../../shared/widgets/language_switcher.dart';
import '../requester/screens/requester_home_screen.dart';
import '../provider/screens/provider_home_screen.dart';
import '../provider/screens/provider_registration_screen.dart';

/// Landing screen. NOT a role chooser any more: a customer is never asked to
/// pick a side, so "I need help" is the only card and becoming (or returning
/// to) a provider is a quiet footer link. Reached only by someone who backs out
/// of the customer flow — AuthGate lands customers in it directly.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Consumer<AppState>(
        builder: (context, appState, _) {
          if (appState.isLoading) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        l10n.appName,
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const Spacer(),
                      const LanguageSwitcher(),
                    ],
                  ),

                  const Spacer(flex: 2),

                  // Brand badge
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: AppColors.primaryContainer,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryContainer
                              .withValues(alpha: 0.4),
                          blurRadius: 30,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.local_shipping,
                        size: 48, color: Colors.white),
                  ),
                  const SizedBox(height: 20),
                  Text(l10n.appName,
                      style: Theme.of(context).textTheme.displayLarge),
                  const SizedBox(height: 4),
                  Text(
                    l10n.appTagline,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),

                  const Spacer(flex: 3),

                  _RoleCard(
                    icon: Icons.sos_rounded,
                    title: l10n.iNeedHelp,
                    subtitle: l10n.requestTowingService,
                    filled: true,
                    onTap: () {
                      context.read<AuthService>().setRole(AppRole.requester);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => const RequesterHomeScreen(),
                        ),
                      );
                    },
                  ),

                  const Spacer(flex: 2),

                  Text(
                    l10n.emergencyService,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),

                  // Quiet secondary action — the provider side is a separate
                  // job, not an equal half of the first screen.
                  TextButton(
                    onPressed: () => _goProvider(context),
                    style: TextButton.styleFrom(
                      foregroundColor:
                          Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    child: Text(
                      context.read<AuthService>().hasProviderProfile
                          ? l10n.imAProvider
                          : l10n.becomeAProvider,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _goProvider(BuildContext context) {
    final auth = context.read<AuthService>();
    if (auth.hasProviderProfile) {
      auth.setRole(AppRole.provider);
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => ProviderHomeScreen(providerId: auth.providerId),
        ),
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => const ProviderRegistrationScreen(),
        ),
      );
    }
  }
}

/// Role-selection card. [filled] = the primary Safety-Orange card; otherwise a
/// white card with a Deep-Navy outline.
class _RoleCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool filled;
  final VoidCallback onTap;

  const _RoleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.filled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fg = filled ? Colors.white : colorScheme.onSurface;
    return Material(
      color: filled ? AppColors.primary : colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: filled
                ? null
                : Border.all(color: AppColors.navy, width: 1.5),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: filled
                      ? Colors.white.withValues(alpha: 0.2)
                      : colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon,
                    size: 26, color: filled ? Colors.white : AppColors.primary),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(color: fg),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: filled
                              ? Colors.white.withValues(alpha: 0.85)
                              : colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios,
                  size: 16,
                  color: filled
                      ? Colors.white.withValues(alpha: 0.7)
                      : colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
