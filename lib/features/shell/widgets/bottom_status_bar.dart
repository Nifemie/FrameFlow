import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/time_parser.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../timeline/services/timeline_zoom_controller.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class BottomStatusBar extends ConsumerWidget {
  const BottomStatusBar({super.key});

  void _fitTimeline(BuildContext context, WidgetRef ref) {
    final totalDurationMs = ref.read(projectProvider).totalDurationMs;
    final screenWidth = MediaQuery.of(context).size.width;
    // Main layout timeline viewport width is roughly screenWidth - 64 (margins)
    final fitZoom = TimelineZoomController.calculateFitZoom(
      totalDurationMs: totalDurationMs,
      viewportWidth: screenWidth - 64,
    );
    ref.read(timelineZoomProvider.notifier).state = fitZoom;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.watch(projectProvider);
    final zoom = ref.watch(timelineZoomProvider);
    final zoomPercent = (zoom * 100).round();
    final theme = ref.watch(themeProvider);
    final timelineColor = theme.timelineColor;
    final zoomSliderColor = theme.iconColor('zoomSlider', theme.buttonColor);

    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: timelineColor,
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor, width: 1)),
      ),
      child: Row(
        children: [
          // Zoom out button
          IconButton(
            icon: theme.iconWithGradient('zoomOutIn', ThemeGradientMask(iconId: 'zoomOutIn', child: Icon(Icons.remove, size: 14, color: theme.iconColor('zoomOutIn', theme.secondaryTextColor)))),
            splashRadius: 14,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
            tooltip: 'Zoom Out (-)',
            onPressed: () {
              final newZ = (zoom - 0.25).clamp(TimelineZoomController.minZoom, TimelineZoomController.maxZoom);
              ref.read(timelineZoomProvider.notifier).state = newZ;
            },
          ),

          // Zoom Slider (0.2 to 5.0)
          SizedBox(
            width: 90,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                trackHeight: 2,
                activeTrackColor: zoomSliderColor,
                thumbColor: zoomSliderColor,
                inactiveTrackColor: theme.borderColor,
              ),
              child: ArrowStepSlider(
                value: zoom,
                min: TimelineZoomController.minZoom,
                max: TimelineZoomController.maxZoom,
                stepUnit: 0.1,
                onChanged: (val) => ref.read(timelineZoomProvider.notifier).state = val,
              ),
            ),
          ),

          // Zoom in button
          IconButton(
            icon: theme.iconWithGradient('zoomOutIn', ThemeGradientMask(iconId: 'zoomOutIn', child: Icon(Icons.add, size: 14, color: theme.iconColor('zoomOutIn', theme.secondaryTextColor)))),
            splashRadius: 14,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
            tooltip: 'Zoom In (+)',
            onPressed: () {
              final newZ = (zoom + 0.25).clamp(TimelineZoomController.minZoom, TimelineZoomController.maxZoom);
              ref.read(timelineZoomProvider.notifier).state = newZ;
            },
          ),

          const SizedBox(width: 4),
          // Percentage badge / Reset button
          InkWell(
            onTap: () => ref.read(timelineZoomProvider.notifier).state = 1.0,
            borderRadius: BorderRadius.circular(3),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: ThemeGradientMask(role: 'secondaryText', child: Text(
                '$zoomPercent%',
                style: TextStyle(fontSize: 10, fontFamily: 'Consolas', color: theme.secondaryTextColor),
              )),
            ),
          ),

          const SizedBox(width: 6),
          // Fit timeline button
          IconButton(
            icon: theme.iconWithGradient('zoomFit', ThemeGradientMask(iconId: 'zoomFit', child: Icon(Icons.fit_screen_rounded, size: 14, color: theme.iconColor('zoomFit', theme.secondaryTextColor)))),
            splashRadius: 14,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
            tooltip: 'Fit Timeline to Screen (Home)',
            onPressed: () => _fitTimeline(context, ref),
          ),

          const SizedBox(width: 16),
          ThemeGradientMask(role: 'border', child: VerticalDivider(width: 1, indent: 8, endIndent: 8, color: Theme.of(context).dividerColor)),
          const SizedBox(width: 16),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: theme.cardSurfaceColor,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: theme.borderColor),
            ),
            child: ThemeGradientMask(role: 'secondaryText', child: Text(
              'Total: ${TimeParser.formatStandard(project.totalDurationMs)}',
              style: TextStyle(fontSize: 10.5, fontFamily: 'Consolas', color: theme.secondaryTextColor),
            )),
          ),

          const Spacer(),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: theme.cardSurfaceColor,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: theme.borderColor),
            ),
            child: ThemeGradientMask(role: 'secondaryText', child: Text(
              '${project.resolution.label} • ${project.fps} FPS',
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: theme.secondaryTextColor),
            )),
          ),
        ],
      ),
    );
  }
}
