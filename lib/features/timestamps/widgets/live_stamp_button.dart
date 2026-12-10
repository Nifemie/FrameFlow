import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/time_parser.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class LiveStampButton extends ConsumerWidget {
  const LiveStampButton({super.key});

  void stampCut(BuildContext context, WidgetRef ref) {
    final playheadMs = ref.read(playheadPositionProvider);
    final fileName = ref.read(projectProvider.notifier).stampCurrentCutPoint(playheadMs);

    if (fileName != null) {
      final timeFormatted = TimeParser.formatDetailed(playheadMs);
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1500),
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          content: ThemeGradientMask(role: 'button', child: Text(
            '✂️ Cut "$fileName" stamped at $timeFormatted',
            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold),
          )),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final btnColor = theme.buttonColor;
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: theme.gradientFor('button') == null ? btnColor : Colors.transparent,
        foregroundColor: theme.buttonForegroundColor,
        side: BorderSide(color: btnColor, width: 1.2),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ).copyWith(
        backgroundBuilder: theme.gradientFor('button') == null ? null : (context, states, child) => DecoratedBox(
          decoration: BoxDecoration(gradient: theme.gradientFor('button')!.toGradient()),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      onPressed: () => stampCut(context, ref),
      icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.bookmark_add, size: 14)),
      label: ThemeGradientMask(role: 'buttonText', child: const Text(
        'Stamp Cut (M)',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
      )),
    );
  }
}
