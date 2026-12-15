/// Deterministic sentence boundaries shared by offline timestamping and captions.
///
/// Rules: terminal punctuation (. ! ? …), including trailing quote/bracket
/// characters, ends a sentence; a full stop inside a decimal, known title,
/// initial, or e.g./i.e. abbreviation does not. Semicolons and commas do not
/// end sentences. Explicit line breaks are treated as author-provided breaks.
///
/// v31 abbreviation rule (user, 2026-12-15): a dotted abbreviation such as
/// U.S. only ends a sentence when the next word starts with a capital letter
/// ("...in the U.S. People eat fish" -> new sentence at People;
/// "...in the U.S. people eat fish" -> one sentence). A sentence after a full
/// stop always starts with a capital-letter word. Ordinary full stops always
/// end a sentence.
class SentenceSegmentationService {
  SentenceSegmentationService._();

  static const Set<String> _nonTerminalAbbreviations = {
    'mr',
    'mrs',
    'ms',
    'dr',
    'prof',
    'rev',
    'fr',
    'st',
    'sr',
    'jr',
    'gen',
    'rep',
    'sen',
    'gov',
    'lt',
    'col',
    'maj',
    'capt',
    'cmdr',
    'adm',
    'vs',
    'approx',
    'dept',
    'est',
    'inc',
    'ltd',
    'co',
    'fig',
  };

  static const String _closingCharacters = '"\'”’)]}»';

  static List<String> splitSentences(String input) {
    final text = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (text.trim().isEmpty) return const [];

    final sentences = <String>[];
    final current = StringBuffer();

    void flush() {
      final value = current.toString().trim().replaceAll(RegExp(r'\s+'), ' ');
      if (value.isNotEmpty) sentences.add(value);
      current.clear();
    }

    int i = 0;
    while (i < text.length) {
      final char = text[i];
      if (char == '\n') {
        flush();
        i++;
        while (i < text.length && text[i] == '\n') {
          i++;
        }
        continue;
      }

      current.write(char);
      if (_isTerminalPunctuation(char) && _canEndAt(text, i)) {
        var end = i + 1;
        while (end < text.length && _isTerminalPunctuation(text[end])) {
          current.write(text[end]);
          end++;
        }
        while (end < text.length && _closingCharacters.contains(text[end])) {
          current.write(text[end]);
          end++;
        }
        flush();
        i = end;
        while (i < text.length && _isWhitespace(text[i])) {
          i++;
        }
        continue;
      }
      i++;
    }
    flush();
    return sentences;
  }

  static List<String> spokenTokens(String sentence) {
    return sentence
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .split(RegExp(r'\s+'))
        .where(
          (token) =>
              token.trim().isNotEmpty &&
              token
                  .toLowerCase()
                  .replaceAll(RegExp(r'[^a-z0-9]'), '')
                  .isNotEmpty,
        )
        .toList();
  }

  static bool _isTerminalPunctuation(String char) =>
      char == '.' || char == '!' || char == '?' || char == '…';

  static bool _isWhitespace(String char) => RegExp(r'\s').hasMatch(char);

  static bool _canEndAt(String text, int index) {
    final char = text[index];
    if (char != '.') return true;

    // Decimal numbers (3.14) are never sentence boundaries.
    if (index > 0 &&
        index + 1 < text.length &&
        _isDigit(text[index - 1]) &&
        _isDigit(text[index + 1])) {
      return false;
    }

    final tokenStart = _tokenStart(text, index);
    final token = text.substring(tokenStart, index).toLowerCase();

    // Do not break inside e.g. or i.e.
    if ((token == 'e' || token == 'i') &&
        index + 2 < text.length &&
        text[index + 1].toLowerCase() == (token == 'e' ? 'g' : 'e') &&
        text[index + 2] == '.') {
      return false;
    }
    if (token == 'e.g' || token == 'i.e') return false;

    // Titles and conventional abbreviations are not sentence endings.
    final plainToken = token.replaceAll('.', '');
    if (_nonTerminalAbbreviations.contains(plainToken)) return false;

    // A one-letter initial (J. R. R. Tolkien) is not a sentence boundary
    // when another capitalized name/initial follows. A. followed by lowercase
    // text still ends a sentence normally.
    final initial = text.substring(tokenStart, index);
    if (initial.length == 1 && RegExp(r'[A-Z]').hasMatch(initial)) {
      final nextWord = RegExp(r'\S').firstMatch(text.substring(index + 1));
      if (nextWord != null) {
        final nextChar = text.substring(index + 1)[nextWord.start];
        final previousText = text.substring(0, tokenStart);
        final isDistrictOfColumbiaAbbreviation =
            initial == 'C' &&
            RegExp(r'\bD\s+$', caseSensitive: false).hasMatch(previousText);
        if (RegExp(r'[A-Z]').hasMatch(nextChar) &&
            !isDistrictOfColumbiaAbbreviation) {
          return false;
        }
      }
    }

    // Do not break within dotted initials/acronyms such as U.S.A.
    if (index + 1 < text.length &&
        RegExp(r'[A-Za-z]').hasMatch(text[index + 1])) {
      return false;
    }

    // v31 abbreviation rule: a dotted abbreviation's final full stop ends a
    // sentence only when the next word starts with a capital letter -
    // "...in the U.S. People eat fish" starts a new sentence at People, while
    // "...in the U.S. people eat fish" stays one sentence ("a sentence always
    // starts a word with a capital letter if there was a full stop in the
    // previous word"). Ordinary full stops always end a sentence.
    if (token.contains('.')) {
      final nextStart = _nextWordStart(text, index + 1);
      if (nextStart != null && RegExp(r'[a-z]').hasMatch(text[nextStart])) {
        return false;
      }
    }
    return true;
  }

  /// Index of the first letter/digit of the next word after [from], skipping
  /// whitespace and quote/bracket characters; null when nothing follows.
  static int? _nextWordStart(String text, int from) {
    final match = RegExp(r'[A-Za-z0-9]').firstMatch(text.substring(from));
    return match == null ? null : from + match.start;
  }

  static int _tokenStart(String text, int index) {
    var start = index - 1;
    while (start >= 0 && (RegExp(r'[A-Za-z.]').hasMatch(text[start]))) {
      start--;
    }
    return start + 1;
  }

  static bool _isDigit(String value) => RegExp(r'\d').hasMatch(value);
}
