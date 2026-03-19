/// Full-screen Mapbox map view displaying IoT device markers and emergency
/// location markers on top of a precipitation radar overlay.
///
/// Supports reactive marker updates via Riverpod providers, pulse animations
/// for alerting devices, theme-aware map style switching, and bottom sheet
/// interactions for device details and emergency management.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/navigation/navigation.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/features/device/device.dart';
import 'package:fms/features/emergency/emergency.dart';
import 'package:fms/features/emergency/widgets/team_assigned_emergency_sheet.dart';
import 'package:fms/features/team/team.dart';
import 'package:fms/features/mapview/mapview.dart';
import 'package:geolocator/geolocator.dart' as gl;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

/// Interactive map screen showing flood monitoring devices and active emergencies.
///
/// Manages Mapbox annotation layers for device markers (with pulse animations),
/// emergency markers, and a precipitation tile overlay. Listens to provider
/// streams for real-time marker synchronization.
class MapViewScreen extends ConsumerStatefulWidget {
  const MapViewScreen({super.key});

  @override
  ConsumerState<MapViewScreen> createState() => _MapViewScreenState();
}

/// State for [MapViewScreen] managing Mapbox map lifecycle, annotation managers,
/// pulse animations, and reactive marker synchronization.
class _MapViewScreenState extends ConsumerState<MapViewScreen> {
  /// Active Mapbox map instance; null until [_onMapCreated] fires.
  MapboxMap? _mapbox;

  /// Annotation manager for device marker images.
  PointAnnotationManager? _annotationManager;

  /// Annotation manager for pulsing alert circles behind device markers.
  CircleAnnotationManager? _pulseAnnotationManager;

  // Emergency annotation managers
  /// Annotation manager for emergency warning markers.
  PointAnnotationManager? _emergencyAnnotationManager;

  /// Maps device ID to its marker annotation
  final Map<String, PointAnnotation> _deviceAnnotations = {};

  /// Maps device ID to its pulse circle annotation
  final Map<String, CircleAnnotation> _pulseAnnotations = {};

  /// Maps device ID to its current alert severity (to detect changes)
  final Map<String, String> _deviceAlertStates = {};

  /// Maps device ID to Device data for tap handling
  final Map<String, Device> _deviceDataMap = {};

  /// Maps emergency ID to Emergency data for tap handling
  final Map<String, Emergency> _emergencyDataMap = {};

  /// Tracks whether the widget has been disposed to guard async callbacks.
  bool _isDisposed = false;

  /// Whether map style layers and annotation managers are fully initialized.
  bool _layersReady = false;

  /// Last known brightness for detecting theme changes.
  Brightness? _lastBrightness;

  // Pulse animation - ripple effect like user location
  /// Periodic timer driving the pulse animation loop (~20 fps).
  Timer? _pulseTimer;
  double _pulsePhase = 0.0;
  static const double _pulseSpeed = 0.035;
  static const double _pulseStartRadius = 22.0;
  static const double _pulseEndRadius = 45.0;
  static const double _pulseStartOpacity = 0.55;

  // Marker dimensions
  static const int _markerSize = 250;
  static const double _iconSize = 0.45;

  @override
  void initState() {
    super.initState();
    _requestLocationPermission();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _stopPulseAnimation();
    _annotationManager?.deleteAll();
    _pulseAnnotationManager?.deleteAll();
    _emergencyAnnotationManager?.deleteAll();
    _deviceAnnotations.clear();
    _pulseAnnotations.clear();
    _deviceAlertStates.clear();
    _deviceDataMap.clear();
    _emergencyDataMap.clear();
    _mapbox = null;
    _annotationManager = null;
    _pulseAnnotationManager = null;
    _emergencyAnnotationManager = null;
    super.dispose();
  }

