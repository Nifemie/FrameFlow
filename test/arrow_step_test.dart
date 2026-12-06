import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/core/widgets/arrow_step_wrapper.dart';

void main() {
  group('ArrowStepSlider Tests', () {
    test('steps integer-range sliders by 1 and by 10 with Shift', () {
      expect(
        ArrowStepSlider.computeSteppedValue(
          value: 40,
          min: 12,
          max: 120,
          direction: 1,
          shiftPressed: false,
        ),
        equals(41),
      );
      expect(
        ArrowStepSlider.computeSteppedValue(
          value: 40,
          min: 12,
          max: 120,
          direction: -1,
          shiftPressed: false,
        ),
        equals(39),
      );
      expect(
        ArrowStepSlider.computeSteppedValue(
          value: 40,
          min: 12,
          max: 120,
          direction: 1,
          shiftPressed: true,
        ),
        equals(50),
      );
      expect(
        ArrowStepSlider.computeSteppedValue(
          value: 40,
          min: 12,
          max: 120,
          direction: -1,
          shiftPressed: true,
        ),
        equals(30),
      );
    });

    test('clamps stepped values within [min, max]', () {
      expect(
        ArrowStepSlider.computeSteppedValue(
          value: 115,
          min: 12,
          max: 120,
          direction: 1,
          shiftPressed: true,
        ),
        equals(120),
      );
      expect(
        ArrowStepSlider.computeSteppedValue(
          value: 15,
          min: 12,
          max: 120,
          direction: -1,
          shiftPressed: true,
        ),
        equals(12),
      );
    });

    test('steps normalized 0..1 sliders by 0.01 and 0.10 with Shift', () {
      expect(
        ArrowStepSlider.computeSteppedValue(
          value: 0.50,
          min: 0.0,
          max: 1.0,
          direction: 1,
          shiftPressed: false,
        ),
        closeTo(0.51, 1e-9),
      );
      expect(
        ArrowStepSlider.computeSteppedValue(
          value: 0.50,
          min: 0.0,
          max: 1.0,
          direction: -1,
          shiftPressed: true,
        ),
        closeTo(0.40, 1e-9),
      );
    });
  });
}
