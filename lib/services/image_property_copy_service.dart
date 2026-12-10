import '../models/asset_animation.dart';
import '../models/asset_transform.dart';
import '../models/gradient_spec.dart';
import '../models/image_item.dart';

class ImagePropertyCopyService {
  static Map<String, dynamic> allChangedFields(ImageItem item) {
    final result = <String, dynamic>{};
    for (final section in const [
      'Framing & Alignment',
      'Motion & Effects',
      'Background',
    ]) {
      final changed = changedFields(item, section);
      final transform = changed['transform'];
      if (transform is Map) {
        result
            .putIfAbsent('transform', () => <String, dynamic>{})
            .addAll(Map<String, dynamic>.from(transform));
      }
      for (final entry in changed.entries) {
        if (entry.key != 'transform') result[entry.key] = entry.value;
      }
    }
    return result;
  }

  static Map<String, dynamic> changedFields(ImageItem item, String section) {
    final result = <String, dynamic>{};
    final current = item.transform.toJson();
    final defaults = AssetTransform.identity.toJson();

    if (section == 'Framing & Alignment') {
      for (final key in const [
        'positionX',
        'positionY',
        'scaleX',
        'scaleY',
        'anchorX',
        'anchorY',
        'maintainAspectRatio',
      ]) {
        if (current[key] != defaults[key]) {
          result.putIfAbsent('transform', () => <String, dynamic>{})[key] =
              current[key];
        }
      }
      if (item.fitMode != ImageFitMode.fit) {
        result['fitMode'] = item.fitMode.name;
      }
    } else if (section == 'Motion & Effects') {
      // The Motion & Effects inspector group exposes the full clip transform
      // (position, scale, rotation, and opacity) alongside animation presets.
      // Keep its copy payload aligned with every editable setting in that group.
      for (final key in const [
        'positionX',
        'positionY',
        'scaleX',
        'scaleY',
        'rotation',
        'opacity',
      ]) {
        if (current[key] != defaults[key]) {
          result.putIfAbsent('transform', () => <String, dynamic>{})[key] =
              current[key];
        }
      }
      if (item.animations.isNotEmpty) {
        result['animations'] = item.animations
            .map((animation) => animation.toJson())
            .toList();
      }
    } else if (section == 'Background' && item.isColorBackground) {
      if (item.backgroundColorValue != null) {
        result['backgroundColorValue'] = item.backgroundColorValue;
        // A solid background is a deliberate value too; carry it across so a
        // target's previous gradient does not unexpectedly remain active.
        result['backgroundGradient'] = item.backgroundGradient?.toJson();
      }
    }
    return result;
  }

  static ImageItem applyFields(ImageItem target, Map<String, dynamic> fields) {
    var transform = target.transform;
    final rawTransform = fields['transform'];
    if (rawTransform is Map) {
      transform = AssetTransform.fromJson({
        ...target.transform.toJson(),
        ...Map<String, dynamic>.from(rawTransform),
      });
    }

    ImageFitMode? fitMode;
    final rawFitMode = fields['fitMode'];
    if (rawFitMode is String) {
      fitMode = ImageFitMode.values.firstWhere(
        (mode) => mode.name == rawFitMode,
        orElse: () => target.fitMode,
      );
    }

    List<AssetAnimation>? animations;
    final rawAnimations = fields['animations'];
    if (rawAnimations is List) {
      animations = rawAnimations
          .whereType<Map>()
          .map(
            (value) =>
                AssetAnimation.fromJson(Map<String, dynamic>.from(value)),
          )
          .map(
            (animation) =>
                animation.copyWith(id: '${animation.id}_${target.id}'),
          )
          .toList();
    }

    final colorValue = fields['backgroundColorValue'];
    if (colorValue is int) {
      final rawGradient = fields['backgroundGradient'];
      final gradient = rawGradient is Map
          ? GradientSpec.fromJson(Map<String, dynamic>.from(rawGradient))
          : null;
      return target.copyWith(
        transform: transform,
        fitMode: fitMode,
        animations: animations,
        backgroundColorValue: colorValue,
        backgroundGradient: gradient,
        clearBackgroundGradient: rawGradient == null,
      );
    }
    return target.copyWith(
      transform: transform,
      fitMode: fitMode,
      animations: animations,
    );
  }
}
