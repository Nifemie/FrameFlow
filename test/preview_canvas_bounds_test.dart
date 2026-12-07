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
        scaleX: 0.6,
        scaleY: 0.6,
        positionX: 0.1,
        positionY: -0.1,
        rotation: 0.0,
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
    final topLeft = clipBox.localToGlobal(Offset.zero);
    final bottomRight = clipBox.localToGlobal(Offset(clipBox.size.width, clipBox.size.height));
    final clipRect = Rect.fromPoints(topLeft, bottomRight);

    final gizmoFinder = find.byType(TransformGizmo);
    expect(gizmoFinder, findsOneWidget);
    final gizmoBox = tester.renderObject<RenderBox>(gizmoFinder);
    final gTopLeft = gizmoBox.localToGlobal(const Offset(36, 36));
    final gBottomRight = gizmoBox.localToGlobal(
      Offset(gizmoBox.size.width - 36, gizmoBox.size.height - 36),
    );
    final gizmoRect = Rect.fromPoints(gTopLeft, gBottomRight);

    expect(clipRect.left, closeTo(gizmoRect.left, 2.0));
    expect(clipRect.top, closeTo(gizmoRect.top, 2.0));
    expect(clipRect.width, closeTo(gizmoRect.width, 2.0));
    expect(clipRect.height, closeTo(gizmoRect.height, 2.0));
  });
}
