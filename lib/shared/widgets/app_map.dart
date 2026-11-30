import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import '../../core/services/routing_service.dart';
import '../../data/models/models.dart';

/// Colour matrix that turns the standard (light) OpenStreetMap raster tiles
/// into a dark basemap.
///
/// Each row is the same steep gain on luminance (every row sums to 1.9, so
/// neutral greys stay neutral) plus an opponent-colour term that keeps the
/// hue of whatever the pixel was: red against cyan, green against magenta,
/// blue against yellow. The gain is deliberately steeper than the tiles' own
/// contrast, which is what pulls the near-white road fills clear of the
/// near-white land instead of crushing both into the same black.
///
/// Output: land #20242C, minor-road fills #303E60 — a step lighter than the
/// land they cross (1.47:1), with their grey casings pushed to black so
/// streets read as ribbons rather than trenches — classified roads warmer and
/// lighter still (#5B0000 motorway through #516500 secondary), water #000055,
/// parkland #006100, woodland #001500 and built-up blocks close to black.
/// Labels keep their own polarity: the glyphs go black and it is their white
/// halo, which lands on the road tone, that carries them over the land.
const ColorFilter _darkTileFilter = ColorFilter.matrix(<double>[
  3.070, -0.300, -0.870, 0, -436.5, //
  -0.130, 2.850, -0.820, 0, -422.6, //
  -0.830, -0.450, 3.180, 0, -388.5, //
  0, 0, 0, 1, 0, //
]);

/// Standard OpenStreetMap raster tiles.
///
/// OpenStreetMap publishes no dark tile server, so the dark theme renders the
/// same tiles through [_darkTileFilter]. Only the tiles are filtered —
/// markers, route polylines and overlays are drawn in layers above it and keep
/// their brand colours.
class OsmTileLayer extends StatelessWidget {
  const OsmTileLayer({super.key});

  @override
  Widget build(BuildContext context) {
    final tiles = TileLayer(
      urlTemplate: MapTileUrls.osmStandard,
      userAgentPackageName: AppConstants.packageIdentifier,
      maxZoom: AppConstants.maxZoom,
    );

    if (Theme.of(context).brightness != Brightness.dark) return tiles;
    return ColorFiltered(colorFilter: _darkTileFilter, child: tiles);
  }
}

/// Attribution required by the OpenStreetMap tile usage policy.
///
/// Kept permanently visible — it is a licence condition, not decoration — and
/// opens the OpenStreetMap copyright page when tapped. [AppMap] gives it a
/// band of its own, clear of the map's controls and of whatever the host
/// screen stacks over the map.
class OsmAttribution extends StatelessWidget {
  const OsmAttribution({super.key});

