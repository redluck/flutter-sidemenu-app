import 'package:flutter/material.dart';
import 'package:my_app/landmark_form/actions_row_form.dart';
import 'package:my_app/landmark_form/form_box.dart';
import 'package:my_app/landmark_form/form_map.dart';
import 'package:my_app/map_search.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

class LandmarkForm extends StatefulWidget {
  final String? placeId;
  final String? initialName;
  final String? initialDescription;
  final String? initialSet;
  final double? initialLatitude;
  final double? initialLongitude;

  const LandmarkForm({
    super.key,
    this.placeId,
    this.initialName,
    this.initialDescription,
    this.initialSet,
    this.initialLatitude,
    this.initialLongitude,
  });

  @override
  State<LandmarkForm> createState() => _LandmarkFormState();
}

class _LandmarkFormState extends State<LandmarkForm> {
  bool _isCollapsed = false;
  bool _isFormHovered = false;
  static const double _expandedHeight = 440;
  static const double _collapsedHeight = 75;
  late final FormMapController _mapController;
  double? _selectedLat;
  double? _selectedLon;

  void _onPositionSet(double lat, double lon) {
    setState(() {
      _selectedLat = lat;
      _selectedLon = lon;
    });
  }

  @override
  void initState() {
    super.initState();
    _mapController = FormMapController();

    // Se ci sono coordinate iniziali, usa quelle
    if (widget.initialLatitude != null && widget.initialLongitude != null) {
      _selectedLat = widget.initialLatitude;
      _selectedLon = widget.initialLongitude;
    }
  }

  void _toggleCollapse() {
    setState(() {
      _isCollapsed = !_isCollapsed;
    });
  }

  void _setFormHovered(bool isHovered) {
    if (_isFormHovered == isHovered) return;
    setState(() => _isFormHovered = isHovered);
  }

  Future<void> _onMyLocationPressed() async {
    await _mapController.centerOnCurrentLocation();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Landmark Form',
          style: TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        backgroundColor: Color(0xFF1B5E20),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            /*====================================================================================================+
            | Mappa che riempie lo schermo                                                                        |
            +====================================================================================================*/
            Positioned.fill(
              child: FormMap(
                onPositionSet: _onPositionSet,
                controller: _mapController,
                gesturesEnabled: !_isFormHovered,
                bottomPadding: _isCollapsed
                    ? _collapsedHeight + 8
                    : _expandedHeight + 8,
                initialLatitude: widget.initialLatitude,
                initialLongitude: widget.initialLongitude,
              ),
            ),
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: SafeArea(
                bottom: false,
                child: PointerInterceptor(
                  child: MapSearchBox(
                    onResultSelected: (result) {
                      _mapController.selectPosition(
                        result.latitude,
                        result.longitude,
                      );
                    },
                  ),
                ),
              ),
            ),
            /*====================================================================================================+
            | Div fisso sotto la mappa con comportamento collapse/expand                                          |
            +====================================================================================================*/
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: MouseRegion(
                onEnter: (_) => _setFormHovered(true),
                onExit: (_) => _setFormHovered(false),
                child: Material(
                  elevation: 8,
                  borderRadius: BorderRadius.circular(12),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    curve: Curves.easeInOut,
                    height: _isCollapsed ? _collapsedHeight : _expandedHeight,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        /*--------------------------------------------------+
                      | Row con i pulsanti                                |
                      +--------------------------------------------------*/
                        ActionsRowForm(
                          collapsed: _isCollapsed,
                          onOpenClosePressed: _toggleCollapse,
                          onMyLocationPressed: _onMyLocationPressed,
                        ),
                        /*--------------------------------------------------+
                      | Form                                              |
                      +--------------------------------------------------*/
                        FormBox(
                          collapsed: _isCollapsed,
                          latitude: _selectedLat,
                          longitude: _selectedLon,
                          placeId: widget.placeId,
                          initialName: widget.initialName,
                          initialDescription: widget.initialDescription,
                          initialSet: widget.initialSet,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
