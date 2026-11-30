import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/app_map.dart';
import '../../../shared/widgets/language_switcher.dart';

/// What the picker can honestly say about the user's own position. The three
/// outcomes read very differently to him: a fix on its way is worth waiting
/// for, a refused permission is his to clear, and a failed attempt is worth
/// one more try. None of them is a reason to stop him picking a point by hand.
enum _LocationFix { acquiring, denied, unavailable, available }

extension on _LocationFix {
  /// The attempt is over and it failed — never say "Getting location..." here.
  bool get isBlocked =>
      this == _LocationFix.denied || this == _LocationFix.unavailable;
}

/// Screen for selecting a location with a fixed center pin.
/// The selection follows the map camera center; the address is reverse
/// geocoded as the user settles the map. Used for both the pickup location
/// and (with [isDropoff]) the towing drop-off destination.
class LocationPickerScreen extends StatefulWidget {
  final LocationModel? initialLocation;
  final String? title;
  final bool isDropoff;

  const LocationPickerScreen({
    super.key,
    this.initialLocation,
    this.title,
    this.isDropoff = false,
  });

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen>
    with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  AnimationController? _cameraAnimController;

  late LatLng _center;
  String? _address;
  bool _isGeocoding = false;
  bool _isMoving = false;
  bool _mapReady = false;
  Timer? _settleDebounce;
  int _geocodeSeq = 0;

