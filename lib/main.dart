import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/supabase_config.dart';
import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_snack_messenger.dart';
import 'features/auth/auth_gate.dart';
import 'providers/theme_provider.dart';
import 'services/caption_presets_library.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Container(
      color: const Color(0xFF141820),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: Text(
        details.exceptionAsString(),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white54, fontSize: 11),
      ),
    );
  };
  await CaptionPresetsLibrary.ensureCustomLoaded();
  try {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );
  } catch (e) {
    debugPrint('Supabase initialization error: $e');
  }
  try {
    MediaKit.ensureInitialized();
  } catch (e) {
    debugPrint('MediaKit native player initialization: $e');
  }
  PaintingBinding.instance.imageCache.maximumSizeBytes = 256 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 2000;
  runApp(
    const ProviderScope(
      child: FrameFlowApp(),
    ),
  );
}

class FrameFlowApp extends ConsumerWidget {
  const FrameFlowApp({super.key});

  /// Marks every element below [context] dirty so widgets that read
  /// [AppColors] directly (and never call `Theme.of`) repaint with the new
  /// theme. Keeps all widget state, unlike rebuilding with a new key.
  static void _rebuildAll(BuildContext context) {
    void visit(Element el) {
      el.markNeedsBuild();
      el.visitChildren(visit);
    }

    if (context is Element && context.mounted) context.visitChildren(visit);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<StudioThemeColors>(themeProvider, (_, next) {
      AppColors.apply(next);
      if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        SchedulerBinding.instance.addPostFrameCallback((_) => _rebuildAll(context));
      } else {
        _rebuildAll(context);
      }
    });
    final studioTheme = ref.watch(themeProvider);
    AppColors.apply(studioTheme);
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.fromStudioColors(studioTheme),
      // Every notification gets a cancel (X) icon, just like Save Now.
      builder: (context, child) => AppSnackMessenger(child: child ?? const SizedBox.shrink()),
      home: const AuthGate(),
    );
  }
}
