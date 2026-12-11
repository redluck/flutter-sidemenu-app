import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as maplibre;
import 'package:my_app/firestore_service.dart';
import 'package:my_app/maptiler_style.dart';

class HomeMap extends StatefulWidget {
  final HomeMapController controller;

  final void Function(
    String id,
    String name,
    String description,
    String set,
    double latitude,
    double longitude,
  )
  onMarkerTap;
  final ValueNotifier<String> selectedPlaceIdNotifier;
  final String? selectedSet;
  final LatLng? initialCenter;
  final bool gesturesEnabled;
  final double bottomPadding;

  const HomeMap({
    super.key,
    required this.controller,
    required this.onMarkerTap,
    required this.selectedPlaceIdNotifier,
    this.gesturesEnabled = true,
    this.bottomPadding = 0,
    this.selectedSet,
    this.initialCenter,
  });

  @override
  State<HomeMap> createState() => _HomeMapState();
}

class _HomeMapState extends State<HomeMap> {
  late final Future<String> _mapStyle = loadMapTilerStyle();
  late Stream<QuerySnapshot> _placesStream;
  maplibre.MapLibreMapController? _mapController;
  LatLng? _currentLocation;
  bool _isLoadingLocation = false;
  bool _styleLoaded = false;
  int _markerRevision = 0;
  List<_PlaceMarker>? _lastScheduledPlaces;
  String? _lastScheduledSelectedId;
  LatLng? _lastScheduledCurrentLocation;
  LatLng? _searchResultLocation;
  LatLng? _lastScheduledSearchLocation;
  final Map<String, maplibre.Circle> _placeCircles = {};
  final List<maplibre.Circle> _searchResultCircles = [];
  final List<maplibre.Circle> _currentLocationCircles = [];
  String? _syncedSelectedPlaceId;
  LatLng? _syncedSearchResultLocation;
  LatLng? _syncedCurrentLocation;

  @override
  void initState() {
    super.initState();
    _placesStream = _createPlacesStream();
    widget.controller.bind(_moveTo);
    widget.controller.bindCurrentLocation(_centerOnCurrentLocation);
    widget.controller.bindSearchResult(_showSearchResult);
  }

