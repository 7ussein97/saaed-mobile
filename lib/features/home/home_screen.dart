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
            return const Center(child: CircularProgressIndicator());
          }

          return SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    // Minus the vertical padding, so the column fills the
                    // viewport exactly and the spacers have real room.
                    minHeight:
                        (constraints.maxHeight - 32).clamp(0, double.infinity),
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: LanguageSwitcher(),
                        ),

                        const Spacer(flex: 2),

                        _BrandMark(l10n: l10n),

                        const Spacer(flex: 3),

                        _HelpCard(
                          title: l10n.iNeedHelp,
                          subtitle: l10n.requestTowingService,
                          onTap: () {
                            context
                                .read<AuthService>()
                                .setRole(AppRole.requester);
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (context) =>
                                    const RequesterHomeScreen(),
                              ),
                            );
                          },
                        ),

                        const Spacer(flex: 2),

                        // Quiet secondary action — the provider side is a
                        // separate job, not an equal half of the first screen.
                        TextButton(
                          onPressed: () => _goProvider(context),
                          style: TextButton.styleFrom(
                            foregroundColor:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            minimumSize: const Size(0, 48),
                          ),
                          child: Text(
                            context.read<AuthService>().hasProviderProfile
                                ? l10n.imAProvider
                                : l10n.becomeAProvider,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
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

/// Badge, wordmark, tagline and the round-the-clock reassurance, as one block
/// so the screen reads top-to-bottom: who we are → what you tap.
class _BrandMark extends StatelessWidget {
  final AppLocalizations l10n;

  const _BrandMark({required this.l10n});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            color: AppColors.accent,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.accent.withValues(alpha: 0.35),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: const Icon(Icons.local_shipping,
              size: 46, color: Colors.white),
        ),
        const SizedBox(height: 24),
        Text(
          l10n.appName,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.displayLarge,
        ),
        const SizedBox(height: 8),
        Text(
          l10n.appTagline,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.success,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                l10n.emergencyService,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The single primary action on the screen: a filled Safety-Orange card.
class _HelpCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _HelpCard({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.sos_rounded,
                    size: 28, color: Colors.white),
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
                          ?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.white.withValues(alpha: 0.88),
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right,
                  size: 24, color: Colors.white.withValues(alpha: 0.75)),
            ],
          ),
        ),
      ),
    );
  }
}
