import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unicode_emojis/unicode_emojis.dart';

import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/services/caption_presets_library.dart';
import 'package:frameflow/services/emoji_text_helper.dart';

void main() {
  group('EmojiTextHelper Tests', () {
    test('unicode_emojis library provides full Unicode emoji dataset', () {
      expect(UnicodeEmojis.allEmojis.length, greaterThan(1500));
    });

    test('splitTextSegments separates text and emoji clusters', () {
      final segs = EmojiTextHelper.splitTextSegments('Let us go 🚀🔥 now!');
      expect(segs.length, equals(4));
      expect(segs[0], equals((text: 'Let us go ', isEmoji: false)));
      expect(segs[1], equals((text: '🚀', isEmoji: true)));
      expect(segs[2], equals((text: '🔥', isEmoji: true)));
      expect(segs[3], equals((text: ' now!', isEmoji: false)));
    });

    test('resolveEmojiFontSize scales by sentence, action word, or custom size', () {
      expect(
        EmojiTextHelper.resolveEmojiFontSize(
          sentenceFontSize: 40,
          mode: EmojiScaleMode.withSentence,
          accentScale: 1.35,
          customEmojiScale: 1.8,
        ),
        equals(40),
      );
      expect(
        EmojiTextHelper.resolveEmojiFontSize(
          sentenceFontSize: 40,
          mode: EmojiScaleMode.withActionWord,
          accentScale: 1.35,
          customEmojiScale: 1.8,
        ),
        equals(54),
      );
      expect(
        EmojiTextHelper.resolveEmojiFontSize(
          sentenceFontSize: 40,
          mode: EmojiScaleMode.custom,
          accentScale: 1.35,
          customEmojiScale: 1.8,
        ),
        equals(72),
      );
    });

    test('suggestEmojiForWord and autoAddEmojisToText match contextual emojis', () {
      final fire = EmojiTextHelper.suggestEmojiForWord('fire');
      expect(fire, isNotNull);
      expect(EmojiTextHelper.containsEmoji(fire!), isTrue);

      final enriched = EmojiTextHelper.autoAddEmojisToText('This is pure fire');
      expect(EmojiTextHelper.containsEmoji(enriched), isTrue);
      expect(enriched.startsWith('This is pure fire '), isTrue);
    });

    test('CaptionPreset and TextOverlayItem round-trip emojiScaleMode and emojiScale', () {
      const preset = CaptionPreset(
        id: 'custom_emoji_1',
        name: 'Emoji Style',
        category: CaptionPresetsLibrary.customCategory,
        emojiScaleMode: EmojiScaleMode.custom,
        emojiScale: 1.65,
      );

      final parsed = CaptionPreset.fromJson(preset.toJson());
      expect(parsed.emojiScaleMode, equals(EmojiScaleMode.custom));
      expect(parsed.emojiScale, equals(1.65));

      final overlay = parsed.toTextOverlay(
        id: 'ov1',
        text: 'Big win 🏆',
        startMs: 0,
        durationMs: 1200,
      );
      final overlayRoundTrip = TextOverlayItem.fromJson(overlay.toJson());
      expect(overlayRoundTrip.emojiScaleMode, equals(EmojiScaleMode.custom));
      expect(overlayRoundTrip.emojiScale, equals(1.65));
      expect(overlayRoundTrip.textColor.toARGB32(), equals(Colors.white.toARGB32()));
    });
  });
}