  @override
  void didUpdateWidget(covariant HomeMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedSet != oldWidget.selectedSet) {
      _placesStream = _createPlacesStream();
    }
    if (widget.bottomPadding != oldWidget.bottomPadding && _styleLoaded) {
      _updateMapPadding();
    }
    if (widget.initialCenter != oldWidget.initialCenter &&
        widget.initialCenter != null) {
      _moveToCenter(widget.initialCenter!, 11);
    }
  }

  Stream<QuerySnapshot> _createPlacesStream() {
    return FirestoreService().getPlaces(widget.selectedSet);
  }

  void _updateMapPadding() {
    final controller = _mapController;
    if (controller != null) {
      unawaited(controller.setPadding(bottom: widget.bottomPadding));
    }
  }

  void _moveToCenter(LatLng center, double zoom) {
    _mapController?.animateCamera(
      maplibre.CameraUpdate.newLatLngZoom(
        maplibre.LatLng(center.latitude, center.longitude),
        zoom,
      ),
    );
  }

  void _moveTo(double lat, double lon) {
    _moveToCenter(LatLng(lat, lon), 16.0);
  }

  void _showSearchResult(double lat, double lon) {
    _moveToCenter(LatLng(lat, lon), 16);
    setState(() {
      _searchResultLocation = LatLng(lat, lon);
    });
  }

  void _onMapCreated(maplibre.MapLibreMapController controller) {
    _mapController = controller;
    controller.onCircleTapped.add(_onCircleTapped);
  }

  void _onStyleLoaded() {
    if (!mounted) return;
    _lastScheduledPlaces = null;
    _lastScheduledSelectedId = null;
    _lastScheduledCurrentLocation = null;
    _lastScheduledSearchLocation = null;
    _placeCircles.clear();
    _searchResultCircles.clear();
    _currentLocationCircles.clear();
    _syncedSelectedPlaceId = null;
    _syncedSearchResultLocation = null;
    _syncedCurrentLocation = null;
    unawaited(_configureMarkerFeatureState());
    setState(() => _styleLoaded = true);
    _updateMapPadding();
  }

  Future<void> _configureMarkerFeatureState() async {
    final controller = _mapController;
    if (controller == null) return;

    if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) {
      return;
    }

    final layerIds = controller.circleManager?.layerIds;
    if (layerIds == null || layerIds.isEmpty) return;

    await controller.setLayerProperties(
      layerIds.first,
      maplibre.CircleLayerProperties(
        circleRadius: 9,
        circleColor: const [
          'case',
          [
            '==',
            ['feature-state', 'selected'],
            true,
          ],
          '#4CAF50',
          '#F44336',
        ],
        circleStrokeWidth: 1,
        circleStrokeColor: '#FFFFFF',
      ),
    );
    if (!mounted) return;
  }

  void _onCircleTapped(maplibre.Circle circle) {
    final data = circle.data;
    if (data == null || data['type'] != 'place') return;

    final id = data['id'] as String;
    _updateSelectedCircleImmediately(id);
    widget.onMarkerTap(
      id,
      data['name'] as String,
      data['description'] as String,
      data['set'] as String,
      (data['latitude'] as num).toDouble(),
      (data['longitude'] as num).toDouble(),
    );
  }

  void _updateSelectedCircleImmediately(String id) {
    final controller = _mapController;
    if (controller == null) return;

    final previousId = _syncedSelectedPlaceId;
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.android) {
      unawaited(_setMarkerFeatureState(id, true));
      if (previousId != null && previousId != id) {
        unawaited(_setMarkerFeatureState(previousId, false));
      }
    } else {
      final selectedCircle = _placeCircles[id];
      if (selectedCircle != null) {
        unawaited(
          controller.updateCircle(
            selectedCircle,
            maplibre.CircleOptions(
              circleRadius: 9,
              circleColor: '#4CAF50',
              circleStrokeColor: '#FFFFFF',
              circleStrokeWidth: 1,
            ),
          ),
        );
      }
      if (previousId != null && previousId != id) {
        final previousCircle = _placeCircles[previousId];
        if (previousCircle != null) {
          unawaited(
            controller.updateCircle(
              previousCircle,
              maplibre.CircleOptions(
                circleRadius: 9,
                circleColor: '#F44336',
                circleStrokeColor: '#FFFFFF',
                circleStrokeWidth: 1,
              ),
            ),
          );
        }
      }
    }
    _syncedSelectedPlaceId = id;
  }

  Future<void> _setMarkerFeatureState(String id, bool selected) async {
    final controller = _mapController;
    if (controller == null) return;
    final layerIds = controller.circleManager?.layerIds;
    if (layerIds == null || layerIds.isEmpty) return;
    final featureId = _placeCircles[id]?.id ?? id;
    await controller.setFeatureState(layerIds.first, featureId, {
      'selected': selected,
    });
  }

  Future<void> _onMapClick(
    math.Point<double> point,
    maplibre.LatLng coordinates,
  ) async {
    if (!kIsWeb) return;
    final places = _lastScheduledPlaces;
    final controller = _mapController;
    if (places == null || places.isEmpty || controller == null) return;

    _PlaceMarker? nearest;
    double nearestDistance = 24 * 24;
    for (final place in places) {
      final screenPoint = await controller.toScreenLocation(
        maplibre.LatLng(place.latitude, place.longitude),
      );
      final dx = screenPoint.x - point.x;
      final dy = screenPoint.y - point.y;
      final distance = dx * dx + dy * dy;
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearest = place;
      }
    }

    if (nearest != null) {
      _updateSelectedCircleImmediately(nearest.id);
      widget.onMarkerTap(
        nearest.id,
        nearest.name,
        nearest.description,
        nearest.set,
        nearest.latitude,
        nearest.longitude,
      );
    }
  }

  void _scheduleMarkerSync(List<_PlaceMarker> places, String selectedId) {
    if (_lastScheduledSelectedId == selectedId &&
        _samePlaceMarkers(_lastScheduledPlaces, places) &&
        _sameLocation(_lastScheduledCurrentLocation, _currentLocation) &&
        _sameLocation(_lastScheduledSearchLocation, _searchResultLocation)) {
      return;
    }

    _lastScheduledPlaces = List<_PlaceMarker>.unmodifiable(places);
    _lastScheduledSelectedId = selectedId;
    _lastScheduledCurrentLocation = _currentLocation;
    _lastScheduledSearchLocation = _searchResultLocation;
    final revision = ++_markerRevision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_styleLoaded || _mapController == null) return;
      unawaited(_syncMarkers(places, selectedId, revision));
    });
  }

  bool _sameLocation(LatLng? previous, LatLng? current) {
    if (previous == null || current == null) {
      return previous == current;
    }
    return previous.latitude == current.latitude &&
        previous.longitude == current.longitude;
  }

  bool _samePlaceMarkers(
    List<_PlaceMarker>? previous,
    List<_PlaceMarker> current,
  ) {
    if (previous == null || previous.length != current.length) return false;

    for (var index = 0; index < previous.length; index++) {
      final oldPlace = previous[index];
      final newPlace = current[index];
      if (oldPlace.id != newPlace.id ||
          oldPlace.name != newPlace.name ||
          oldPlace.description != newPlace.description ||
          oldPlace.set != newPlace.set ||
          oldPlace.latitude != newPlace.latitude ||
          oldPlace.longitude != newPlace.longitude) {
        return false;
      }
    }
    return true;
  }

  Future<void> _syncMarkers(
    List<_PlaceMarker> places,
    String selectedId,
    int revision,
  ) async {
    final controller = _mapController;
    if (controller == null || !_styleLoaded) return;

    final placeIds = places.map((place) => place.id).toSet();
    final removedPlaceCircles = _placeCircles.entries
        .where((entry) => !placeIds.contains(entry.key))
        .map((entry) => entry.value)
        .toList();
    if (removedPlaceCircles.isNotEmpty) {
      await controller.removeCircles(removedPlaceCircles);
      if (!mounted || revision != _markerRevision) return;
      for (final circle in removedPlaceCircles) {
        _placeCircles.removeWhere((id, value) => value == circle);
      }
    }

    final missingPlaces = <_PlaceMarker>[];
    for (final place in places) {
      final circle = _placeCircles[place.id];
      if (circle != null) {
        final isSelected = place.id == selectedId;
        final wasSelected = place.id == _syncedSelectedPlaceId;
        if (isSelected != wasSelected) {
          if (kIsWeb || defaultTargetPlatform == TargetPlatform.android) {
            unawaited(_setMarkerFeatureState(place.id, isSelected));
          } else {
            unawaited(
              controller.updateCircle(
                circle,
                maplibre.CircleOptions(
                  circleRadius: 9,
                  circleColor: place.id == selectedId ? '#4CAF50' : '#F44336',
                  circleStrokeColor: '#FFFFFF',
                  circleStrokeWidth: 1,
                ),
              ),
            );
          }
        }
      } else {
        missingPlaces.add(place);
      }
    }
    _syncedSelectedPlaceId = selectedId;

    if (missingPlaces.isNotEmpty) {
      final circles = await controller.addCircles(
        missingPlaces.map((place) {
          return maplibre.CircleOptions(
            geometry: maplibre.LatLng(place.latitude, place.longitude),
            circleRadius: 9,
            circleColor: place.id == selectedId ? '#4CAF50' : '#F44336',
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 1,
          );
        }).toList(),
        missingPlaces.map((place) {
          return {
            'type': 'place',
            'id': place.id,
            'name': place.name,
            'description': place.description,
            'set': place.set,
            'latitude': place.latitude,
            'longitude': place.longitude,
          };
        }).toList(),
      );
      if (!mounted || revision != _markerRevision) return;
      for (var index = 0; index < missingPlaces.length; index++) {
        _placeCircles[missingPlaces[index].id] = circles[index];
      }
      if (kIsWeb || defaultTargetPlatform == TargetPlatform.android) {
        for (final place in missingPlaces) {
          unawaited(_setMarkerFeatureState(place.id, place.id == selectedId));
        }
      }
    }

    if (!_sameLocation(_syncedSearchResultLocation, _searchResultLocation)) {
      if (_searchResultCircles.isNotEmpty) {
        await controller.removeCircles(_searchResultCircles);
        if (!mounted || revision != _markerRevision) return;
        _searchResultCircles.clear();
      }
      _syncedSearchResultLocation = _searchResultLocation;
    }
    if (_searchResultLocation != null &&
        _searchResultCircles.isEmpty &&
        _sameLocation(_syncedSearchResultLocation, _searchResultLocation)) {
      final circles = await controller.addCircles(
        [
          maplibre.CircleOptions(
            geometry: maplibre.LatLng(
              _searchResultLocation!.latitude,
              _searchResultLocation!.longitude,
            ),
            circleRadius: 18,
            circleColor: '#F44336',
            circleOpacity: 0.12,
          ),
          maplibre.CircleOptions(
            geometry: maplibre.LatLng(
              _searchResultLocation!.latitude,
              _searchResultLocation!.longitude,
            ),
            circleRadius: 9,
            circleColor: '#F44336',
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 3,
          ),
        ],
        const [
          {'type': 'searchResult'},
          {'type': 'searchResult'},
        ],
      );
      _searchResultCircles.addAll(circles);
    }

    if (!_sameLocation(_syncedCurrentLocation, _currentLocation)) {
      if (_currentLocationCircles.isNotEmpty) {
        await controller.removeCircles(_currentLocationCircles);
        if (!mounted || revision != _markerRevision) return;
        _currentLocationCircles.clear();
      }
      _syncedCurrentLocation = _currentLocation;
    }
    if (_currentLocation != null &&
        _currentLocationCircles.isEmpty &&
        _sameLocation(_syncedCurrentLocation, _currentLocation)) {
      final circles = await controller.addCircles(
        [
          maplibre.CircleOptions(
            geometry: maplibre.LatLng(
              _currentLocation!.latitude,
              _currentLocation!.longitude,
            ),
            circleRadius: 18,
            circleColor: '#1976D2',
            circleOpacity: 0.15,
          ),
          maplibre.CircleOptions(
            geometry: maplibre.LatLng(
              _currentLocation!.latitude,
              _currentLocation!.longitude,
            ),
            circleRadius: 10,
            circleColor: '#FFFFFF',
            circleStrokeColor: '#1976D2',
            circleStrokeWidth: 2,
          ),
          maplibre.CircleOptions(
            geometry: maplibre.LatLng(
              _currentLocation!.latitude,
              _currentLocation!.longitude,
            ),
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
      _currentLocationCircles.addAll(circles);
    }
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
        _isLoadingLocation = false;
      });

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
    /*--------------------------------------------------+
    | Elenco dei markers                                |
    +--------------------------------------------------*/
    return Stack(
      children: [
        StreamBuilder<QuerySnapshot>(
          stream: _placesStream,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final places = snapshot.data!.docs.map((doc) {
              final data = doc.data() as Map<String, dynamic>;
              return _PlaceMarker(
                id: doc.id,
                name: data['name'] as String,
                description: (data['description'] as String?) ?? '',
                set: (data['set'] as String?) ?? '',
                latitude: (data['latitude'] as num).toDouble(),
                longitude: (data['longitude'] as num).toDouble(),
              );
            }).toList();

            return ValueListenableBuilder<String>(
              valueListenable: widget.selectedPlaceIdNotifier,
              builder: (context, selectedId, _) {
                _scheduleMarkerSync(places, selectedId);
                return FutureBuilder<String>(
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
                          (widget.initialCenter ?? LatLng(41.8000, 12.4964))
                              .latitude,
                          (widget.initialCenter ?? LatLng(41.8000, 12.4964))
                              .longitude,
                        ),
                        zoom: 11,
                      ),
                      styleString: styleSnapshot.data!,
                      compassViewPosition:
                          maplibre.CompassViewPosition.topRight,
                      compassViewMargins: math.Point<double>(12, 76),
                      scrollGesturesEnabled: widget.gesturesEnabled,
                      zoomGesturesEnabled: widget.gesturesEnabled,
                      rotateGesturesEnabled: widget.gesturesEnabled,
                      tiltGesturesEnabled: widget.gesturesEnabled,
                      onMapCreated: _onMapCreated,
                      onStyleLoadedCallback: _onStyleLoaded,
                      onMapClick: _onMapClick,
                      featureTapsTriggersMapClick: kIsWeb,
                      annotationConsumeTapEvents: const [
                        maplibre.AnnotationType.circle,
                      ],
                    );
                  },
                );
              },
            );
          },
        ),
        // Loader di caricamento della posizione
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

