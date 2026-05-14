import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/services/routing_service.dart';
import '../../data/models/models.dart';

/// Reusable map widget using OpenStreetMap (free).
/// 
/// Features:
/// - User location marker
/// - Provider location marker with live updates
/// - Pickup location marker for car position
/// - Route visualization (simplified)
/// - Customizable markers
/// 
/// TODO: Add route polylines when integrating with OSRM routing service
class AppMap extends StatefulWidget {
  final LocationModel? userLocation;
  final LocationModel? providerLocation;
  final LocationModel? pickupLocation;
  final List<ServiceProviderModel>? nearbyProviders;
  final bool showUserMarker;
  final bool showProviderMarker;
  final bool showPickupMarker;
  final bool showRoute;
  final bool showRouteInfo;
  final bool centerOnUser;
  final bool preserveCameraPosition;
  final double initialZoom;
  final void Function(double lat, double lng)? onMapTap;
  final void Function(RouteResult route)? onRouteCalculated;
  final MapController? mapController;

  const AppMap({
    super.key,
    this.userLocation,
    this.providerLocation,
    this.pickupLocation,
    this.nearbyProviders,
    this.showUserMarker = true,
    this.showProviderMarker = true,
    this.showPickupMarker = false,
    this.showRoute = false,
    this.showRouteInfo = false,
    this.centerOnUser = true,
    this.preserveCameraPosition = false,
    this.initialZoom = AppConstants.defaultZoom,
    this.onMapTap,
    this.onRouteCalculated,
    this.mapController,
  });

  @override
  State<AppMap> createState() => _AppMapState();
}

class _AppMapState extends State<AppMap> with TickerProviderStateMixin {
  late MapController _mapController;
  List<LatLng>? _routePoints;
  RouteResult? _routeInfo;
  bool _isLoadingRoute = false;
  String? _lastRouteKey;
  bool _hasUserInteracted = false;
  
  @override
  void initState() {
    super.initState();
    _mapController = widget.mapController ?? MapController();
    _fetchRouteIfNeeded();
  }

  @override
  void didUpdateWidget(AppMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    
    // Only auto-move camera on first load or if explicitly requested
    // When preserveCameraPosition is true, let user control the map freely
    if (!widget.preserveCameraPosition && !_hasUserInteracted) {
      // Animate to provider location when it updates
      if (widget.providerLocation != null &&
          oldWidget.providerLocation?.latitude != widget.providerLocation!.latitude) {
        _animateToLocation(widget.providerLocation!.toLatLng());
      }
    }

    // Fetch new route if locations changed significantly
    _fetchRouteIfNeeded();
  }

  void _animateToLocation(LatLng location) {
    _mapController.move(location, _mapController.camera.zoom);
  }

