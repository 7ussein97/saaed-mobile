import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';
import 'provider_home_screen.dart';

/// Screen for managing an active towing job.
/// 
/// Shows:
/// - Map with user location and route
/// - Job details
/// - Status progression buttons
/// - Cancellation detection
class ActiveJobScreen extends StatefulWidget {
  const ActiveJobScreen({super.key});

  @override
  State<ActiveJobScreen> createState() => _ActiveJobScreenState();
}

class _ActiveJobScreenState extends State<ActiveJobScreen> {
  bool _cancellationDialogShown = false;

  @override
  Widget build(BuildContext context) {
    return Consumer<ProviderState>(
      builder: (context, providerState, _) {
        final job = providerState.activeJob;

        // Check for cancellation
        if (providerState.jobWasCancelled && !_cancellationDialogShown) {
          _cancellationDialogShown = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showCancellationDialog(context, providerState);
          });
        }

        // If no active job, go back to home
        if (job == null && !providerState.jobWasCancelled) {
          return const ProviderHomeScreen();
        }

        if (job == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        return Scaffold(
          body: Stack(
            children: [
              // Map showing route to user with navigation
              AppMap(
                userLocation: job.pickupLocation,
                providerLocation: providerState.currentProvider?.currentLocation,
                showUserMarker: true,
                showProviderMarker: true,
                showRoute: job.status == RequestStatus.accepted,
                showRouteInfo: job.status == RequestStatus.accepted,
                preserveCameraPosition: true,
              ),

              // Top bar
              Positioned(
                top: MediaQuery.of(context).padding.top + 16,
                left: 16,
                right: 16,
                child: _buildTopBar(context, job),
              ),

              // Bottom panel
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _buildBottomPanel(context, providerState, job),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showCancellationDialog(BuildContext context, ProviderState state) {
    final l10n = AppLocalizations.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.cancel, color: AppColors.error, size: 48),
        title: Text(l10n.requestCancelled),
        content: Text(
          state.cancellationMessage ?? l10n.customerCancelled,
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _cancellationDialogShown = false; // Reset flag
              state.handleCancelledJob();
              // Navigate back to provider home
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(
                  builder: (context) => ChangeNotifierProvider.value(
                    value: state,
                    child: const ProviderHomeScreen(),
                  ),
                ),
                (route) => false, // Remove all previous routes
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
            ),
            child: Text(l10n.backToDashboard),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, TowRequestModel job) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        // Status badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: _getStatusColor(job.status),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                job.status.displayName,
                style: const TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        // Navigate button
        Container(
          decoration: BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.3),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: IconButton(
            icon: const Icon(Icons.navigation, color: Colors.white),
            onPressed: () => _openNavigation(context, job),
            tooltip: l10n.navigate,
          ),
        ),
      ],
    );
  }

  Color _getStatusColor(RequestStatus status) {
    switch (status) {
      case RequestStatus.accepted:
        return AppColors.accent;
      case RequestStatus.arrived:
        return AppColors.success;
      case RequestStatus.inProgress:
        return AppColors.warning;
      case RequestStatus.completed:
        return AppColors.success;
      default:
        return AppColors.textSecondary;
    }
  }

  Widget _buildBottomPanel(
    BuildContext context,
    ProviderState state,
    TowRequestModel job,
  ) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        MediaQuery.of(context).padding.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Job details
          _buildJobDetails(context, state, job),

          const SizedBox(height: 24),