  Future<void> _openLicence() async {
    try {
      await launchUrl(
        Uri.parse(AppConstants.osmCopyrightUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {/* ignore — the credit itself stays on screen */}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: _openLicence,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '© OpenStreetMap contributors',
          textDirection: TextDirection.ltr,
          style: TextStyle(
            fontSize: 10,
            height: 1.2,
            fontWeight: FontWeight.w500,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Reusable map widget using OpenStreetMap (free).
///
/// Features:
/// - User location marker
/// - Provider location marker with live updates (smoothly interpolated,
///   rotated by travel bearing)
/// - Pickup and drop-off markers
/// - OSRM route polyline with distance/ETA card and auto fit-bounds
/// - Animated camera moves
/// - Colour-filtered OpenStreetMap tiles when the app theme is dark
class AppMap extends StatefulWidget {
  final LocationModel? userLocation;
  final LocationModel? providerLocation;
  final LocationModel? pickupLocation;
  final LocationModel? dropoffLocation;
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

  /// Explicit route endpoints. When both are set (and [showRoute] is true),
  /// the route is drawn between them and the camera auto-fits to include the
  /// whole route. When null, falls back to provider -> pickup routing.
  final LocationModel? routeStart;
  final LocationModel? routeEnd;

  /// When true, a floating button overlay lets the user toggle the map between
  /// minimized (compact, fixed height) and maximized (fills its parent).
  /// The widget reports the state back via [onExpandedChanged] so the parent
  /// screen can resize the slot.
  final bool minimizable;
  final void Function(bool isExpanded)? onExpandedChanged;
  final bool initiallyExpanded;

  /// When true, the camera animates to keep the provider marker in view as its
  /// location updates (used on the customer tracking screen).
  final bool followProvider;

  /// Moves the OpenStreetMap credit to the top of the map, under the map's own
  /// controls, clear of the screen's own top bar. The credit has to stay
  /// visible — it is a licence condition — so screens that stack a panel over
  /// the bottom of the map set this rather than letting the panel bury it.
  final bool attributionOnTop;

  /// Height of the host screen's own floating top chrome, measured from below
  /// the status bar. Everything the map draws at the top — the minimize
  /// toggle, the route card, the credit — starts below it, so none of them can
  /// land under an app bar or a close button.
  ///
  /// Defaults to a standard round-button bar whenever [attributionOnTop] is
  /// set, since that flag already marks the screens that float a bar over the
  /// map; pass a value when the bar is a different height.
  final double? topChromeInset;

  /// Extra room at the bottom of the map for a sheet or panel that overlays
  /// it. The credit and the recenter button sit above it rather than behind
  /// the sheet.
  final double attributionBottomInset;

  const AppMap({
    super.key,
    this.userLocation,
    this.providerLocation,
    this.pickupLocation,
    this.dropoffLocation,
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
    this.routeStart,
    this.routeEnd,
    this.minimizable = false,
    this.onExpandedChanged,
    this.initiallyExpanded = true,
    this.followProvider = false,
    this.attributionOnTop = false,
    this.topChromeInset,
    this.attributionBottomInset = 0,
  });

  @override
  State<AppMap> createState() => _AppMapState();
}

class _AppMapState extends State<AppMap> with TickerProviderStateMixin {
  static const Duration _cameraAnimDuration = Duration(milliseconds: 600);
  static const Duration _markerAnimDuration = Duration(milliseconds: 1000);

  /// Gap the overlays keep from the edges of the map and from each other, so
  /// the controls, the route card, the recenter button and the credit each
  /// own their band instead of stacking on top of one another.
  static const double _overlayInset = 12;

  /// Height assumed for a host screen's floating top bar — a round icon
  /// button with room to breathe — when the screen states no
  /// [AppMap.topChromeInset] of its own.
  static const double _hostChromeHeight = 56;

  late MapController _mapController;
  late final AnimationController _markerAnimController;
  AnimationController? _cameraAnimController;

  List<LatLng>? _routePoints;
  RouteResult? _routeInfo;
  bool _isLoadingRoute = false;
  String? _lastRouteKey;
  String? _lastFitKey;
  bool _hasUserInteracted = false;
  bool _mapReady = false;
  late bool _isExpanded;

  // Provider marker interpolation between GPS updates.
  LatLng? _markerFrom;
  LatLng? _markerTo;
  double? _providerBearing;

  @override
  void initState() {
    super.initState();
    _mapController = widget.mapController ?? MapController();
    _isExpanded = widget.initiallyExpanded;
    _markerAnimController =
        AnimationController(vsync: this, duration: _markerAnimDuration)
          ..addListener(() {
            if (mounted) setState(() {});
          });
    _fetchRouteIfNeeded();
  }

  @override
  void dispose() {
    _cameraAnimController?.dispose();
    _markerAnimController.dispose();
    super.dispose();
  }

  void _toggleExpanded() {
    setState(() => _isExpanded = !_isExpanded);
    widget.onExpandedChanged?.call(_isExpanded);
  }

  /// Effective route endpoints: explicit routeStart/routeEnd when both are
  /// set, otherwise the legacy provider -> pickup pair.
  LocationModel? get _routeStart =>
      widget.routeStart != null && widget.routeEnd != null
          ? widget.routeStart
          : widget.providerLocation;

  LocationModel? get _routeEnd =>
      widget.routeStart != null && widget.routeEnd != null
          ? widget.routeEnd
          : widget.userLocation;

  bool get _hasExplicitRoute =>
      widget.routeStart != null && widget.routeEnd != null;

  double get _topChromeInset =>
      widget.topChromeInset ??
      (widget.attributionOnTop ? _hostChromeHeight : 0);

  @override
  void didUpdateWidget(AppMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    final newLoc = widget.providerLocation;
    final oldLoc = oldWidget.providerLocation;
    final providerMoved = newLoc != null &&
        oldLoc != null &&
        (oldLoc.latitude != newLoc.latitude ||
            oldLoc.longitude != newLoc.longitude);

    if (providerMoved) {
      final from = _providerMarkerPoint ?? oldLoc.toLatLng();
      final to = newLoc.toLatLng();
      _markerFrom = from;
      _markerTo = to;
      if (from.latitude != to.latitude || from.longitude != to.longitude) {
        _providerBearing = const Distance().bearing(from, to);
      }
      _markerAnimController.forward(from: 0);
    } else if (oldLoc == null && newLoc != null) {
      _markerFrom = null;
      _markerTo = null;
    }

    // Auto-follow the provider marker as it moves, unless the user has taken
    // manual control of the map. followProvider forces this even when
    // preserveCameraPosition is set.
    if (!_hasUserInteracted &&
        providerMoved &&
        (widget.followProvider || !widget.preserveCameraPosition)) {
      _animateToLocation(newLoc.toLatLng());
    }

    // Fetch new route if locations changed significantly
    _fetchRouteIfNeeded();
  }

  /// Currently displayed (interpolated) provider marker position.
  LatLng? get _providerMarkerPoint {
    final target = widget.providerLocation?.toLatLng();
    final from = _markerFrom;
    final to = _markerTo;
    if (from == null || to == null || target == null) return target;
    final t = Curves.easeInOut.transform(_markerAnimController.value);
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }

  /// Smoothly tween the camera to [dest] instead of jumping.
  void _animatedMapMove(LatLng dest, double zoom) {
    if (!_mapReady) return;
    final previous = _cameraAnimController;
    _cameraAnimController = null;
    previous?.dispose();

    final camera = _mapController.camera;
    final latTween =
        Tween<double>(begin: camera.center.latitude, end: dest.latitude);
    final lngTween =
        Tween<double>(begin: camera.center.longitude, end: dest.longitude);
    final zoomTween = Tween<double>(begin: camera.zoom, end: zoom);

    final controller =
        AnimationController(vsync: this, duration: _cameraAnimDuration);
    _cameraAnimController = controller;
    final animation =
        CurvedAnimation(parent: controller, curve: Curves.easeInOut);

    controller.addListener(() {
      _mapController.move(
        LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
        zoomTween.evaluate(animation),
      );
    });
    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        if (identical(_cameraAnimController, controller)) {
          _cameraAnimController = null;
          controller.dispose();
        }
      }
    });
    controller.forward();
  }

  void _animateToLocation(LatLng location) {
    if (!_mapReady) return;
    _animatedMapMove(location, _mapController.camera.zoom);
  }

  void _animatedFitBounds(LatLngBounds bounds) {
    if (!_mapReady) return;
    final target = CameraFit.bounds(
      bounds: bounds,
      padding: const EdgeInsets.all(72),
    ).fit(_mapController.camera);
    _animatedMapMove(target.center, target.zoom);
  }

  /// Recenter map to show the full route
  void _recenterMap() {
    setState(() {
      _hasUserInteracted = false;
    });

    final start = _routeStart;
    final end = _routeEnd;
    if (_routePoints != null && _routePoints!.length > 1) {
      _animatedFitBounds(LatLngBounds.fromPoints([
        ..._routePoints!,
        if (start != null) start.toLatLng(),
        if (end != null) end.toLatLng(),
      ]));
    } else if (start != null && end != null) {
      _animatedFitBounds(
        LatLngBounds.fromPoints([start.toLatLng(), end.toLatLng()]),
      );
    } else if (widget.providerLocation != null) {
      _animateToLocation(widget.providerLocation!.toLatLng());
    } else if (widget.userLocation != null) {
      _animateToLocation(widget.userLocation!.toLatLng());
    } else if (widget.pickupLocation != null) {
      _animateToLocation(widget.pickupLocation!.toLatLng());
    }
  }

  /// Fetch route from OSRM if needed
  Future<void> _fetchRouteIfNeeded() async {
    final start = _routeStart;
    final end = _routeEnd;
    if (!widget.showRoute || start == null || end == null) {
      return;
    }

    // Create a key to check if we need to refetch
    // Only refetch if the start moved significantly (more than ~100m)
    final routeKey = '${start.latitude.toStringAsFixed(3)},'
        '${start.longitude.toStringAsFixed(3)}->'
        '${end.latitude.toStringAsFixed(4)},'
        '${end.longitude.toStringAsFixed(4)}';

    if (routeKey == _lastRouteKey || _isLoadingRoute) {
      return;
    }

    _lastRouteKey = routeKey;
    _isLoadingRoute = true;

    final result = await RoutingService.getRoute(
      startLat: start.latitude,
      startLng: start.longitude,
      endLat: end.latitude,
      endLng: end.longitude,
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
      if (result != null) {
        _maybeFitRoute(routeKey);
      }
    }
  }

  /// Auto fit-bounds when explicit route endpoints change, respecting the
  /// user-gesture override (the recenter FAB restores it).
  void _maybeFitRoute(String routeKey) {
    if (!_mapReady || !_hasExplicitRoute || _hasUserInteracted) return;
    if (routeKey == _lastFitKey) return;
    final points = _routePoints;
    if (points == null || points.length < 2) return;
    _lastFitKey = routeKey;
    _animatedFitBounds(LatLngBounds.fromPoints([
      ...points,
      widget.routeStart!.toLatLng(),
      widget.routeEnd!.toLatLng(),
    ]));
  }

  LatLng get _initialCenter {
    if (widget.userLocation != null) {
      return widget.userLocation!.toLatLng();
    }
    if (widget.pickupLocation != null) {
      return widget.pickupLocation!.toLatLng();
    }
    if (widget.routeStart != null) {
      return widget.routeStart!.toLatLng();
    }
    return AppConstants.defaultLocation.toLatLng();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final routeStartPoint = _routeStart?.toLatLng();
    final routeEndPoint = _routeEnd?.toLatLng();

    final viewPadding = MediaQuery.of(context).padding;
    final showRouteCard = widget.showRouteInfo && _routeInfo != null;
    // The card carries its own spinner, so the standalone one is only for the
    // screens that track a route without showing the card.
    final showBusyChip = _isLoadingRoute && widget.showRoute && !showRouteCard;
    final showRecenter = _hasUserInteracted && widget.showRoute;
    final showControls = widget.minimizable || showRouteCard || showBusyChip;

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _initialCenter,
            initialZoom: widget.initialZoom,
            minZoom: AppConstants.minZoom,
            maxZoom: AppConstants.maxZoom,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            onMapReady: () {
              _mapReady = true;
              if (_lastRouteKey != null) _maybeFitRoute(_lastRouteKey!);
            },
            onTap: widget.onMapTap != null
                ? (_, point) =>
                    widget.onMapTap!(point.latitude, point.longitude)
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
            // Map tiles layer — OpenStreetMap, colour-filtered in the dark theme
            const OsmTileLayer(),

            // Navigation route line — Google-Maps-style double polyline
            // (white outer border + bold blue inner).
            if (widget.showRoute &&
                _routePoints != null &&
                _routePoints!.length > 1)
              PolylineLayer(
                polylines: [
                  // White border for contrast over any map tile color
                  Polyline(
                    points: _routePoints!,
                    color: Colors.white,
                    strokeWidth: 11,
                  ),
                  // Main blue route line
                  Polyline(
                    points: _routePoints!,
                    color: const Color(0xFF1A73E8), // Google Maps blue
                    strokeWidth: 7,
                  ),
                ],
              )
            // Fallback to straight line while loading or if route fails
            else if (widget.showRoute &&
                routeStartPoint != null &&
                routeEndPoint != null)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: [routeStartPoint, routeEndPoint],
                    color: AppColors.accent.withValues(alpha: 0.5),
                    strokeWidth: 4,
                    pattern: const StrokePattern.dotted(spacingFactor: 2),
                  ),
                ],
              ),

            // Markers layer (above the route line)
            MarkerLayer(
              markers: _buildMarkers(),
            ),
          ],
        ),

        // Top band: the map's controls and, on screens whose bottom is taken
        // by a panel, the credit underneath them. It starts below the status
        // bar and the host's own chrome, and stacks rather than overlaps.
        PositionedDirectional(
          top: viewPadding.top + _topChromeInset + _overlayInset,
          start: _overlayInset,
          end: _overlayInset,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showControls)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.minimizable) ...[
                      FloatingActionButton.small(
                        heroTag: 'map-toggle',
                        backgroundColor: theme.colorScheme.surface,
                        tooltip:
                            _isExpanded ? l10n.minimizeMap : l10n.maximizeMap,
                        onPressed: _toggleExpanded,
                        child: Icon(
                          _isExpanded
                              ? Icons.fullscreen_exit
                              : Icons.fullscreen,
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(width: _overlayInset),
                    ],
                    Expanded(
                      child: showRouteCard
                          ? _RouteInfoCard(
                              routeInfo: _routeInfo!,
                              isLoading: _isLoadingRoute,
                            )
                          : const SizedBox.shrink(),
                    ),
                    if (showBusyChip) ...[
                      const SizedBox(width: _overlayInset),
                      const _RouteBusyChip(),
                    ],
                  ],
                ),
              if (widget.attributionOnTop) ...[
                if (showControls) const SizedBox(height: _overlayInset),
                const Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: OsmAttribution(),
                ),
              ],
            ],
          ),
        ),

        // Bottom band: the credit on screens that leave the bottom of the map
        // free, and the recenter button opposite it.
        if (!widget.attributionOnTop || showRecenter)
          PositionedDirectional(
            bottom: viewPadding.bottom +
                widget.attributionBottomInset +
                _overlayInset,
            start: _overlayInset,
            end: _overlayInset,
            child: Row(
              children: [
                if (!widget.attributionOnTop) const OsmAttribution(),
                const Spacer(),
                if (showRecenter)
                  FloatingActionButton.small(
                    heroTag: 'recenter',
                    backgroundColor: theme.colorScheme.surface,
                    onPressed: _recenterMap,
                    child: const Icon(
                      Icons.my_location,
                      color: AppColors.accent,
                    ),
                  ),
              ],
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
          width: UserLocationMarker.size,
          height: UserLocationMarker.size,
          child: const UserLocationMarker(),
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

    // Drop-off destination marker
    if (widget.dropoffLocation != null) {
      markers.add(
        Marker(
          point: widget.dropoffLocation!.toLatLng(),
          width: 50,
          height: 50,
          child: const _DropoffMarker(),
        ),
      );
    }

    // Provider location marker (interpolated between GPS updates)
    final providerPoint = _providerMarkerPoint;
    if (widget.showProviderMarker && providerPoint != null) {
      markers.add(
        Marker(
          point: providerPoint,
          width: 50,
          height: 50,
          child: _ProviderMarker(bearing: _providerBearing),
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
        // Safety Orange carries ~2:1 against the near-white land of the light
        // OSM tiles, so the pin needs the same white rim the drop-off flag has
        // to hold an edge over whatever it lands on.
        border: Border.all(color: Colors.white, width: 2),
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

/// Drop-off destination marker — checkered flag.
class _DropoffMarker extends StatelessWidget {
  const _DropoffMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: AppColors.destinationMarker,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: AppColors.destinationMarker.withValues(alpha: 0.4),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Icon(
        Icons.sports_score,
        color: Colors.white,
        size: 28,
      ),
    );
  }
}

/// The "you are here" marker: a navy dot inside a white ring and a soft halo.
///
/// Public because the location picker draws the same dot on its own map — the
/// reference point the centre pin is being moved relative to — and the two
/// maps have to agree on what the user's own position looks like.
class UserLocationMarker extends StatelessWidget {
  /// Side of the square the marker paints into. Matches the [Marker] box it is
  /// placed in so the halo is not clipped.
  static const double size = 50;

  const UserLocationMarker({super.key});

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Pulse animation ring
        Container(
          width: size,
          height: size,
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

/// Provider (tow truck) location marker widget. Once a travel bearing is
/// known, shows a navigation arrow rotated to the direction of travel.
class _ProviderMarker extends StatelessWidget {
  final double? bearing;

  const _ProviderMarker({this.bearing});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: AppColors.providerMarker,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: AppColors.providerMarker.withValues(alpha: 0.4),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: bearing == null
          ? const Icon(
              Icons.local_shipping,
              color: Colors.white,
              size: 28,
            )
          : Transform.rotate(
              angle: bearing! * math.pi / 180,
              child: const Icon(
                Icons.navigation,
                color: Colors.white,
                size: 28,
              ),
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

/// Standalone "fetching the route" pip, for the screens that follow a route
/// without showing the route card.
class _RouteBusyChip extends StatelessWidget {
  const _RouteBusyChip();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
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
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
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
            child: const Icon(
              Icons.navigation,
              color: AppColors.accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),

          // Distance
          Flexible(
            child: _RouteFigure(
              value: routeInfo.formattedDistance,
              label: l10n.distance,
              color: theme.colorScheme.onSurface,
            ),
          ),

          const SizedBox(width: 12),

          // Divider
          Container(
            width: 1,
            height: 32,
            color: theme.dividerColor,
          ),

          const SizedBox(width: 12),

          // ETA — the brand tone the scheme carries, which is the deep orange
          // on the light card and the bright one on the dark card. The flat
          // accent would be unreadable on white.
          Flexible(
            child: _RouteFigure(
              value: routeInfo.formattedDuration,
              label: l10n.eta,
              color: theme.colorScheme.primary,
            ),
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

/// One figure on the route card: the number, and what it measures under it.
/// Both lines stay on one line so the card can be squeezed between the map's
/// controls on a narrow screen.
class _RouteFigure extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const _RouteFigure({
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
