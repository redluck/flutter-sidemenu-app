import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as maplibre;
import 'package:my_app/maptiler_style.dart';

class FormMap extends StatefulWidget {
  final FormMapController controller;
  final void Function(double lat, double lon) onPositionSet;
  final double? initialLatitude;
  final double? initialLongitude;
  final bool gesturesEnabled;
  final double bottomPadding;

  const FormMap({
    super.key,
    required this.controller,
    required this.onPositionSet,
    this.gesturesEnabled = true,
    this.initialLatitude,
    this.initialLongitude,
    this.bottomPadding = 448,
  });

  @override
  State<FormMap> createState() => _FormMapState();
}

class _FormMapState extends State<FormMap> {
  late final Future<String> _mapStyle = loadMapTilerStyle();
  maplibre.MapLibreMapController? _mapController;
  LatLng? _currentLocation;
  LatLng? _tappedLocation;
  bool _isLoadingLocation = false;
  bool _styleLoaded = false;
  int _markerRevision = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.bind(_moveTo);
    widget.controller.bindCurrentLocation(_centerOnCurrentLocation);
    widget.controller.bindSelectPosition(_selectPosition);

    // Se ci sono coordinate iniziali, imposta il marker
    if (widget.initialLatitude != null && widget.initialLongitude != null) {
      _tappedLocation = LatLng(
        widget.initialLatitude!,
        widget.initialLongitude!,
      );

      // Chiama onPositionSet dopo che il build è completato per evitare setState durante il build
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.onPositionSet(
            widget.initialLatitude!,
            widget.initialLongitude!,
          );
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant FormMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.bottomPadding != oldWidget.bottomPadding && _styleLoaded) {
      _updateMapPadding();
    }
  }

  void _moveTo(double lat, double lon) {
    _mapController?.animateCamera(
      maplibre.CameraUpdate.newLatLngZoom(maplibre.LatLng(lat, lon), 16),
    );
  }

  void _selectPosition(double lat, double lon) {
    setState(() {
      _tappedLocation = LatLng(lat, lon);
      _currentLocation = null;
    });
    _scheduleMarkerSync();
    widget.onPositionSet(lat, lon);
    _moveTo(lat, lon);
  }

  void _onStyleLoaded() {
    if (mounted) setState(() => _styleLoaded = true);
    _updateMapPadding();
    _scheduleMarkerSync();
  }

  void _updateMapPadding() {
    final controller = _mapController;
    if (controller != null) {
      unawaited(controller.setPadding(bottom: widget.bottomPadding));
    }
  }

  void _scheduleMarkerSync() {
    final revision = ++_markerRevision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_styleLoaded || _mapController == null) return;
      unawaited(_syncMarker(revision));
    });
  }

  Future<void> _syncMarker(int revision) async {
    final controller = _mapController;
    if (controller == null || !_styleLoaded) return;

    final point = _tappedLocation ?? _currentLocation;
    await controller.clearCircles();
    if (!mounted || revision != _markerRevision) return;
    if (point == null) return;

    if (_tappedLocation != null) {
      await controller.addCircles(
        [
          maplibre.CircleOptions(
            geometry: maplibre.LatLng(point.latitude, point.longitude),
            circleRadius: 18,
            circleColor: '#F44336',
            circleOpacity: 0.12,
          ),
          maplibre.CircleOptions(
            geometry: maplibre.LatLng(point.latitude, point.longitude),
            circleRadius: 9,
            circleColor: '#F44336',
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 3,
          ),
        ],
        const [
          {'type': 'selectedPosition'},
          {'type': 'selectedPosition'},
        ],
      );
      return;
    }

    await controller.addCircles(
      [
        maplibre.CircleOptions(
          geometry: maplibre.LatLng(point.latitude, point.longitude),
          circleRadius: 18,
          circleColor: '#1976D2',
          circleOpacity: 0.15,
        ),
        maplibre.CircleOptions(
          geometry: maplibre.LatLng(point.latitude, point.longitude),
          circleRadius: 10,
          circleColor: '#FFFFFF',
          circleStrokeColor: '#1976D2',
          circleStrokeWidth: 2,
        ),
        maplibre.CircleOptions(
          geometry: maplibre.LatLng(point.latitude, point.longitude),
          circleRadius: 6,
          circleColor: '#1976D2',
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 1,
        ),
      ],
      const [
        {'type': 'currentLocation'},
        {'type': 'currentLocation'},
        {'type': 'currentLocation'},
      ],
    );
  }

  Future<void> _centerOnCurrentLocation() async {
    setState(() => _isLoadingLocation = true);
    try {
      // Verificare i permessi
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          setState(() => _isLoadingLocation = false);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Permesso di localizzazione negato'),
                backgroundColor: Colors.red,
                duration: Duration(seconds: 5),
              ),
            );
          }
          return;
        }
      }

      // Ottenere la posizione corrente
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );
      final newLocation = LatLng(position.latitude, position.longitude);

      setState(() {
        _currentLocation = newLocation;
        _tappedLocation = null; // Reset il marker del tap
        _isLoadingLocation = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scheduleMarkerSync();
      });

      widget.onPositionSet(position.latitude, position.longitude);

      // Centrare la mappa sulla posizione corrente
      _moveTo(position.latitude, position.longitude);
    } catch (e) {
      setState(() => _isLoadingLocation = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Errore nella localizzazione: $e'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 5),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final initialCenter =
        widget.initialLatitude != null && widget.initialLongitude != null
        ? LatLng(widget.initialLatitude!, widget.initialLongitude!)
        : LatLng(41.9028, 12.4964); // Default: Roma

    return Stack(
      children: [
        /*--------------------------------------------------+
        | Mappa                                             |
        +--------------------------------------------------*/
        FutureBuilder<String>(
          future: _mapStyle,
          builder: (context, styleSnapshot) {
            if (styleSnapshot.hasError) {
              return Center(
                child: Text(
                  'Errore nel caricamento della mappa: '
                  '${styleSnapshot.error}',
                  textAlign: TextAlign.center,
                ),
              );
            }
            if (!styleSnapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            return maplibre.MapLibreMap(
              initialCameraPosition: maplibre.CameraPosition(
                target: maplibre.LatLng(
                  initialCenter.latitude,
                  initialCenter.longitude,
                ),
                zoom: 16,
              ),
              styleString: styleSnapshot.data!,
              compassViewPosition: maplibre.CompassViewPosition.topRight,
              compassViewMargins: math.Point<double>(12, 76),
              scrollGesturesEnabled: widget.gesturesEnabled,
              zoomGesturesEnabled: widget.gesturesEnabled,
              rotateGesturesEnabled: widget.gesturesEnabled,
              tiltGesturesEnabled: widget.gesturesEnabled,
              onMapCreated: (controller) {
                _mapController = controller;
                _updateMapPadding();
              },
              onStyleLoadedCallback: _onStyleLoaded,
              onMapClick: (point, coordinates) {
                final tapped = LatLng(
                  coordinates.latitude,
                  coordinates.longitude,
                );
                setState(() => _tappedLocation = tapped);
                _scheduleMarkerSync();
                widget.onPositionSet(tapped.latitude, tapped.longitude);
              },
              doubleClickZoomEnabled: false,
              annotationConsumeTapEvents: const [
                maplibre.AnnotationType.symbol,
                maplibre.AnnotationType.fill,
                maplibre.AnnotationType.line,
              ],
            );
          },
        ),
        /*--------------------------------------------------+
        | Loader di caricamento della posizione             |
        +--------------------------------------------------*/
        if (_isLoadingLocation)
          Container(
            color: Color.fromRGBO(0, 0, 0, 0.3),
            alignment: Alignment.topCenter,
            padding: const EdgeInsets.only(top: 100),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
                SizedBox(height: 16),
                Text(
                  'Localizzazione in corso...',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/*====================================================================================================+
| FormMapController                                                                                   |
+====================================================================================================*/
class FormMapController {
  // Riferimento al metodo interno della mappa (_moveTo) che effettua lo spostamento
  // viene assegnato tramite bind() quando la mappa è pronta
  void Function(double lat, double lon)? _move;

  // Riferimento al metodo interno della mappa (_centerOnCurrentLocation)
  // viene assegnato tramite bindCurrentLocation() quando la mappa è pronta
  Future<void> Function()? _centerOnCurrentLocation;
  void Function(double lat, double lon)? _selectPosition;

  // Serve a collegare il controller al metodo interno della mappa (_moveTo)
  // viene chiamato da FormMap nello initState.
  void bind(void Function(double lat, double lon) fn) {
    _move = fn;
  }

  // Serve a collegare il controller al metodo interno della mappa (_centerOnCurrentLocation)
  // viene chiamato da FormMap nello initState.
  void bindCurrentLocation(Future<void> Function() fn) {
    _centerOnCurrentLocation = fn;
  }

  void bindSelectPosition(void Function(double lat, double lon) fn) {
    _selectPosition = fn;
  }

  // Questo è il metodo pubblico che chiama la mappa per muovere il centro
  // viene usato da altri widget, ad esempio la lista, senza fare setState
  void moveTo(double lat, double lon) {
    _move?.call(lat, lon); // Se _move non è ancora assegnato, non fa nulla
  }

  // Questo è il metodo pubblico che chiama la mappa per centrarsi sulla posizione corrente
  Future<void> centerOnCurrentLocation() async {
    await _centerOnCurrentLocation?.call();
  }

  void selectPosition(double lat, double lon) {
    _selectPosition?.call(lat, lon);
  }
}
