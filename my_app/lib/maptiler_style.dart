import 'dart:convert';

import 'package:http/http.dart' as http;

const _mapTilerStyleUrl =
    'https://api.maptiler.com/maps/streets-v4/style.json?key=k8cZ1Gqxm0TUPe6i10L8';

Future<String> loadMapTilerStyle() async {
  final response = await http
      .get(Uri.parse(_mapTilerStyleUrl))
      .timeout(const Duration(seconds: 20));
  if (response.statusCode != 200) {
    throw StateError('MapTiler ha restituito HTTP ${response.statusCode}.');
  }

  final decoded = jsonDecode(response.body);
  if (decoded is! Map<String, dynamic> || decoded['layers'] is! List) {
    throw const FormatException('Lo stile MapTiler non è valido.');
  }

  for (final layer in decoded['layers'] as List) {
    if (layer is! Map<String, dynamic> || layer['type'] != 'symbol') {
      continue;
    }

    final layout = layer['layout'];
    if (layout is! Map<String, dynamic> || !layout.containsKey('text-field')) {
      continue;
    }

    layout['text-rotation-alignment'] = 'viewport-glyph';
    if (layout.containsKey('text-size')) {
      layout['text-size'] = _enlargeTextSize(layout['text-size']);
    }
  }

  return jsonEncode(decoded);
}

Object? _enlargeTextSize(Object? textSize) {
  const scale = 1.15;
  if (textSize is num) return textSize * scale;
  if (textSize is List) {
    if (textSize.isNotEmpty &&
        (textSize.first == 'step' || textSize.first == 'interpolate')) {
      final scaled = List<Object?>.from(textSize);
      final firstOutputIndex = textSize.first == 'step' ? 2 : 4;
      for (var index = firstOutputIndex; index < scaled.length; index += 2) {
        scaled[index] = _scaleTextSizeOutput(scaled[index], scale);
      }
      return scaled;
    }
    return ['*', textSize, scale];
  }
  if (textSize is Map<String, dynamic>) {
    final scaled = Map<String, dynamic>.from(textSize);
    final stops = scaled['stops'];
    if (stops is List) {
      scaled['stops'] = stops.map((stop) {
        if (stop is! List || stop.length < 2 || stop.last is! num) {
          return stop;
        }
        return [...stop.take(stop.length - 1), stop.last * scale];
      }).toList();
    }
    if (scaled['default'] is num) {
      scaled['default'] = (scaled['default'] as num) * scale;
    }
    return scaled;
  }
  return textSize;
}

Object? _scaleTextSizeOutput(Object? output, double scale) {
  if (output is num) return output * scale;
  return ['*', output, scale];
}
