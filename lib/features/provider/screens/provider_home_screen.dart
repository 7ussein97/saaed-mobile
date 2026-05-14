import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';
import 'active_job_screen.dart';

/// Main screen for service providers (tow truck operators).
class ProviderHomeScreen extends StatefulWidget {
  /// Optional provider ID to load a specific provider (from registration)
  final int? providerId;
  
  const ProviderHomeScreen({super.key, this.providerId});

  @override
  State<ProviderHomeScreen> createState() => _ProviderHomeScreenState();
}

class _ProviderHomeScreenState extends State<ProviderHomeScreen> {
  late ProviderState _providerState;
  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final appState = context.read<AppState>();
      _providerState = ProviderState(
        apiService: appState.apiService,
      );
      _providerState.initialize(providerId: widget.providerId);
      _isInitialized = true;
    }
  }

  @override
  void dispose() {
    _providerState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _providerState,
      child: Consumer<ProviderState>(
        builder: (context, providerState, _) {
          // Navigate to active job screen if there's an active job
          if (providerState.activeJob != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (context) => ChangeNotifierProvider.value(
                    value: _providerState,
                    child: const ActiveJobScreen(),
                  ),
                ),
              );
            });
          }

          return Scaffold(
            backgroundColor: AppColors.background,
            body: SafeArea(
              child: Column(
                children: [
                  _buildHeader(context, providerState),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Availability toggle
                          AvailabilityToggle(
                            isAvailable: providerState.isAvailable,
                            isLoading: providerState.isLoading,
                            onChanged: (_) => providerState.toggleAvailability(),
                          ),

                          const SizedBox(height: 32),

                          // Stats (when available)
                          if (providerState.currentProvider != null)
                            _buildStats(context, providerState),

                          const SizedBox(height: 32),

                          // Incoming requests
                          if (providerState.isAvailable) ...[
                            _buildIncomingRequests(context, providerState),
                          ] else ...[
                            _buildOfflineMessage(context),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(BuildContext context, ProviderState state) {
    final provider = state.currentProvider;
    final appState = context.read<AppState>();

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Back button
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          const SizedBox(width: 16),

          // Provider info
          if (provider != null) ...[
            Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  provider.name.split(' ').map((n) => n[0]).take(2).join(),
                  style: const TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    provider.name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Row(
                    children: [
                      Text(
                        provider.vehicleType.icon,
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        provider.vehicleType.displayName,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '• ${provider.vehiclePlate}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ] else
            Expanded(
              child: Text(
                AppLocalizations.of(context).providerDashboard,
                style: const TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          
          // API status
          if (appState.apiError != null)
            const Icon(Icons.cloud_off, color: AppColors.error, size: 20),
        ],
      ),
    );
  }

  Widget _buildStats(BuildContext context, ProviderState state) {
    final provider = state.currentProvider!;
    final l10n = AppLocalizations.of(context);

    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.star,
            iconColor: Colors.amber,
            value: provider.rating.toStringAsFixed(1),
            label: l10n.rating,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatCard(
            icon: Icons.check_circle,
            iconColor: AppColors.success,
            value: provider.completedJobs.toString(),
            label: l10n.jobs,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatCard(
            icon: Icons.location_on,
            iconColor: AppColors.info,
            value: '${provider.serviceRadiusKm.toInt()}',
            label: l10n.kmRadius,
          ),
        ),
      ],
    );
  }

  Widget _buildIncomingRequests(BuildContext context, ProviderState state) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              l10n.incomingRequests,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (state.incomingRequests.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  state.incomingRequests.length.toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const Spacer(),
            // Manual refresh button
            IconButton(
              icon: const Icon(Icons.refresh, color: AppColors.accent),
              onPressed: () => state.refreshRequests(),
              tooltip: l10n.retry,
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (state.incomingRequests.isEmpty)
          _buildEmptyState(
            context,
            icon: Icons.hourglass_empty,
            title: l10n.noRequestsYet,
            subtitle: l10n.waitingForCustomers,
          )
        else
          ...state.incomingRequests.map(
            (request) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _IncomingRequestCard(
                request: request,
                currentProvider: state.currentProvider!,
                onAccept: () async {
                  final success = await state.acceptRequest(request);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(success 
                            ? l10n.requestAccepted 
                            : l10n.error),
                        backgroundColor: success ? AppColors.success : AppColors.error,
                      ),
                    );
                  }
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildOfflineMessage(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _buildEmptyState(
      context,
      icon: Icons.cloud_off,
      title: l10n.youreOffline,
      subtitle: l10n.toggleToReceiveRequests,
    );
  }

  Widget _buildEmptyState(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(
            icon,
            size: 48,
            color: AppColors.textTertiary,
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  const _StatCard({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Icon(icon, color: iconColor, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'Outfit',
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Outfit',
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _IncomingRequestCard extends StatelessWidget {
  final TowRequestModel request;
  final ServiceProviderModel currentProvider;
  final VoidCallback onAccept;

  const _IncomingRequestCard({
    required this.request,
    required this.currentProvider,
    required this.onAccept,
  });

  @override
  Widget build(BuildContext context) {
    final distance = currentProvider.distanceToUser(request.pickupLocation);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.accent, width: 2),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with urgency indicator
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning, size: 16, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      'REQUEST #${request.id}',
                      style: const TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                '${distance.toStringAsFixed(1)} km',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Location
          Row(
            children: [
              const Icon(
                Icons.location_on,
                color: AppColors.userMarker,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${request.pickupLocation.latitude.toStringAsFixed(4)}, ${request.pickupLocation.longitude.toStringAsFixed(4)}',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),

          if (request.vehicleDescription != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.directions_car,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  request.vehicleDescription!,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ],

          if (request.problemDescription != null) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    request.problemDescription!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 20),

          // Accept button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onAccept,
              icon: const Icon(Icons.check),
              label: Text(AppLocalizations.of(context).acceptJob),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