  final _latController = TextEditingController();
  final _lngController = TextEditingController();
  final _latFocus = FocusNode();
  final _lngFocus = FocusNode();
  bool _latInvalid = false;
  bool _lngInvalid = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialLocation ??
        context.read<AppState>().currentLocation ??
        AppConstants.defaultLocation;
    _center = initial.toLatLng();
    _address = widget.initialLocation?.address;
    _latController.text = _center.latitude.toStringAsFixed(6);
    _lngController.text = _center.longitude.toStringAsFixed(6);
  }

  @override
  void dispose() {
    _settleDebounce?.cancel();
    _cameraAnimController?.dispose();
    _latController.dispose();
    _lngController.dispose();
    _latFocus.dispose();
    _lngFocus.dispose();
    super.dispose();
  }

  void _animatedMapMove(LatLng dest, double zoom) {
    if (!_mapReady) {
      _mapController.move(dest, zoom);
      return;
    }
    final previous = _cameraAnimController;
    _cameraAnimController = null;
    previous?.dispose();

    final camera = _mapController.camera;
    final latTween =
        Tween<double>(begin: camera.center.latitude, end: dest.latitude);
    final lngTween =
        Tween<double>(begin: camera.center.longitude, end: dest.longitude);
    final zoomTween = Tween<double>(begin: camera.zoom, end: zoom);

    final controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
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

  void _onPositionChanged() {
    if (!_isMoving) {
      setState(() => _isMoving = true);
    }
    _settleDebounce?.cancel();
    _settleDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _commitCenter();
    });
  }

  void _commitCenter() {
    final center = _mapController.camera.center;
    setState(() {
      _isMoving = false;
      _center = center;
      _latInvalid = false;
      _lngInvalid = false;
    });
    if (!_latFocus.hasFocus) {
      _latController.text = center.latitude.toStringAsFixed(6);
    }
    if (!_lngFocus.hasFocus) {
      _lngController.text = center.longitude.toStringAsFixed(6);
    }
    _reverseGeocode(center);
  }

  Future<void> _reverseGeocode(LatLng point) async {
    final seq = ++_geocodeSeq;
    setState(() => _isGeocoding = true);
    try {
      final placemarks =
          await placemarkFromCoordinates(point.latitude, point.longitude);
      if (!mounted || seq != _geocodeSeq) return;
      final p = placemarks.isNotEmpty ? placemarks.first : null;
      final seen = <String>{};
      final parts = [p?.street, p?.subLocality, p?.locality, p?.country]
          .whereType<String>()
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty && seen.add(s))
          .toList();
      setState(() {
        _isGeocoding = false;
        _address = parts.isEmpty ? null : parts.join(', ');
      });
    } catch (_) {
      if (!mounted || seq != _geocodeSeq) return;
      setState(() {
        _isGeocoding = false;
        _address = null;
      });
    }
  }

  String get _coordinatesText =>
      '${_center.latitude.toStringAsFixed(5)}, ${_center.longitude.toStringAsFixed(5)}';

  void _onCoordinateFieldChanged() {
    final lat = double.tryParse(_latController.text.trim());
    final lng = double.tryParse(_lngController.text.trim());
    final latValid = lat != null && lat >= -90 && lat <= 90;
    final lngValid = lng != null && lng >= -180 && lng <= 180;
    setState(() {
      _latInvalid = !latValid;
      _lngInvalid = !lngValid;
    });
    if (latValid && lngValid) {
      _animatedMapMove(
        LatLng(lat, lng),
        _mapReady ? _mapController.camera.zoom : AppConstants.defaultZoom,
      );
    }
  }

  void _useCurrentLocation() {
    final location = context.read<AppState>().currentLocation;
    if (location == null) return;
    FocusScope.of(context).unfocus();
    _animatedMapMove(location.toLatLng(), 16);
  }

  _LocationFix _fixState(AppState appState) {
    if (appState.currentLocation != null) return _LocationFix.available;
    // A retry in flight is a genuine "still acquiring" again, even right
    // after a refusal — that is the one moment the waiting label is true.
    if (appState.isLoading) return _LocationFix.acquiring;
    if (appState.locationPermissionDenied) return _LocationFix.denied;
    if (appState.lastLocationError != null) return _LocationFix.unavailable;
    return _LocationFix.acquiring;
  }

  String _fixLabel(AppLocalizations l10n, _LocationFix fix) {
    switch (fix) {
      case _LocationFix.available:
        return l10n.useMyCurrentLocation;
      case _LocationFix.acquiring:
        return l10n.gettingLocation;
      case _LocationFix.denied:
        return l10n.locationPermissionTitle;
      case _LocationFix.unavailable:
        return l10n.unableToGetLocation;
    }
  }

  /// The "my location" controls must never be dead ends: whatever is wrong
  /// with the fix, a tap leads somewhere the user can act.
  void _onMyLocationPressed(_LocationFix fix) {
    switch (fix) {
      case _LocationFix.available:
        _useCurrentLocation();
        break;
      case _LocationFix.denied:
        _showLocationRemedy();
        break;
      case _LocationFix.unavailable:
        _retryLocation();
        break;
      case _LocationFix.acquiring:
        break;
    }
  }

  /// The same sentence and the same way out the home screen offers on a
  /// refusal, so the two screens never disagree about one denial.
  void _showLocationRemedy() {
    final l10n = AppLocalizations.of(context);
    final appState = context.read<AppState>();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.locationPermissionMessage),
        backgroundColor: AppColors.error,
        action: SnackBarAction(
          label: l10n.openSettings,
          textColor: Colors.white,
          onPressed: appState.openLocationSettings,
        ),
      ),
    );
  }

  /// Ask for the fix again — after the user came back from the OS settings,
  /// this is what turns the granted permission into a visible dot. The camera
  /// follows only when a fix actually arrives, so a second failure leaves the
  /// point he had already chosen alone.
  Future<void> _retryLocation() async {
    final appState = context.read<AppState>();
    await appState.retryLocation();
    if (!mounted) return;
    final location = appState.currentLocation;
    if (location != null) _animatedMapMove(location.toLatLng(), 16);
  }

  void _confirm() {
    Navigator.of(context).pop(
      LocationModel(
        latitude: _center.latitude,
        longitude: _center.longitude,
        address: _address,
        timestamp: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final pinColor =
        widget.isDropoff ? AppColors.destinationMarker : AppColors.accent;
    // The last GPS fix the app already holds. The picker never starts a stream
    // of its own — it only draws the fix if there is one, so a denied
    // permission simply leaves the map without a "you are here" dot. Which is
    // why the reason for the missing dot has to be said out loud below.
    final appState = context.watch<AppState>();
    final myLocation = appState.currentLocation;
    final fix = _fixState(appState);
    // The pin is drawn over raster tiles whose colours we do not control:
    // near-white land in the light theme, near-black under the dark filter.
    // Neither Safety Orange nor the destination green holds an edge on its
    // own, so the glyph carries a halo in the opposite polarity to the tiles
    // beneath it — the same trick that keeps the OSM labels readable.
    final haloColor = theme.brightness == Brightness.dark
        ? Colors.white
        : Colors.black.withValues(alpha: 0.55);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: LayoutBuilder(
        builder: (context, constraints) {
          return Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _center,
                  initialZoom: 15,
                  minZoom: AppConstants.minZoom,
                  maxZoom: AppConstants.maxZoom,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  onMapReady: () {
                    _mapReady = true;
                    _commitCenter();
                  },
                  onPositionChanged: (_, _) => _onPositionChanged(),
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                ),
                children: [
                  const OsmTileLayer(),

                  // Where the user actually is. Without it the centre pin has
                  // nothing to be read against, so the map gives no clue which
                  // way to drag to reach your own car.
                  if (myLocation != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: myLocation.toLatLng(),
                          width: UserLocationMarker.size,
                          height: UserLocationMarker.size,
                          child: const UserLocationMarker(),
                        ),
                      ],
                    ),
                ],
              ),

              // Fixed center pin — the selection always follows the camera.
              IgnorePointer(
                child: Center(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // The exact point under the pin's tip. The pin itself
                      // floats above it and lifts while the map is moving.
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: pinColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: haloColor, width: 2),
                        ),
                      ),
                      AnimatedSlide(
                        offset: _isMoving
                            ? const Offset(0, -0.18)
                            : Offset.zero,
                        duration: const Duration(milliseconds: 150),
                        child: Transform.translate(
                          offset: const Offset(0, -24),
                          child: Icon(
                            widget.isDropoff
                                ? Icons.sports_score
                                : Icons.location_on,
                            size: 48,
                            color: pinColor,
                            // Lift first, then the halo over it: the two
                            // passes of the same colour build the rim up to
                            // full opacity without blowing out the glyph.
                            shadows: [
                              Shadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                              Shadow(color: haloColor, blurRadius: 4),
                              Shadow(color: haloColor, blurRadius: 4),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Back button and the language toggle, at the start edge so they
              // follow the text direction instead of colliding with the map
              // controls once the app is in Arabic.
              PositionedDirectional(
                top: MediaQuery.of(context).padding.top + 16,
                start: 16,
                child: Row(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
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
                        tooltip: l10n.goBack,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const LanguageSwitcher(),
                  ],
                ),
              ),

              // Map controls, and the OpenStreetMap credit beneath them. The
              // bottom panel owns the lower half of the screen and grows with
              // its content, so both have to live at the top — the recentre
              // button especially, which must never end up under the sheet.
              PositionedDirectional(
                top: MediaQuery.of(context).padding.top + 16,
                end: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FloatingActionButton.small(
                      heroTag: 'picker-recenter',
                      backgroundColor: theme.colorScheme.surface,
                      tooltip: _fixLabel(l10n, fix),
                      // Only a fix that is still coming leaves this inert;
                      // a refusal makes it the shortcut to the remedy.
                      onPressed: fix == _LocationFix.acquiring
                          ? null
                          : () => _onMyLocationPressed(fix),
                      child: Icon(
                        fix.isBlocked
                            ? Icons.location_disabled
                            : Icons.my_location,
                        color: fix.isBlocked
                            ? theme.colorScheme.error
                            : fix == _LocationFix.available
                                ? AppColors.accent
                                : theme.disabledColor,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const OsmAttribution(),
                  ],
                ),
              ),

              // Bottom panel
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    // Stop below the top control column rather than a fixed
                    // 96: the status bar, the recentre button and the OSM
                    // credit stacked under it reach further down than the
                    // lone back button this cap was sized for, and the credit
                    // has to stay visible however tall the sheet grows.
                    maxHeight: math.max(
                      160.0,
                      constraints.maxHeight -
                          (MediaQuery.of(context).padding.top + 102),
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: _buildBottomPanel(context, l10n, theme, fix),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBottomPanel(BuildContext context, AppLocalizations l10n,
      ThemeData theme, _LocationFix fix) {
    // Picking a point is pure map work — the camera centre, not the GPS — so
    // confirming stays available with no location permission at all.
    final canConfirm = !_latInvalid && !_lngInvalid;

    return Container(
      padding: EdgeInsets.fromLTRB(
        24,
        20,
        24,
        MediaQuery.of(context).padding.bottom + 20,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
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
                color: theme.dividerColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Title
          Text(
            widget.title ??
                (widget.isDropoff ? l10n.pickDropoff : l10n.whereIsYourCar),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.isDropoff
                ? l10n.dropoffLocation
                : l10n.whereIsYourCarSubtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),

          const SizedBox(height: 16),

          // Selected address (reverse geocoded, falls back to coordinates)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(
                  widget.isDropoff ? Icons.sports_score : Icons.location_on,
                  color: widget.isDropoff
                      ? AppColors.destinationMarker
                      : AppColors.accent,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _address ?? _coordinatesText,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (_address != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          _coordinatesText,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_isGeocoding || _isMoving) ...[
                  const SizedBox(width: 8),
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
          ),

          const SizedBox(height: 12),

          // Use current location shortcut — or, once the attempt has failed,
          // the reason and the way out in its place. A greyed button labelled
          // "Getting location..." is a lie after a refusal, and leaves the
          // user nothing to press.
          if (fix.isBlocked)
            _buildLocationNotice(context, l10n, theme, fix)
          else
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: fix == _LocationFix.available
                    ? _useCurrentLocation
                    : null,
                icon: const Icon(Icons.my_location, size: 20),
                label: Text(_fixLabel(l10n, fix)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),

          const SizedBox(height: 12),

          // Manual coordinates entry
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _latController,
                  focusNode: _latFocus,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: InputDecoration(
                    labelText: l10n.latitude,
                    errorText: _latInvalid ? '-90 .. 90' : null,
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerHighest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                  onChanged: (_) => _onCoordinateFieldChanged(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _lngController,
                  focusNode: _lngFocus,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: InputDecoration(
                    labelText: l10n.longitude,
                    errorText: _lngInvalid ? '-180 .. 180' : null,
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerHighest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                  onChanged: (_) => _onCoordinateFieldChanged(),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Confirm button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: canConfirm ? _confirm : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                disabledBackgroundColor: theme.dividerColor,
              ),
              child: Text(
                l10n.confirmLocation,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Why there is no dot on the map, and the two ways out the home screen
  /// already offers for the same denial. It explains, it never gates: the
  /// map below keeps panning and the confirm button underneath stays live,
  /// so a user who will not grant the permission can still place the pin by
  /// hand and get a truck.
  Widget _buildLocationNotice(BuildContext context, AppLocalizations l10n,
      ThemeData theme, _LocationFix fix) {
    final color = theme.colorScheme.error;
    final denied = fix == _LocationFix.denied;

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 14, 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.location_off, size: 20, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.locationPermissionTitle,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      denied
                          ? l10n.locationPermissionMessage
                          : l10n.unableToGetLocation,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // Settings only help when it is the permission that is in the
              // way; a fix that merely failed just needs asking again.
              if (denied)
                TextButton(
                  onPressed: () =>
                      context.read<AppState>().openLocationSettings(),
                  child: Text(l10n.openSettings),
                ),
              TextButton(
                onPressed: _retryLocation,
                child: Text(l10n.retry),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