  /// Starts the periodic pulse animation timer for alerting device markers.
  void _startPulseAnimation() {
    _pulseTimer?.cancel();
    _pulseTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (_isDisposed || !mounted || _pulseAnnotationManager == null) {
        _stopPulseAnimation();
        return;
      }
      _updatePulseAnimation();
    });
  }

  /// Cancels the pulse animation timer.
  void _stopPulseAnimation() {
    _pulseTimer?.cancel();
    _pulseTimer = null;
  }

  /// Advances the pulse animation by one frame, expanding circles and fading opacity.
  void _updatePulseAnimation() {
    if (_pulseAnnotations.isEmpty) return;

    _pulsePhase += _pulseSpeed;
    if (_pulsePhase > 1.0) _pulsePhase = 0.0;

    // Ripple effect: expand outward while fading out, then reset
    final radius =
        _pulseStartRadius + (_pulseEndRadius - _pulseStartRadius) * _pulsePhase;
    // Ease out the opacity - fades faster at the end
    final opacity =
        _pulseStartOpacity * (1.0 - _pulsePhase) * (1.0 - _pulsePhase);

    for (final entry in _pulseAnnotations.entries) {
      final annotation = entry.value
        ..circleRadius = radius
        ..circleOpacity = opacity;
      _pulseAnnotationManager?.update(annotation);
    }
  }

  /// Returns the Mapbox style URI appropriate for the given [brightness].
  String _styleUriForBrightness(Brightness brightness) {
    return brightness == Brightness.dark
        ? MapboxStyles.DARK
        : MapboxStyles.LIGHT;
  }

  /// Switches the map style when the system theme brightness changes.
  /// Preserves camera state and reinitializes overlays after style load.
  Future<void> _syncMapStyle(Brightness brightness) async {
    if (_mapbox == null || _isDisposed) return;

    CameraState? currentCamera;
    if (_lastBrightness != null && _lastBrightness != brightness) {
      currentCamera = await _mapbox!.getCameraState();
    }

    _lastBrightness = brightness;
    _mapbox!.loadStyleURI(_styleUriForBrightness(brightness));

    // Stop pulse animation and reset layers on style change
    _stopPulseAnimation();
    _layersReady = false;
    _deviceAnnotations.clear();
    _pulseAnnotations.clear();
    _deviceAlertStates.clear();
    _deviceDataMap.clear();
    _emergencyDataMap.clear();

    // Wait for style to load, then re-add layers
    Future.delayed(const Duration(milliseconds: 500), () {
      if (_isDisposed || !mounted) return;
      _ensureOverlays();
      if (currentCamera != null && _mapbox != null) {
        _mapbox!.setCamera(
          CameraOptions(
            center: currentCamera.center,
            zoom: currentCamera.zoom,
            bearing: currentCamera.bearing,
            pitch: currentCamera.pitch,
          ),
        );
      }
    });
  }

  /// Callback fired when the Mapbox map is created. Configures location
  /// component, disables unnecessary UI, and initializes overlays.
  void _onMapCreated(MapboxMap mapboxMap) {
    if (_isDisposed || !mounted) return;

    setState(() => _mapbox = mapboxMap);

    final brightness = Theme.of(context).brightness;
    _lastBrightness = brightness;

    _mapbox?.location.updateSettings(
      LocationComponentSettings(enabled: true, pulsingEnabled: true),
    );

    // Disable unnecessary UI components
    _mapbox?.scaleBar.updateSettings(ScaleBarSettings(enabled: false));
    _mapbox?.compass.updateSettings(CompassSettings(enabled: false));
    _mapbox?.logo.updateSettings(LogoSettings(enabled: false));
    _mapbox?.attribution.updateSettings(AttributionSettings(enabled: false));

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_isDisposed || !mounted) return;
      await _ensureOverlays();
      await _handleFocusLocation();
    });
  }

  /// Flies the camera to a focus location read from [mapFocusLocationProvider].
  Future<void> _handleFocusLocation() async {
    if (_isDisposed || !mounted || _mapbox == null) return;

    final focusLocation = ref.read(mapFocusLocationProvider);
    if (focusLocation == null) return;

    ref.read(mapFocusLocationProvider.notifier).clear();

    await _mapbox!.flyTo(
      CameraOptions(
        center: Point(
          coordinates: Position(
            focusLocation.longitude,
            focusLocation.latitude,
          ),
        ),
        zoom: 16.0,
      ),
      MapAnimationOptions(duration: 1500),
    );
  }

  /// Ensures the precipitation layer, device annotation manager, and emergency
  /// annotation manager are initialized. Idempotent — only runs once.
  Future<void> _ensureOverlays() async {
    if (_isDisposed || _layersReady || _mapbox == null || !mounted) return;

    await _addPrecipitationLayer();
    if (_isDisposed || !mounted) return;

    await _initializeAnnotationManager();
    if (_isDisposed || !mounted) return;

    await _initializeEmergencyAnnotationManager();
    if (_isDisposed || !mounted) return;

    _layersReady = true;
    _loadDevices();
    _loadEmergencyMarkers();
    _startPulseAnimation();
  }

  /// Loads devices from [devicesProvider] and updates their map markers.
  void _loadDevices() {
    final devices = ref.read(devicesProvider);
    final brightness = _lastBrightness ?? Brightness.light;
    if (devices.isNotEmpty) {
      _updateDeviceMarkers(devices, brightness);
    }
  }

  /// Loads emergencies from [nearbyEmergencyListProvider] and updates their markers.
  void _loadEmergencyMarkers() {
    final emergencies = ref.read(nearbyEmergencyListProvider);
    if (emergencies.isNotEmpty) {
      _updateEmergencyMarkers(emergencies);
    }
  }

  /// Initializes the point and circle annotation managers for device markers.
  /// Sets up a click listener to show device detail sheets.
  Future<void> _initializeAnnotationManager() async {
    if (_isDisposed || _mapbox == null || !mounted) return;

    // Create pulse circle manager first (renders below markers)
    _pulseAnnotationManager = await _mapbox!.annotations
        .createCircleAnnotationManager();
    if (_isDisposed || !mounted) return;

    // Create marker manager (renders above pulse circles)
    _annotationManager = await _mapbox!.annotations
        .createPointAnnotationManager();
    if (_isDisposed || !mounted) return;

    _annotationManager?.addOnPointAnnotationClickListener(
      _DeviceMarkerClickListener(
        deviceDataMap: _deviceDataMap,
        onDeviceTapped: _showDeviceDetail,
      ),
    );

    // Place location puck on top of annotations
    await _mapbox!.location.updateSettings(
      LocationComponentSettings(enabled: true, pulsingEnabled: true),
    );
  }

  /// Shows the device detail bottom sheet for the given [device].
  /// Temporarily hides the bottom navigation during the sheet display.
  void _showDeviceDetail(Device device, bool isNavigationVisible) {
    if (isNavigationVisible) {
      ref.read(navigationVisibilityProvider.notifier).toggleVisibility();
    }
    HapticFeedback.heavyImpact();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DeviceDetailSheet(deviceId: device.deviceId),
    ).whenComplete(() {
      ref.read(navigationVisibilityProvider.notifier).toggleVisibility();
    });
  }

  // ===========================================================================
  // Emergency Annotations
  // ===========================================================================

  /// Initializes the point annotation manager for emergency markers.
  /// Sets up a click listener to show emergency detail sheets.
  Future<void> _initializeEmergencyAnnotationManager() async {
    if (_isDisposed || _mapbox == null || !mounted) return;

    // Emergency marker layer (warning icons)
    _emergencyAnnotationManager = await _mapbox!.annotations
        .createPointAnnotationManager();
    if (_isDisposed || !mounted) return;

    _emergencyAnnotationManager?.addOnPointAnnotationClickListener(
      _EmergencyMarkerClickListener(
        emergencyDataMap: _emergencyDataMap,
        onEmergencyTapped: _showNearbyEmergencyDetail,
      ),
    );
  }

  /// Shows the appropriate emergency detail sheet, distinguishing between
  /// emergencies assigned to the user's team and nearby emergencies.
  void _showNearbyEmergencyDetail(Emergency emergency) {
    final isNavigationVisible = ref.read(navigationVisibilityProvider);
    if (isNavigationVisible) {
      ref.read(navigationVisibilityProvider.notifier).toggleVisibility();
    }
    HapticFeedback.heavyImpact();

    // Check if emergency is assigned to user's team
    final myTeamIds = ref.read(myTeamIdsProvider);
    final isMyTeamEmergency =
        emergency.teamAssignments.isNotEmpty &&
        emergency.teamAssignments.any((ta) => myTeamIds.contains(ta.teamId));

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => isMyTeamEmergency
          ? TeamAssignedEmergencySheet(emergency: emergency)
          : NearbyEmergencySheet(emergency: emergency),
    ).whenComplete(() {
      if (!ref.read(navigationVisibilityProvider)) {
        ref.read(navigationVisibilityProvider.notifier).toggleVisibility();
      }
    });
  }

  /// Simple: clear all emergency markers, then recreate from scratch.
  /// Called on every RTDB stream update. No caching, no diffing.
  Future<void> _updateEmergencyMarkers(List<Emergency> emergencies) async {
    if (_isDisposed ||
        !mounted ||
        _mapbox == null ||
        _emergencyAnnotationManager == null)
      return;

    // Reset everything
    await _emergencyAnnotationManager?.deleteAll();
    _emergencyDataMap.clear();

    // Recreate
    for (final emergency in emergencies) {
      if (_isDisposed || !mounted) return;
      if (emergency.location == null) continue;

      _emergencyDataMap[emergency.id] = emergency;

      try {
        final lat = emergency.location!.latitude;
        final lng = emergency.location!.longitude;

        // Warning icon
        final iconBytes = await _createEmergencyIcon(emergency.status);
        if (_isDisposed || !mounted) return;

        await _emergencyAnnotationManager!.create(
          PointAnnotationOptions(
            geometry: Point(coordinates: Position(lng, lat)),
            image: iconBytes,
            iconSize: 0.5,
          ),
        );
      } catch (e) {
        debugPrint('Failed to create emergency marker: $e');
      }
    }
  }

  /// Returns the pulse circle color for the given emergency [status].
  Color _getEmergencyPulseColor(EmergencyStatus status) {
    switch (status) {
      case EmergencyStatus.pending:
        return AppColors.alert;
      case EmergencyStatus.accepted:
      case EmergencyStatus.assigned:
        return AppColors.warning;
      case EmergencyStatus.dispatched:
        return AppColors.success;
      default:
        return AppColors.neutral400;
    }
  }

  /// Creates a warning icon PNG for emergency annotations.
  /// Renders a colored circle with a warning triangle icon.
  Future<Uint8List> _createEmergencyIcon(EmergencyStatus status) async {
    const size = 200;
    const center = size / 2.0;
    const radius = size / 2.0;

    final bgColor = _getEmergencyPulseColor(status);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // Background circle
    canvas.drawCircle(Offset(center, center), radius, Paint()..color = bgColor);

    // White border
    canvas.drawCircle(
      Offset(center, center),
      radius - 4,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );

    // Warning triangle icon (drawn manually)
    final iconPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    // Triangle pointing up
    final trianglePath = Path()
      ..moveTo(center, center - 38) // top
      ..lineTo(center - 34, center + 24) // bottom-left
      ..lineTo(center + 34, center + 24) // bottom-right
      ..close();

    // Draw triangle outline
    canvas.drawPath(
      trianglePath,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeJoin = StrokeJoin.round,
    );

    // Exclamation mark inside triangle
    // Vertical bar
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(center, center - 2),
          width: 8,
          height: 28,
        ),
        const Radius.circular(4),
      ),
      iconPaint,
    );

    // Dot at bottom
    canvas.drawCircle(Offset(center, center + 18), 5, iconPaint);

    final picture = recorder.endRecording();
    final image = await picture.toImage(size, size);
    final pngBytes = await image.toByteData(format: ui.ImageByteFormat.png);

    if (pngBytes == null) throw StateError('Failed to encode emergency icon');
    return pngBytes.buffer.asUint8List(
      pngBytes.offsetInBytes,
      pngBytes.lengthInBytes,
    );
  }

  /// Synchronizes device markers with the current [devices] list.
  /// Creates new markers, updates changed severity colors, and removes stale ones.
  Future<void> _updateDeviceMarkers(
    List<Device> devices,
    Brightness brightness,
  ) async {
    if (_isDisposed ||
        !mounted ||
        _mapbox == null ||
        _annotationManager == null) {
      return;
    }

    final seenDeviceIds = <String>{};

    for (final device in devices) {
      if (_isDisposed || !mounted) return;
      if (!device.isActive) continue;

      seenDeviceIds.add(device.deviceId);
      _deviceDataMap[device.deviceId] = device;

      await _updateOrCreateMarker(device, brightness);
    }

    if (_isDisposed || !mounted) return;
    await _removeStaleMarkers(seenDeviceIds);

    // Keep location puck on top after marker updates
    if (_mapbox != null) {
      await _mapbox!.location.updateSettings(
        LocationComponentSettings(enabled: true, pulsingEnabled: true),
      );
    }
  }

  /// Removes markers for device IDs not present in [seenDeviceIds].
  Future<void> _removeStaleMarkers(Set<String> seenDeviceIds) async {
    final toRemove = _deviceAnnotations.keys
        .where((id) => !seenDeviceIds.contains(id))
        .toList();

    for (final deviceId in toRemove) {
      if (_isDisposed || !mounted) return;

      final annotation = _deviceAnnotations.remove(deviceId);
      if (annotation != null) {
        await _annotationManager?.delete(annotation);
      }

      final pulseAnnotation = _pulseAnnotations.remove(deviceId);
      if (pulseAnnotation != null) {
        await _pulseAnnotationManager?.delete(pulseAnnotation);
      }

      _deviceAlertStates.remove(deviceId);
      _deviceDataMap.remove(deviceId);
    }
  }

  /// Updates or creates a marker and pulse circle for the given [device].
  /// Only re-renders when the alert severity changes or the marker is new.
  Future<void> _updateOrCreateMarker(
    Device device,
    Brightness brightness,
  ) async {
    if (_isDisposed || !mounted || _annotationManager == null) return;

    final currentSeverity = device.alertSeverity;
    final previousSeverity = _deviceAlertStates[device.deviceId];
    final existingAnnotation = _deviceAnnotations[device.deviceId];
    final existingPulse = _pulseAnnotations[device.deviceId];

    // Check if we need to update the marker (severity changed or new marker)
    final needsUpdate =
        existingAnnotation == null || previousSeverity != currentSeverity;

    if (!needsUpdate) return;

    // Get border color based on alert severity
    final borderColor = getAlertColor(currentSeverity, brightness);
    final colorInt = borderColor.toARGB32();

    try {
      // Fetch satellite image (cached)
      final notifier = ref.read(satelliteImageCacheProvider.notifier);
      final rawBytes = await notifier.fetchSatelliteImage(
        device.deviceId,
        device.latitude,
        device.longitude,
      );

      if (_isDisposed || !mounted) return;

      // Create circular thumbnail (no border, pulse shows the color)
      final markerBytes = await _createMarkerImage(rawBytes);
      if (_isDisposed || !mounted || _annotationManager == null) return;

      // Remove old annotations if exist
      if (existingAnnotation != null) {
        await _annotationManager!.delete(existingAnnotation);
        _deviceAnnotations.remove(device.deviceId);
      }
      if (existingPulse != null && _pulseAnnotationManager != null) {
        await _pulseAnnotationManager!.delete(existingPulse);
        _pulseAnnotations.remove(device.deviceId);
      }

      if (_isDisposed || !mounted) return;

      // Create pulse circle annotation (pulsing background)
      if (_pulseAnnotationManager != null) {
        final pulseAnnotation = await _pulseAnnotationManager!.create(
          CircleAnnotationOptions(
            geometry: Point(
              coordinates: Position(device.longitude, device.latitude),
            ),
            circleRadius: _pulseStartRadius,
            circleColor: colorInt,
            circleOpacity: _pulseStartOpacity,
            circleStrokeWidth: 0,
          ),
        );
        if (_isDisposed || !mounted) return;
        _pulseAnnotations[device.deviceId] = pulseAnnotation;
      }

      // Create marker annotation (image on top)
      final annotation = await _annotationManager!.create(
        PointAnnotationOptions(
          geometry: Point(
            coordinates: Position(device.longitude, device.latitude),
          ),
          image: markerBytes,
          iconSize: _iconSize,
        ),
      );

      if (_isDisposed || !mounted) return;

      _deviceAnnotations[device.deviceId] = annotation;
      _deviceAlertStates[device.deviceId] = currentSeverity;
    } catch (e) {
      debugPrint('Failed to create marker for ${device.deviceId}: $e');
    }
  }

  /// Creates a circular marker image with satellite thumbnail (no border)
  Future<Uint8List> _createMarkerImage(Uint8List satelliteBytes) async {
    final ui.Codec codec = await ui.instantiateImageCodec(satelliteBytes);
    final ui.FrameInfo frame = await codec.getNextFrame();
    final ui.Image src = frame.image;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final size = _markerSize.toDouble();
    final radius = size / 2.0;

    // Clip to circle for the image
    canvas.save();
    final imageBounds = Rect.fromCircle(
      center: Offset(radius, radius),
      radius: radius,
    );
    canvas.clipPath(Path()..addOval(imageBounds));

    // Draw satellite image (center-cropped to fill circle)
    final srcW = src.width.toDouble();
    final srcH = src.height.toDouble();
    final scale = math.max(size / srcW, size / srcH);
    final drawW = srcW * scale;
    final drawH = srcH * scale;
    final dx = radius - drawW / 2.0;
    final dy = radius - drawH / 2.0;

    final imagePaint = Paint()..isAntiAlias = true;
    canvas
      ..drawImageRect(
        src,
        Rect.fromLTWH(0, 0, srcW, srcH),
        Rect.fromLTWH(dx, dy, drawW, drawH),
        imagePaint,
      )
      ..restore();

    // Render to image
    final picture = recorder.endRecording();
    final ui.Image out = await picture.toImage(_markerSize, _markerSize);

    final pngBytes = await out.toByteData(format: ui.ImageByteFormat.png);
    if (pngBytes == null) {
      throw StateError('Failed to encode marker as PNG.');
    }

    return pngBytes.buffer.asUint8List(
      pngBytes.offsetInBytes,
      pngBytes.lengthInBytes,
    );
  }

  /// Adds a raster precipitation tile layer to the map style.
  Future<void> _addPrecipitationLayer() async {
    if (_isDisposed || !mounted || _mapbox == null) return;

    try {
      // Remove existing layers/sources
      try {
        await _mapbox!.style.removeStyleLayer('precipitation-layer');
      } catch (_) {}
      try {
        await _mapbox!.style.removeStyleSource('precipitation-source');
      } catch (_) {}

      if (_isDisposed || !mounted || _mapbox == null) return;

      await _mapbox!.style.addSource(
        RasterSource(
          id: 'precipitation-source',
          tiles: [precipitationTileUrl],
          tileSize: 256,
          minzoom: 0,
          maxzoom: 9,
        ),
      );

      if (_isDisposed || !mounted || _mapbox == null) return;

      await _mapbox!.style.addLayer(
        RasterLayer(
          id: 'precipitation-layer',
          sourceId: 'precipitation-source',
          rasterOpacity: 0.7,
          rasterFadeDuration: 0,
        ),
      );
    } catch (e) {
      debugPrint('Precipitation layer setup error: $e');
    }
  }

  /// Centers the camera on the user's current GPS position.
  Future<void> _focusCurrentPosition() async {
    if (_isDisposed || !mounted) return;

    try {
      final pos = await gl.Geolocator.getCurrentPosition();
      if (_isDisposed || !mounted || _mapbox == null) return;

      await _mapbox!.setCamera(
        CameraOptions(
          center: Point(coordinates: Position(pos.longitude, pos.latitude)),
          zoom: 15,
        ),
      );
    } catch (e) {
      debugPrint('Failed to get current position: $e');
    }
  }

  /// Requests location permission and focuses on the user's position if granted.
  Future<void> _requestLocationPermission() async {
    final serviceEnabled = await gl.Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    var permission = await gl.Geolocator.checkPermission();
    if (permission == gl.LocationPermission.denied) {
      permission = await gl.Geolocator.requestPermission();
      if (permission == gl.LocationPermission.denied) return;
    }

    if (permission == gl.LocationPermission.deniedForever) return;

    await _focusCurrentPosition();
    await _ensureOverlays();
  }

  /// Opens the emergency request sheet if no active emergency exists.
  void _showEmergencyDialog() {
    final isNavigationVisible = ref.watch(navigationVisibilityProvider);
    final emergencyAsync = ref.watch(emergencyProvider);

    final isActive = emergencyAsync.when(
      data: (data) => data != null && !data.isTerminal && !data.isExpired,
      error: (error, stackTrace) => false,
      loading: () => false,
    );

    if (isActive) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Emergency already triggered - please try again later',
            ),
          ),
        );
        return;
      }
    }

    if (isNavigationVisible) {
      ref.read(navigationVisibilityProvider.notifier).toggleVisibility();
    }
    HapticFeedback.heavyImpact();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => const EmergencyRequestSheet(),
    ).whenComplete(() {
      ref.read(navigationVisibilityProvider.notifier).toggleVisibility();
    });
  }

  /// Shows the current emergency detail sheet, or opens the emergency dialog
  /// if [currentEmergency] is null.
  void _showEmergencyStatus(Emergency? currentEmergency) {
    if (currentEmergency == null) {
      _showEmergencyDialog();
      return;
    }

    final isNavigationVisible = ref.watch(navigationVisibilityProvider);
    if (isNavigationVisible) {
      ref.read(navigationVisibilityProvider.notifier).toggleVisibility();
    }
    HapticFeedback.heavyImpact();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) =>
          EmergencyDetailSheet(emergencyId: currentEmergency.id),
    ).whenComplete(() {
      ref.read(navigationVisibilityProvider.notifier).toggleVisibility();
    });
  }

  /// Shows a bottom sheet listing all devices currently in alert state.
  void _showAlertsList(List<Device> alertDevices) {
    final isNavigationVisible = ref.watch(navigationVisibilityProvider);
    if (isNavigationVisible) {
      ref.read(navigationVisibilityProvider.notifier).toggleVisibility();
    }
    HapticFeedback.heavyImpact();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => _AlertsListSheet(
        alertDevices: alertDevices,
        onDeviceTapped: (device) {
          _tryPopSheet();
          _focusOnDeviceLocation(device);
        },
      ),
    ).whenComplete(() {
      ref.read(navigationVisibilityProvider.notifier).toggleVisibility();
    });
  }

  /// Attempts to pop the current modal bottom sheet if it's on top.
  void _tryPopSheet() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) return;
    if (Navigator.canPop(context)) {
      Navigator.maybePop(context);
    }
  }

  /// Animates the camera to the given [device]'s location.
  Future<void> _focusOnDeviceLocation(Device device) async {
    if (_mapbox == null || !mounted) return;

    await _mapbox!.flyTo(
      CameraOptions(
        center: Point(coordinates: Position(device.longitude, device.latitude)),
        zoom: 16,
      ),
      MapAnimationOptions(duration: 1200),
    );
  }

  /// Flies the camera back to the user's current GPS position.
  Future<void> _recenterToUserLocation() async {
    if (_mapbox == null || !mounted) return;

    try {
      final position = await gl.Geolocator.getCurrentPosition();
      await _mapbox!.flyTo(
        CameraOptions(
          center: Point(
            coordinates: Position(position.longitude, position.latitude),
          ),
          zoom: 15,
        ),
        MapAnimationOptions(duration: 1000),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to get current location')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final scheme = Theme.of(context).colorScheme;
    final isDark = brightness == Brightness.dark;

    // Watch device providers for reactive updates
    ref.watch(deviceInfoProvider);
    final devices = ref.watch(devicesProvider);

    // Watch emergency provider and stream for real-time updates
    final initialEmergency = ref.watch(currentEmergencyProvider);
    final emergencyStream = ref.watch(
      emergencyStreamProvider(initialEmergency?.id),
    );
    // Use stream data if available, otherwise fall back to initial fetch
    final currentEmergency = emergencyStream.when(
      data: (streamEmergency) => streamEmergency,
      loading: () => initialEmergency,
      error: (_, __) => initialEmergency,
    );

    // Sync theme changes
    if (_lastBrightness != null && _lastBrightness != brightness) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncMapStyle(brightness);
      });
    }

    // Update markers when devices change
    if (_layersReady && _annotationManager != null && devices.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateDeviceMarkers(devices, brightness);
      });
    }

    // Watch nearby emergencies — keep subscription alive + update markers on change
    final nearbyEmergencies = ref.watch(nearbyEmergencyListProvider);
    if (_layersReady && _emergencyAnnotationManager != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateEmergencyMarkers(nearbyEmergencies);
      });
    }

    return Stack(
      children: [
        // Map
        MapWidget(
          key: const ValueKey('map_widget'),
          cameraOptions: CameraOptions(zoom: 15),
          styleUri: _styleUriForBrightness(brightness),
          onMapCreated: _onMapCreated,
        ),

        // Top status bar with redesigned buttons
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Spacer(),
                  // Emergency Button - Prominent, accessible, clear states
                  _EmergencyButton(
                    isDark: isDark,
                    scheme: scheme,
                    emergency: currentEmergency,
                    onTap: () => _showEmergencyStatus(currentEmergency),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Floating action button - Recenter to user location
        Positioned(
          right: 16,
          bottom: 100,
          child: GestureDetector(
            onTap: _recenterToUserLocation,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkSurfaceElevated
                    : AppColors.neutral0,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark
                      ? AppColors.darkBorder.withOpacity(0.3)
                      : AppColors.neutral200,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(isDark ? 0.3 : 0.1),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.my_location_rounded,
                size: 20,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// UI Components
// =============================================================================

/// Modern Alert Badge - Using standardized theme colors
class _AlertBadge extends StatelessWidget {
  const _AlertBadge({
    required this.count,
    required this.isDark,
    required this.scheme,
    this.onTap,
  });

  final int count;
  final bool isDark;
  final ColorScheme scheme;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: AppColors.statusIndicatorBg(isDark, StatusType.alert),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.statusIndicatorBorder(isDark, StatusType.alert),
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Alert icon
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.statusIndicatorBorder(
                    isDark,
                    StatusType.alert,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.statusIndicatorFg(isDark, StatusType.alert),
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              // Alert count
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.statusIndicatorFg(isDark, StatusType.alert),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                count == 1 ? 'Alert' : 'Alerts',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.statusIndicatorFg(
                    isDark,
                    StatusType.alert,
                  ).withOpacity(0.9),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modern Emergency Button - Consistent styling with alert badge
class _EmergencyButton extends StatefulWidget {
  const _EmergencyButton({
    required this.isDark,
    required this.scheme,
    required this.emergency,
    this.onTap,
  });

  final bool isDark;
  final ColorScheme scheme;
  final Emergency? emergency;
  final VoidCallback? onTap;

  @override
  State<_EmergencyButton> createState() => _EmergencyButtonState();
}

class _EmergencyButtonState extends State<_EmergencyButton> {
  Timer? _timer;
  String _displayLabel = '';

  @override
  void initState() {
    super.initState();
    _updateDisplay();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateDisplay();
    });
  }

  @override
  void didUpdateWidget(_EmergencyButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.emergency?.status != widget.emergency?.status ||
        oldWidget.emergency?.createdAt != widget.emergency?.createdAt) {
      _updateDisplay();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _updateDisplay() {
    if (widget.emergency == null) {
      setState(() {
        _displayLabel = 'Emergency';
      });
      return;
    }

    final status = widget.emergency!.status;
    String newStatusText;
    switch (status) {
      case EmergencyStatus.pending:
        newStatusText = 'Help Requested';
        break;
      case EmergencyStatus.accepted:
        newStatusText = 'Help Coming';
        break;
      case EmergencyStatus.assigned:
        newStatusText = 'Team Assigned';
        break;
      case EmergencyStatus.dispatched:
        newStatusText = 'Team Dispatched';
        break;
      default:
        newStatusText = '';
    }

    setState(() {
      _displayLabel = newStatusText;
    });
  }

  bool get _hasActiveEmergency {
    if (widget.emergency == null) return false;
    final status = widget.emergency!.status;
    return status == EmergencyStatus.pending ||
        status == EmergencyStatus.accepted ||
        status == EmergencyStatus.assigned ||
        status == EmergencyStatus.dispatched;
  }

  StatusType get _statusType {
    if (widget.emergency == null) return StatusType.neutral;
    switch (widget.emergency!.status) {
      case EmergencyStatus.pending:
        return StatusType.warning;
      case EmergencyStatus.accepted:
      case EmergencyStatus.assigned:
        return StatusType.info;
      case EmergencyStatus.dispatched:
        return StatusType.success;
      default:
        return StatusType.neutral;
    }
  }

  IconData get _statusIcon {
    if (widget.emergency == null) return Icons.emergency_rounded;
    switch (widget.emergency!.status) {
      case EmergencyStatus.pending:
        return Icons.sos_rounded;
      case EmergencyStatus.accepted:
        return Icons.check_circle_rounded;
      case EmergencyStatus.assigned:
        return Icons.group_add_rounded;
      case EmergencyStatus.dispatched:
        return Icons.directions_car_rounded;
      default:
        return Icons.emergency_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isActive = _hasActiveEmergency;
    final statusType = _statusType;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: AppColors.statusIndicatorBg(widget.isDark, statusType),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.statusIndicatorBorder(widget.isDark, statusType),
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Emergency icon
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.statusIndicatorBorder(
                    widget.isDark,
                    statusType,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isActive ? _statusIcon : Icons.emergency_rounded,
                  color: AppColors.statusIndicatorFg(widget.isDark, statusType),
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              // Status text
              Text(
                _displayLabel,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.statusIndicatorFg(widget.isDark, statusType),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modern alerts list bottom sheet
class _AlertsListSheet extends StatelessWidget {
  const _AlertsListSheet({
    required this.alertDevices,
    required this.onDeviceTapped,
  });

  final List<Device> alertDevices;
  final void Function(Device) onDeviceTapped;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.7,
      ),
      decoration: BoxDecoration(
        color: context.surfaceElevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Modern drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: context.textTertiary.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.alert.withOpacity(
                      context.isDark ? 0.15 : 0.08,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.warning_rounded,
                    color: AppColors.alert,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Active Alerts',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: context.textPrimary,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${alertDevices.length} device${alertDevices.length > 1 ? 's' : ''} reporting alerts',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.alert.withOpacity(
                      context.isDark ? 0.15 : 0.08,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${alertDevices.length}',
                    style: const TextStyle(
                      color: AppColors.alert,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Device list
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).padding.bottom + 16,
              ),
              itemCount: alertDevices.length,
              itemBuilder: (context, index) {
                final device = alertDevices[index];
                final alertColor = _getAlertColor(device.alertSeverity);

                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onDeviceTapped(device),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: alertColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              Icons.sensors_rounded,
                              color: alertColor,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  device.deviceId,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Distance: ${device.waterSurfaceDistance?.toStringAsFixed(2) ?? '-'} m • Safe: ${device.threshold.toStringAsFixed(1)} m',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: context.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: alertColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              device.alertSeverity.toUpperCase(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: alertColor,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.chevron_right,
                            color: context.textTertiary,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Color _getAlertColor(String severity) {
    return switch (severity) {
      'critical' => AppColors.alert,
      'danger' => AppColors.warning,
      'info' => AppColors.info,
      _ => AppColors.neutral400,
    };
  }
}

/// Click listener for device markers
class _DeviceMarkerClickListener extends OnPointAnnotationClickListener {
  _DeviceMarkerClickListener({
    required this.deviceDataMap,
    required this.onDeviceTapped,
  });

  final Map<String, Device> deviceDataMap;
  final void Function(Device device, bool isNavigationVisible) onDeviceTapped;

  @override
  void onPointAnnotationClick(PointAnnotation annotation) {
    final coords = annotation.geometry.coordinates;

    for (final entry in deviceDataMap.entries) {
      final device = entry.value;
      if ((coords.lng - device.longitude).abs() < 0.0001 &&
          (coords.lat - device.latitude).abs() < 0.0001) {
        onDeviceTapped(device, true);
        return;
      }
    }
  }
}

/// Click listener for emergency markers
class _EmergencyMarkerClickListener extends OnPointAnnotationClickListener {
  _EmergencyMarkerClickListener({
    required this.emergencyDataMap,
    required this.onEmergencyTapped,
  });

  final Map<String, Emergency> emergencyDataMap;
  final void Function(Emergency emergency) onEmergencyTapped;

  @override
  void onPointAnnotationClick(PointAnnotation annotation) {
    final coords = annotation.geometry.coordinates;

    for (final entry in emergencyDataMap.entries) {
      final emergency = entry.value;
      if (emergency.location == null) continue;
      if ((coords.lng - emergency.location!.longitude).abs() < 0.0001 &&
          (coords.lat - emergency.location!.latitude).abs() < 0.0001) {
        onEmergencyTapped(emergency);
        return;
      }
    }
  }
}
