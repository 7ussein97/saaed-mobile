import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';

/// Screen for tracking the assigned provider in real-time.
/// 
/// Shows:
/// - Live map with provider movement
/// - Provider details
/// - ETA updates
/// - Status updates
/// - Cancel/Complete actions
class RequestTrackingScreen extends StatefulWidget {
  const RequestTrackingScreen({super.key});

  @override
  State<RequestTrackingScreen> createState() => _RequestTrackingScreenState();
}

class _RequestTrackingScreenState extends State<RequestTrackingScreen> {
  @override
  void initState() {
    super.initState();
    // Ensure polling is started when screen opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<RequesterState>().ensurePolling();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<RequesterState>(
      builder: (context, requesterState, _) {
        final request = requesterState.currentRequest;
        final provider = request?.assignedProvider;

        return Scaffold(
          body: Stack(
            children: [
              // Map with live tracking
              AppMap(
                userLocation: requesterState.userLocation,
                providerLocation: provider?.currentLocation,
                showUserMarker: true,
                showProviderMarker: provider != null,
              ),

              // Top bar
              Positioned(
                top: MediaQuery.of(context).padding.top + 16,
                left: 16,
                right: 16,
                child: _buildTopBar(context, requesterState),
              ),

              // Bottom panel
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _buildBottomPanel(context, requesterState),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopBar(BuildContext context, RequesterState state) {
    return Row(
      children: [
        // Close button
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () {
              _showCancelConfirmation(context, state);
            },
          ),
        ),
        const Spacer(),
        // Refresh button
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: IconButton(
            icon: const Icon(Icons.refresh, color: AppColors.accent),
            onPressed: () => state.manualRefresh(),
            tooltip: 'Refresh status',
          ),
        ),
        const SizedBox(width: 8),
        // Status badge
        if (state.currentRequest != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _getStatusColor(state.currentRequest!.status),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  state.currentRequest!.status.displayName,
                  style: const TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Color _getStatusColor(RequestStatus status) {
    switch (status) {
      case RequestStatus.searching:
      case RequestStatus.pending:
        return AppColors.info;
      case RequestStatus.accepted:
        return AppColors.accent;
      case RequestStatus.arrived:
        return AppColors.success;
      case RequestStatus.inProgress:
        return AppColors.warning;
      case RequestStatus.completed:
        return AppColors.success;
      case RequestStatus.cancelled:
        return AppColors.error;
    }
  }

  Widget _buildBottomPanel(BuildContext context, RequesterState state) {
    final request = state.currentRequest;
    final provider = request?.assignedProvider;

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
          const SizedBox(height: 20),

          // Status indicator
          if (request != null)
            StatusIndicator(
              status: request.status,
              etaMinutes: request.estimatedArrivalMinutes,
            ),

          const SizedBox(height: 20),

          // Provider card (when assigned)
          if (provider != null)
            ProviderCard(
              provider: provider,
              distanceKm: state.userLocation != null
                  ? provider.distanceToUser(state.userLocation!)
                  : null,
              etaMinutes: request?.estimatedArrivalMinutes,
              showActions: true,
              onCall: () => _handleCall(context, provider),
            ),

          // Waiting for provider state (no provider assigned yet)
          if (provider == null && request != null && 
              (request.status == RequestStatus.searching || request.status == RequestStatus.pending))
            _buildWaitingForProviderState(context),

          // Searching state
          if (state.isSearching) _buildSearchingState(context),

          // Error state
          if (state.errorMessage != null) _buildErrorState(context, state),

          const SizedBox(height: 20),

          // Action buttons based on status
          if (request != null) _buildActionButtons(context, state, request),
        ],
      ),
    );
  }

  Widget _buildWaitingForProviderState(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.info.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.info.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          const SizedBox(
            width: 48,
            height: 48,
            child: CircularProgressIndicator(
              color: AppColors.info,
              strokeWidth: 3,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Waiting for a provider to accept',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.info,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Your request has been sent to nearby tow truck operators.\nYou will be notified when someone accepts.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.touch_app, size: 16, color: AppColors.textTertiary),
              const SizedBox(width: 4),
              Text(
                'Tap refresh to check for updates',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchingState(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 20),
        const CircularProgressIndicator(color: AppColors.accent),
        const SizedBox(height: 16),
        Text(
          'Finding nearest available provider...',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Please wait, this may take a moment',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildErrorState(BuildContext context, RequesterState state) {
    return Column(
      children: [
        const SizedBox(height: 20),
        Icon(
          Icons.error_outline,
          size: 48,
          color: AppColors.error,
        ),
        const SizedBox(height: 16),
        Text(
          state.errorMessage!,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: AppColors.error,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        SecondaryButton(
          label: 'Go Back',
          onPressed: () {
            state.reset();
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }

  Widget _buildActionButtons(
    BuildContext context,
    RequesterState state,
    TowRequestModel request,
  ) {
    switch (request.status) {
      case RequestStatus.searching:
      case RequestStatus.pending:
      case RequestStatus.accepted:
        return SecondaryButton(
          label: 'Cancel Request',
          icon: Icons.close,
          borderColor: AppColors.error,
          onPressed: () => _showCancelConfirmation(context, state),
        );

      case RequestStatus.arrived:
        return EmergencyButton(
          label: 'Confirm Pickup',
          icon: Icons.check,
          backgroundColor: AppColors.success,
          onPressed: () {
            // Provider will start the job
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Provider has arrived. Please meet them at your vehicle.'),
                backgroundColor: AppColors.success,
              ),
            );
          },
        );

      case RequestStatus.inProgress:
        return Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.local_shipping,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Your vehicle is being towed',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppColors.warning,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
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
              'Service Completed!',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: AppColors.success,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Thank you for using Saaed',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            EmergencyButton(
              label: 'Done',
              icon: Icons.home,
              backgroundColor: AppColors.primary,
              onPressed: () {
                state.reset();
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
            ),
          ],
        );

      case RequestStatus.cancelled:
        return EmergencyButton(
          label: 'Go Back',
          icon: Icons.arrow_back,
          backgroundColor: AppColors.primary,
          onPressed: () {
            state.reset();
            Navigator.of(context).pop();
          },
        );
    }
  }

  void _showCancelConfirmation(BuildContext context, RequesterState state) {
    if (state.currentRequest?.canBeCancelled != true) {
      Navigator.of(context).pop();
      return;
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel Request?'),
        content: const Text(
          'Are you sure you want to cancel this request? '
          'If a provider is already on the way, please contact them directly.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('No, Keep'),
          ),
          TextButton(
            onPressed: () {
              state.cancelRequest();
              Navigator.of(context).pop();
              Navigator.of(context).pop();
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Yes, Cancel'),
          ),
        ],
      ),
    );
  }

  void _handleCall(BuildContext context, ServiceProviderModel provider) {
    // TODO: Implement actual phone call using url_launcher
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Calling ${provider.phoneNumber}...'),
        action: SnackBarAction(
          label: 'Copy',
          onPressed: () {
            // Copy number to clipboard
          },
        ),
      ),
    );
  }
}
