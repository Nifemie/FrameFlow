import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/asset_transform.dart';
import 'package:frameflow/models/image_item.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/services/image_property_copy_service.dart';
import 'package:frameflow/services/property_copy_service.dart';

void main() {
  group('selective inspector property copy', () {
    test('copy all image settings merges changes across inspector groups', () {
      const source = ImageItem(
        id: 'source',
        filePath: 'color_background',
        displayName: 'Source background',
        orderIndex: 0,
        transform: AssetTransform(
          positionX: 0.25,
          scaleX: 1.4,
          scaleY: 1.4,
          rotation: 0.3,
          opacity: 0.8,
        ),
        backgroundColorValue: 0xFF112233,
      );

      final fields = ImagePropertyCopyService.allChangedFields(source);
      expect(fields['transform'], containsPair('positionX', 0.25));
      expect(fields['transform'], containsPair('scaleX', 1.4));
      expect(fields['transform'], containsPair('rotation', 0.3));
      expect(fields['transform'], containsPair('opacity', 0.8));
      expect(fields['backgroundColorValue'], 0xFF112233);
    });

    test('copy all text settings combines changes across caption groups', () {
      const source = TextOverlayItem(
        id: 'source',
        text: 'Caption',
        startMs: 0,
        fontSize: 52,
        backgroundOpacity: 0.6,
        positionX: 0.3,
        rotation: 0.25,
      );

      final fields = PropertyCopyService.allChangedTextFields(source);
      expect(fields['fontSize'], 52.0);
      expect(fields['backgroundOpacity'], 0.6);
      expect(fields['positionX'], 0.3);
      expect(fields['rotation'], 0.25);
      expect(fields.containsKey('text'), isFalse);
      expect(fields.containsKey('startMs'), isFalse);
    });
    test(
      'image motion payload includes every changed transform in its group',
      () {
        const item = ImageItem(
          id: 'source',
          filePath: 'source.png',
          displayName: 'Source',
          orderIndex: 0,
          transform: AssetTransform(
            positionX: 0.3,
            positionY: -0.2,
            scaleX: 1.5,
            scaleY: 1.5,
            rotation: 0.5,
            opacity: 0.75,
          ),
        );

        final values = ImagePropertyCopyService.changedFields(
          item,
          'Motion & Effects',
        );
        expect(values['transform'], {
          'positionX': 0.3,
          'positionY': -0.2,
          'scaleX': 1.5,
          'scaleY': 1.5,
          'rotation': 0.5,
          'opacity': 0.75,
        });
        expect(values.containsKey('fitMode'), isFalse);
      },
    );

    test(
      'image motion paste preserves target settings not in copied payload',
      () {
        const target = ImageItem(
          id: 'target',
          filePath: 'target.png',
          displayName: 'Target',
          orderIndex: 1,
          transform: AssetTransform(scaleX: 1.5, scaleY: 1.5),
        );

        final result = ImagePropertyCopyService.applyFields(target, const {
          'transform': {'positionX': 0.3, 'rotation': 0.5, 'opacity': 0.75},
        });

        expect(result.transform.positionX, 0.3);
        expect(result.transform.rotation, 0.5);
        expect(result.transform.opacity, 0.75);
        expect(result.transform.scaleX, 1.5);
        expect(result.id, 'target');
      },
    );

    test('text style paste preserves target text and timing', () {
      const source = TextOverlayItem(
        id: 'source',
        text: 'SOURCE',
        startMs: 100,
        fontSize: 52,
      );
      const target = TextOverlayItem(
        id: 'target',
        text: 'TARGET',
        startMs: 1500,
        durationMs: 4500,
        fontSize: 30,
      );

      final changed = PropertyCopyService.changedTextFields(
        source,
        'Typography & Layout',
      );
      expect(changed, containsPair('fontSize', 52.0));
      expect(changed.containsKey('startMs'), isFalse);
      expect(changed.containsKey('text'), isFalse);

      final result = PropertyCopyService.applyTextFields(target, changed);
      expect(result.id, 'target');
      expect(result.text, 'TARGET');
      expect(result.startMs, 1500);
      expect(result.durationMs, 4500);
      expect(result.fontSize, 52.0);
    });

    test('copying a solid color background clears the target gradient', () {
      const source = ImageItem(
        id: 'source',
        filePath: 'color_background',
        displayName: 'Solid',
        orderIndex: 0,
        backgroundColorValue: 0xFF112233,
      );
      const target = ImageItem(
        id: 'target',
        filePath: 'color_background',
        displayName: 'Gradient',
        orderIndex: 1,
        backgroundColorValue: 0xFF445566,
      );
      final values = ImagePropertyCopyService.changedFields(
        source,
        'Background',
      );
      final result = ImagePropertyCopyService.applyFields(target, values);
      expect(result.backgroundColorValue, 0xFF112233);
      expect(result.backgroundGradient, isNull);
    });
  });
}