  /// Fit map to show both user and provider
  void _fitBounds() {
    if (widget.userLocation != null && widget.providerLocation != null) {
      final bounds = LatLngBounds(
        widget.userLocation!.toLatLng(),
        widget.providerLocation!.toLatLng(),
      );
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(50)),
      );
    }
  }

  /// Recenter map to show the full route
  void _recenterMap() {
    setState(() {
      _hasUserInteracted = false;
    });
    
    // Fit to show both locations
    if (widget.userLocation != null && widget.providerLocation != null) {
      final bounds = LatLngBounds(
        widget.userLocation!.toLatLng(),
        widget.providerLocation!.toLatLng(),
      );
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(80)),
      );
    } else if (widget.providerLocation != null) {
      _animateToLocation(widget.providerLocation!.toLatLng());
    } else if (widget.userLocation != null) {
      _animateToLocation(widget.userLocation!.toLatLng());
    }
  }

  /// Fetch route from OSRM if needed
  Future<void> _fetchRouteIfNeeded() async {
    if (!widget.showRoute || 
        widget.userLocation == null || 
        widget.providerLocation == null) {
      return;
    }

    // Create a key to check if we need to refetch
    // Only refetch if provider moved significantly (more than ~100m)
    final routeKey = '${widget.providerLocation!.latitude.toStringAsFixed(3)},'
        '${widget.providerLocation!.longitude.toStringAsFixed(3)}->'
        '${widget.userLocation!.latitude.toStringAsFixed(4)},'
        '${widget.userLocation!.longitude.toStringAsFixed(4)}';

    if (routeKey == _lastRouteKey || _isLoadingRoute) {
      return;
    }

    _lastRouteKey = routeKey;
    _isLoadingRoute = true;

    final result = await RoutingService.getRoute(
      startLat: widget.providerLocation!.latitude,
      startLng: widget.providerLocation!.longitude,
      endLat: widget.userLocation!.latitude,
      endLng: widget.userLocation!.longitude,
    );

    if (mounted) {
      setState(() {
        _isLoadingRoute = false;
        if (result != null) {
          _routePoints = result.points;
          _routeInfo = result;
          // Notify parent about the route
          widget.onRouteCalculated?.call(result);
        }
      });
    }
  }

  LatLng get _initialCenter {
    if (widget.userLocation != null) {
      return widget.userLocation!.toLatLng();
    }
    // Default to Dubai
    return const LatLng(25.1972, 55.2796);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _initialCenter,
        initialZoom: widget.initialZoom,
        minZoom: AppConstants.minZoom,
        maxZoom: AppConstants.maxZoom,
        onTap: widget.onMapTap != null 
            ? (_, point) => widget.onMapTap!(point.latitude, point.longitude)
            : null,
        // Detect when user interacts with the map
        onPositionChanged: (position, hasGesture) {
          if (hasGesture && !_hasUserInteracted) {
            setState(() {
              _hasUserInteracted = true;
            });
          }
        },
        // Enable all interactions
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all,
        ),
      ),
      children: [
        // Map tiles layer
        TileLayer(
          urlTemplate: MapTileUrls.cartoLight,
          userAgentPackageName: 'com.saaed.app',
          maxZoom: 19,
        ),

        // Markers layer
        MarkerLayer(
          markers: _buildMarkers(),
        ),

        // Navigation route line
        if (widget.showRoute && _routePoints != null && _routePoints!.length > 1)
          PolylineLayer(
            polylines: [
              // Shadow/outline for better visibility
              Polyline(
                points: _routePoints!,
                color: AppColors.primary.withValues(alpha: 0.4),
                strokeWidth: 10,
              ),
              // Main route line
              Polyline(
                points: _routePoints!,
                color: AppColors.accent,
                strokeWidth: 6,
              ),
            ],
          )
        // Fallback to straight line while loading or if route fails
        else if (widget.showRoute && widget.userLocation != null && widget.providerLocation != null)
          PolylineLayer(
            polylines: [
              Polyline(
                points: [
                  widget.providerLocation!.toLatLng(),
                  widget.userLocation!.toLatLng(),
                ],
                color: AppColors.accent.withValues(alpha: 0.5),
                strokeWidth: 4,
                pattern: const StrokePattern.dotted(spacingFactor: 2),
              ),
            ],
          ),
      ],
    ),
    
    // Route info overlay
    if (widget.showRouteInfo && _routeInfo != null)
      Positioned(
        top: 16,
        left: 16,
        right: 16,
        child: _RouteInfoCard(
          routeInfo: _routeInfo!,
          isLoading: _isLoadingRoute,
        ),
      ),
    
    // Loading indicator
    if (_isLoadingRoute && widget.showRoute)
      Positioned(
        top: 16,
        right: 16,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 4,
              ),
            ],
          ),
          child: const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.accent,
            ),
          ),
        ),
      ),

    // Recenter button (shows when user has panned away)
    if (_hasUserInteracted && widget.showRoute)
      Positioned(
        bottom: 16,
        right: 16,
        child: FloatingActionButton.small(
          heroTag: 'recenter',
          backgroundColor: AppColors.surface,
          onPressed: _recenterMap,
          child: const Icon(
            Icons.my_location,
            color: AppColors.accent,
          ),
        ),
      ),
    ],
    );
  }

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];

    // User location marker
    if (widget.showUserMarker && widget.userLocation != null) {
      markers.add(
        Marker(
          point: widget.userLocation!.toLatLng(),
          width: 50,
          height: 50,
          child: const _UserMarker(),
        ),
      );
    }

    // Pickup/Car location marker
    if (widget.showPickupMarker && widget.pickupLocation != null) {
      markers.add(
        Marker(
          point: widget.pickupLocation!.toLatLng(),
          width: 50,
          height: 50,
          child: const _PickupMarker(),
        ),
      );
    }

    // Provider location marker
    if (widget.showProviderMarker && widget.providerLocation != null) {
      markers.add(
        Marker(
          point: widget.providerLocation!.toLatLng(),
          width: 50,
          height: 50,
          child: const _ProviderMarker(),
        ),
      );
    }

    // Nearby providers markers
    if (widget.nearbyProviders != null) {
      for (final provider in widget.nearbyProviders!) {
        markers.add(
          Marker(
            point: provider.currentLocation.toLatLng(),
            width: 40,
            height: 40,
            child: _NearbyProviderMarker(provider: provider),
          ),
        );
      }
    }

    return markers;
  }
}

/// Pickup/Car location marker widget
class _PickupMarker extends StatelessWidget {
  const _PickupMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: AppColors.accent,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.4),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Icon(
        Icons.directions_car,
        color: Colors.white,
        size: 28,
      ),
    );
  }
}

/// User location marker widget
class _UserMarker extends StatelessWidget {
  const _UserMarker();

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Pulse animation ring
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.userMarker.withValues(alpha: 0.2),
          ),
        ),
        // Outer ring
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.userMarker.withValues(alpha: 0.3),
            border: Border.all(color: Colors.white, width: 2),
          ),
        ),
        // Inner dot
        Container(
          width: 16,
          height: 16,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.userMarker,
          ),
        ),
      ],
    );
  }
}

/// Provider (tow truck) location marker widget
class _ProviderMarker extends StatelessWidget {
  const _ProviderMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: AppColors.providerMarker,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: AppColors.providerMarker.withValues(alpha: 0.4),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Icon(
        Icons.local_shipping,
        color: Colors.white,
        size: 28,
      ),
    );
  }
}

/// Small marker for nearby available providers
class _NearbyProviderMarker extends StatelessWidget {
  final ServiceProviderModel provider;

  const _NearbyProviderMarker({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: provider.isAvailable ? AppColors.available : AppColors.unavailable,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Text(
          provider.vehicleType.icon,
          style: const TextStyle(fontSize: 16),
        ),
      ),
    );
  }
}

/// Route information card overlay
class _RouteInfoCard extends StatelessWidget {
  final RouteResult routeInfo;
  final bool isLoading;

  const _RouteInfoCard({
    required this.routeInfo,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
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
          // Navigation icon
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.navigation,
              color: AppColors.accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          
          // Distance
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                routeInfo.formattedDistance,
                style: const TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                'distance',
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          
          const SizedBox(width: 24),
          
          // Divider
          Container(
            width: 1,
            height: 32,
            color: AppColors.border,
          ),
          
          const SizedBox(width: 24),
          
          // ETA
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                routeInfo.formattedDuration,
                style: const TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.accent,
                ),
              ),
              Text(
                'ETA',
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          
          if (isLoading) ...[
            const SizedBox(width: 12),
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.accent,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
