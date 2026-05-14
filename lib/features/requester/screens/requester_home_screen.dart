import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';
import 'location_picker_screen.dart';
import 'request_details_screen.dart';
import 'request_tracking_screen.dart';

/// Main screen for users requesting towing service.
class RequesterHomeScreen extends StatefulWidget {
  const RequesterHomeScreen({super.key});

  @override
  State<RequesterHomeScreen> createState() => _RequesterHomeScreenState();
}

class _RequesterHomeScreenState extends State<RequesterHomeScreen> {
  late RequesterState _requesterState;
  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final appState = context.read<AppState>();
      _requesterState = RequesterState(
        apiService: appState.apiService,
        locationService: appState.locationService,
      );
      _isInitialized = true;
      
      // Refresh location when screen opens
      appState.refreshLocation();
    }
  }

  @override
  void dispose() {
    _requesterState.dispose();
    super.dispose();
  }

  Future<void> _handleRequestTowing() async {
    // Step 1: Let user select where the car is
    final selectedLocation = await Navigator.of(context).push<LocationModel>(
      MaterialPageRoute(
        builder: (context) => const LocationPickerScreen(),
      ),
    );

    if (selectedLocation == null || !mounted) {
      return; // User cancelled
    }

    // Step 2: Get vehicle and problem details
    final details = await Navigator.of(context).push<RequestDetails>(
      MaterialPageRoute(
        builder: (context) => RequestDetailsScreen(pickupLocation: selectedLocation),
      ),
    );

    if (details == null || !mounted) {
      return; // User cancelled
    }

    // Step 3: Create the request
    await _requesterState.requestTowing(
      userLocation: selectedLocation,
      vehicleDescription: details.vehicleDescription,
      problemDescription: details.problemDescription,
    );

    if (mounted) {
      if (_requesterState.currentRequest != null) {
        // Navigate to tracking screen - even if no providers available yet
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => ChangeNotifierProvider.value(
              value: _requesterState,
              child: const RequestTrackingScreen(),
            ),
          ),
        );
      } else if (_requesterState.errorMessage != null) {
        // Show error if request creation failed
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_requesterState.errorMessage!),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _requesterState,
      child: Scaffold(
        body: Consumer2<AppState, RequesterState>(
          builder: (context, appState, requesterState, _) {
            return Stack(
              children: [
                // Map
                AppMap(
                  userLocation: appState.currentLocation,
                  showUserMarker: true,
                  showProviderMarker: false,
                ),

                // Top bar with back button
                Positioned(
                  top: MediaQuery.of(context).padding.top + 16,
                  left: 16,
                  right: 16,
                  child: Row(
                    children: [
                      _buildBackButton(context),
                      const Spacer(),
                      // API status indicator
                      if (appState.apiError != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.error,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.cloud_off, color: Colors.white, size: 16),
                              SizedBox(width: 4),
                              Text('Offline', style: TextStyle(color: Colors.white, fontSize: 12)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                // Bottom panel
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _buildBottomPanel(context, appState, requesterState),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBackButton(BuildContext context) {
    return Container(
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
        icon: const Icon(Icons.arrow_back),
        onPressed: () => Navigator.of(context).pop(),
      ),
    );
  }

  Widget _buildBottomPanel(
    BuildContext context,
    AppState appState,
    RequesterState requesterState,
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
        crossAxisAlignment: CrossAxisAlignment.start,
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

          // Location info
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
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
                      'Your Location',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      appState.currentLocation != null
                          ? '${appState.currentLocation!.latitude.toStringAsFixed(4)}, ${appState.currentLocation!.longitude.toStringAsFixed(4)}'
                          : 'Getting location...',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              // Refresh location button
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () => appState.refreshLocation(),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // API error message
          if (appState.apiError != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning, color: AppColors.warning, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      appState.apiError!,
                      style: const TextStyle(fontSize: 12, color: AppColors.warning),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Emergency button
          EmergencyButton(
            label: 'Request Towing',
            icon: Icons.local_shipping,
            isLoading: requesterState.isSearching,
            onPressed: requesterState.isSearching || appState.apiError != null 
                ? null 
                : _handleRequestTowing,
          ),

          const SizedBox(height: 16),

          // Info text
          Center(
            child: Text(
              'Cash payment to the driver',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
