import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/property_copy_provider.dart';

class PropertyCopyPasteActions extends ConsumerWidget {
  final String kind;
  final String section;
  final bool hasChangedValues;
  final VoidCallback onCopy;
  final VoidCallback onPaste;

  const PropertyCopyPasteActions({
    super.key,
    required this.kind,
    required this.section,
    required this.hasChangedValues,
    required this.onCopy,
    required this.onPaste,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clipboard = ref.watch(propertyCopyProvider);
    final canPaste =
        clipboard != null &&
        clipboard.kind == kind &&
        clipboard.section == section &&
        clipboard.values.isNotEmpty;
    if (!hasChangedValues && !canPaste) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasChangedValues)
          IconButton(
            tooltip: 'Copy changed settings',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 26, height: 26),
            padding: EdgeInsets.zero,
            iconSize: 14,
            onPressed: onCopy,
            icon: const Icon(Icons.content_copy),
          ),
        if (canPaste)
          IconButton(
            tooltip: 'Paste copied settings',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 26, height: 26),
            padding: EdgeInsets.zero,
            iconSize: 14,
            onPressed: onPaste,
            icon: const Icon(Icons.content_paste),
          ),
      ],
    );
  }
}
