import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/features/preview/widgets/preview_canvas.dart';
import 'package:frameflow/features/preview/widgets/transform_gizmo.dart';
import 'package:frameflow/models/asset_transform.dart';
import 'package:frameflow/models/image_item.dart';
import 'package:frameflow/models/project.dart';
import 'package:frameflow/providers/selection_provider.dart';
import 'package:frameflow/services/animation_library.dart';

void main() {
  testWidgets('PreviewCanvas ClipRect bounds match TransformGizmo exactly', (tester) async {
    final anim = AnimationLibrary.findById('zoomIn')!.toAssetAnimation(
      durationMs: 800,
      direction: 'left',
    );
    final item = ImageItem(
      id: 'img1',
      filePath: 'missing_test.png',
      displayName: 'missing_test.png',
      orderIndex: 0,
      durationMs: 3000,
      transform: const AssetTransform(
        scaleX: 0.49,
        scaleY: 0.49,
        positionX: 0.0,
        positionY: 0.0,
        rotation: -0.2094,
      ),
      animations: [anim],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          selectedImageIdProvider.overrideWith((ref) => 'img1'),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 450,
              child: PreviewCanvas(
                activeLayers: [(image: item, isVisible: true)],
                aspectRatio: VideoAspectRatio.ratio16x9,
                hasMedia: true,
                playheadMs: 200,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final clipFinder = find.descendant(
      of: find.byType(PreviewCanvas),
      matching: find.byType(ClipRect),
    );
    expect(clipFinder, findsOneWidget);

    final clipBox = tester.renderObject<RenderBox>(clipFinder);
    final clipCenter = clipBox.localToGlobal(Offset(clipBox.size.width / 2, clipBox.size.height / 2));

    final gizmoFinder = find.byType(TransformGizmo);
    expect(gizmoFinder, findsOneWidget);
    final gizmoBox = tester.renderObject<RenderBox>(gizmoFinder);
    final gizmoCenter = gizmoBox.localToGlobal(Offset(gizmoBox.size.width / 2, gizmoBox.size.height / 2));

    expect(clipCenter.dx, closeTo(gizmoCenter.dx, 2.0));
    expect(clipCenter.dy, closeTo(gizmoCenter.dy, 2.0));
    expect(clipBox.size.width, closeTo(gizmoBox.size.width - 72.0, 2.0));
    expect(clipBox.size.height, closeTo(gizmoBox.size.height - 72.0, 2.0));
    // Verify rotation is actually applied to the ClipRect transform matrix.
    final cTopLeft = clipBox.localToGlobal(Offset.zero);
    final cTopRight = clipBox.localToGlobal(Offset(clipBox.size.width, 0));
    expect(cTopRight.dy, lessThan(cTopLeft.dy - 10.0));
  });
}