          // Status-based action button
          _buildActionButton(context, state, job),
        ],
      ),
    );
  }

  Widget _buildJobDetails(
    BuildContext context,
    ProviderState state,
    TowRequestModel job,
  ) {
    final l10n = AppLocalizations.of(context);
    final distance = state.currentProvider?.distanceToUser(job.pickupLocation);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          // Location
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.userMarker.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.location_on,
                  color: AppColors.userMarker,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.pickupLocation,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      job.pickupLocation.address ?? l10n.customerLocation,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (distance != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${distance.toStringAsFixed(1)} km',
                    style: const TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                    ),
                  ),
                ),
            ],
          ),

          if (job.vehicleDescription != null) ...[
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(
                  Icons.directions_car,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Text(
                  job.vehicleDescription!,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ],
            ),
          ],

          if (job.problemDescription != null) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    job.problemDescription!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionButton(
    BuildContext context,
    ProviderState state,
    TowRequestModel job,
  ) {
    final l10n = AppLocalizations.of(context);
    
    switch (job.status) {
      case RequestStatus.accepted:
        return Column(
          children: [
            EmergencyButton(
              label: l10n.iveArrived,
              icon: Icons.location_on,
              backgroundColor: AppColors.success,
              onPressed: () => state.markArrived(),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.tapWhenArrived,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textTertiary,
              ),
            ),
          ],
        );

      case RequestStatus.arrived:
        return Column(
          children: [
            // Disabled "On Duty" button
            EmergencyButton(
              label: l10n.onDuty,
              icon: Icons.check_circle,
              backgroundColor: AppColors.textTertiary,
              onPressed: null, // Disabled
            ),
            const SizedBox(height: 16),
            // "Finish" button
            EmergencyButton(
              label: l10n.finish,
              icon: Icons.check_circle,
              backgroundColor: AppColors.success,
              onPressed: () => _showFinishConfirmation(context, state),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.tapWhenComplete,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textTertiary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        );

      case RequestStatus.inProgress:
        // Also show finish button for inProgress status (in case it was set)
        return Column(
          children: [
            EmergencyButton(
              label: l10n.finish,
              icon: Icons.check_circle,
              backgroundColor: AppColors.success,
              onPressed: () => _showFinishConfirmation(context, state),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.tapWhenComplete,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textTertiary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        );

      case RequestStatus.completed:
        return Column(
          children: [
            const Icon(
              Icons.check_circle,
              color: AppColors.success,
              size: 64,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.jobCompleted,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: AppColors.success,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Great work! Ready for the next job?',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            EmergencyButton(
              label: l10n.backToDashboard,
              icon: Icons.home,
              backgroundColor: AppColors.primary,
              onPressed: () => _handleBackToDashboard(context, state),
            ),
          ],
        );

      default:
        return const SizedBox.shrink();
    }
  }

  void _showFinishConfirmation(BuildContext context, ProviderState state) {
    final l10n = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.finishJob),
        content: Text(
          l10n.confirmComplete,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.notYet),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              state.completeJob();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
            ),
            child: Text(l10n.yesComplete),
          ),
        ],
      ),
    );
  }

  void _showCompleteConfirmation(BuildContext context, ProviderState state) {
    final l10n = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.completeJobQuestion),
        content: Text(
          l10n.confirmComplete,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.notYet),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              state.completeJob();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
            ),
            child: Text(l10n.yesComplete),
          ),
        ],
      ),
    );
  }

  void _openNavigation(BuildContext context, TowRequestModel job) {
    // TODO: Implement actual navigation using url_launcher
    // Example: launch Google Maps or Apple Maps
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Navigate to: ${job.pickupLocation.latitude}, ${job.pickupLocation.longitude}',
        ),
        action: SnackBarAction(
          label: 'Copy',
          onPressed: () {
            // Copy coordinates to clipboard
          },
        ),
      ),
    );
  }

  Future<void> _handleBackToDashboard(BuildContext context, ProviderState state) async {
    final l10n = AppLocalizations.of(context);
    // Show dialog to update location
    final shouldUpdateLocation = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.updateLocationQuestion),
        content: Text(
          l10n.updateLocationDesc,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.keepOldLocation),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
            ),
            child: Text(l10n.updateLocation),
          ),
        ],
      ),
    );

    if (!context.mounted) return;

    if (shouldUpdateLocation == true) {
      // Get current location from AppState
      final appState = context.read<AppState>();
      await appState.refreshLocation();
      
      final location = appState.currentLocation;
      if (location != null) {
        await state.resetJob(
          newLatitude: location.latitude,
          newLongitude: location.longitude,
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.locationUpdated),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } else {
        await state.resetJob();
      }
    } else {
      await state.resetJob();
    }

    if (context.mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => ChangeNotifierProvider.value(
            value: state,
            child: const ProviderHomeScreen(),
          ),
        ),
      );
    }
  }
}
