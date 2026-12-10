import 'package:flutter_riverpod/flutter_riverpod.dart';

/// In-memory inspector clipboard. It intentionally stores only properties that
/// differ from their model defaults, so pasting leaves all other target values
/// unchanged.
class PropertyCopyPayload {
  final String kind;
  final String section;
  final Map<String, dynamic> values;
  final String? sourceText;

  const PropertyCopyPayload({
    required this.kind,
    required this.section,
    required this.values,
    this.sourceText,
  });

  bool get isEmpty => values.isEmpty;
}

final propertyCopyProvider = StateProvider<PropertyCopyPayload?>((ref) => null);
