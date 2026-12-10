import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:my_app/maptiler_style.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'dart:convert';

class MapSearchResult {
  const MapSearchResult({
    required this.name,
    required this.placeName,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final String placeName;
  final double latitude;
  final double longitude;
}

class MapSearchBox extends StatefulWidget {
  const MapSearchBox({super.key, required this.onResultSelected});

  final void Function(MapSearchResult result) onResultSelected;

  @override
  State<MapSearchBox> createState() => _MapSearchBoxState();
}

class _MapSearchBoxState extends State<MapSearchBox> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _debounce;
  List<MapSearchResult> _results = [];
  bool _loading = false;
  bool _hasSearched = false;
  String? _errorMessage;
  int _searchRevision = 0;
  bool _selectionTriggered = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    final revision = ++_searchRevision;
    _selectionTriggered = false;
    final trimmed = query.trim();
    if (trimmed.length < 3) {
      setState(() {
        _results = [];
        _loading = false;
        _hasSearched = false;
        _errorMessage = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      final uri =
          Uri.parse(
            'https://api.maptiler.com/geocoding/${Uri.encodeComponent(trimmed)}.json',
          ).replace(
            queryParameters: {
              'key': mapTilerKey,
              'autocomplete': 'true',
              'limit': '6',
            },
          );
      final response = await http.get(uri).timeout(const Duration(seconds: 12));
      if (!mounted || revision != _searchRevision) return;
      if (response.statusCode != 200) {
        throw StateError(
          'Ricerca non disponibile (HTTP ${response.statusCode})',
        );
      }

      final decoded = jsonDecode(response.body);
      final features = decoded is Map<String, dynamic>
          ? decoded['features'] as List<dynamic>? ?? const []
          : const [];
      final results = features
          .whereType<Map<String, dynamic>>()
          .map((feature) {
            final properties =
                feature['properties'] as Map<String, dynamic>? ?? {};
            final geometry = feature['geometry'] as Map<String, dynamic>? ?? {};
            final coordinates =
                geometry['coordinates'] as List<dynamic>? ?? const [];
            if (coordinates.length < 2) return null;
            final placeName =
                feature['place_name'] as String? ??
                properties['place_name'] as String? ??
                properties['name'] as String? ??
                '';
            final name =
                feature['text'] as String? ??
                properties['name'] as String? ??
                placeName.split(',').first;
            return MapSearchResult(
              name: name,
              placeName: placeName,
              latitude: (coordinates[1] as num).toDouble(),
              longitude: (coordinates[0] as num).toDouble(),
            );
          })
          .whereType<MapSearchResult>()
          .toList();

      setState(() {
        if (_controller.text.trim().toLowerCase() != trimmed.toLowerCase()) {
          return;
        }
        _results = results;
        _loading = false;
        _hasSearched = true;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted || revision != _searchRevision) return;
      setState(() {
        _results = [];
        _loading = false;
        _hasSearched = true;
        _errorMessage = 'Impossibile completare la ricerca';
      });
    }
  }

  void _onChanged(String value) {
    _selectionTriggered = false;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _search(value);
    });
  }

  void _select(MapSearchResult result) {
    if (_selectionTriggered) return;
    _selectionTriggered = true;
    FocusManager.instance.primaryFocus?.unfocus();
    _controller.text = result.placeName;
    setState(() {
      _results = [];
      _hasSearched = false;
      _errorMessage = null;
    });
    widget.onResultSelected(result);
  }

  @override
  Widget build(BuildContext context) {
    final showPanel =
        _focusNode.hasFocus &&
        (_loading || _results.isNotEmpty || _hasSearched);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          elevation: 8,
          shadowColor: Colors.black26,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            textInputAction: TextInputAction.search,
            onChanged: (value) {
              _onChanged(value);
            },
            onSubmitted: _search,
            decoration: InputDecoration(
              hintText: 'Search',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Cancella',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _controller.clear();
                        _searchRevision++;
                        _debounce?.cancel();
                        setState(() {
                          _results = [];
                          _loading = false;
                          _hasSearched = false;
                          _errorMessage = null;
                        });
                      },
                    ),
              filled: true,
              fillColor: Colors.white,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
        ),
        if (showPanel)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Material(
              elevation: 8,
              shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              color: Colors.white,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    : _results.isEmpty
                    ? Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          _errorMessage ?? 'Nessun risultato',
                          style: const TextStyle(color: Colors.black54),
                        ),
                      )
                    : ListView.separated(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        itemCount: _results.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final result = _results[index];
                          return PointerInterceptor(
                            child: Semantics(
                              button: true,
                              label: result.placeName,
                              child: Listener(
                                behavior: HitTestBehavior.opaque,
                                onPointerDown: (_) => _select(result),
                                child: Material(
                                  color: Colors.white,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 18,
                                          backgroundColor: Colors.green.shade50,
                                          foregroundColor:
                                              Colors.green.shade700,
                                          child: const Icon(
                                            Icons.location_on_outlined,
                                            size: 20,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                result.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.black87,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                result.placeName,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.black54,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ),
      ],
    );
  }
}