class _PlaceMarker {
  const _PlaceMarker({
    required this.id,
    required this.name,
    required this.description,
    required this.set,
    required this.latitude,
    required this.longitude,
  });

  final String id;
  final String name;
  final String description;
  final String set;
  final double latitude;
  final double longitude;
}

/*====================================================================================================+
| HomeMapController                                                                                   |
+====================================================================================================*/
class HomeMapController {
  // Riferimento al metodo interno della mappa (_moveTo) che effettua lo spostamento
  // viene assegnato tramite bind() quando la mappa è pronta
  void Function(double lat, double lon)? _move;

  // Riferimento al metodo interno della mappa (_centerOnCurrentLocation)
  // viene assegnato tramite bindCurrentLocation() quando la mappa è pronta
  Future<void> Function()? _centerOnCurrentLocation;
  void Function(double lat, double lon)? _showSearchResult;

  // Serve a collegare il controller al metodo interno della mappa (_moveTo)
  // viene chiamato da HomeMap nello initState.
  void bind(void Function(double lat, double lon) fn) {
    _move = fn;
  }

  // Serve a collegare il controller al metodo interno della mappa (_centerOnCurrentLocation)
  // viene chiamato da HomeMap nello initState.
  void bindCurrentLocation(Future<void> Function() fn) {
    _centerOnCurrentLocation = fn;
  }

  void bindSearchResult(void Function(double lat, double lon) fn) {
    _showSearchResult = fn;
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

  void showSearchResult(double lat, double lon) {
    _showSearchResult?.call(lat, lon);
  }
}
