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
                children: const [
                  OsmTileLayer(),
                ],
              ),

              // Fixed center pin — the selection always follows the camera.
              IgnorePointer(
                child: Center(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          shape: BoxShape.circle,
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
                            shadows: [
                              Shadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Back button
              Positioned(
                top: MediaQuery.of(context).padding.top + 16,
                left: 16,
                child: Container(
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
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ),

              // OpenStreetMap credit — the bottom panel owns the lower half of
              // the screen, so the credit sits opposite the back button.
              Positioned(
                top: MediaQuery.of(context).padding.top + 30,
                right: 16,
                child: const OsmAttribution(),
              ),

              // Bottom panel
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: math.max(160.0, constraints.maxHeight - 96),
                  ),
                  child: SingleChildScrollView(
                    child: _buildBottomPanel(context, l10n, theme),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBottomPanel(
      BuildContext context, AppLocalizations l10n, ThemeData theme) {
    final appState = context.watch<AppState>();
    final hasFix = appState.currentLocation != null;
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

          // Use current location shortcut
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: hasFix ? _useCurrentLocation : null,
              icon: const Icon(Icons.my_location, size: 20),
              label: Text(
                hasFix ? l10n.useMyCurrentLocation : l10n.gettingLocation,
              ),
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
}
