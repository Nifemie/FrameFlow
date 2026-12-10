import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/theme_provider.dart';
import 'advanced_color_picker_dialog.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class IconColorsDialog extends ConsumerWidget {
  const IconColorsDialog({super.key});

  String _hex(Color c) => '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final notifier = ref.read(themeProvider.notifier);

    final groups = <String, List<StudioIconDef>>{};
    for (final def in StudioIconCatalog.all) {
      groups.putIfAbsent(def.group, () => []).add(def);
    }

    return AlertDialog(
      backgroundColor: Theme.of(context).cardColor,
      title: Row(
        children: [
          ThemeGradientMask(role: 'button', child: Icon(Icons.apps, size: 18, color: theme.buttonColor)),
          const SizedBox(width: 8),
          Expanded(
            child: ThemeGradientMask(role: 'text', child: Text('Customize Icon Colors', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: theme.textColor))),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        height: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final entry in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 6),
                  child: ThemeGradientMask(role: 'secondaryText', child: Text(
                    entry.key,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: theme.secondaryTextColor),
                  )),
                ),
                for (final def in entry.value)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: InkWell(
                      onTap: () {
                        final current = theme.iconColor(def.id, def.defaultColor);
                        showDialog<void>(
                          context: context,
                          builder: (_) => AdvancedColorPickerDialog(
                            title: 'Icon: ${def.label}',
                            initialColor: current,
                            initialGradient: theme.iconGradientFor(def.id),
                            onColorChanged: (c) => notifier.updateIconColor(def.id, c),
                            onGradientChanged: (g) => notifier.updateIconGradient(def.id, g),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Theme.of(context).dividerColor, width: 0.7),
                        ),
                        child: Row(
                          children: [
                            if (theme.readableIconGradientFor(def.id) case final gradient?)
                              ShaderMask(
                                blendMode: BlendMode.srcIn,
                                shaderCallback: gradient.createShader,
                                child: Icon(def.icon, size: 18, color: Colors.white),
                              )
                            else
                              Icon(def.icon, size: 18, color: theme.iconColor(def.id, def.defaultColor)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ThemeGradientMask(role: 'text', child: Text(def.label, style: TextStyle(fontSize: 12, color: theme.textColor))),
                            ),
                            ThemeGradientMask(role: 'secondaryText', child: Text(
                              _hex(theme.iconGradientFor(def.id)?.stops.first.color ?? theme.iconColor(def.id, def.defaultColor)),
                              style: TextStyle(fontFamily: 'Consolas', fontSize: 11, color: theme.secondaryTextColor),
                            )),
                            const SizedBox(width: 10),
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: theme.iconGradientFor(def.id) == null ? theme.iconColor(def.id, def.defaultColor) : null,
                                gradient: theme.iconGradientFor(def.id)?.toGradient(),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: Theme.of(context).dividerColor),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: notifier.resetIconColors,
          child: ThemeGradientMask(role: 'secondaryText', child: Text('Reset Icons', style: TextStyle(color: theme.secondaryTextColor))),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: theme.buttonColor, foregroundColor: theme.buttonForegroundColor),
          onPressed: () => Navigator.pop(context),
          child: ThemeGradientMask(role: 'text', child: const Text('Done')),
        ),
      ],
    );
  }
}
