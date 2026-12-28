import 'errors.dart';

enum Bip85Network { mainnet, testnet }

enum Bip85Language {
  english(0),
  japanese(1),
  korean(2),
  spanish(3),
  simplifiedChinese(4),
  traditionalChinese(5),
  french(6),
  italian(7),
  czech(8),
  portuguese(9);

  final int bip85Code;

  const Bip85Language(this.bip85Code);

  String get separator => this == japanese ? '\u3000' : ' ';

  static Bip85Language fromBip85Code(int code) {
    for (final language in values) {
      if (language.bip85Code == code) return language;
    }
    throw const Bip85Exception(Bip85InvalidLanguageError());
  }
}

enum Bip85WordCount {
  words12(12, 16),
  words15(15, 20),
  words18(18, 24),
  words21(21, 28),
  words24(24, 32);

  final int words;
  final int entropyBytes;

  const Bip85WordCount(this.words, this.entropyBytes);

  static Bip85WordCount fromWords(int words) {
    for (final wordCount in values) {
      if (wordCount.words == words) return wordCount;
    }
    throw const Bip85Exception(Bip85InvalidWordCountError());
  }
}

enum Bip85GpgSubKey {
  encryption(0),
  authentication(1),
  signature(2);

  final int code;

  const Bip85GpgSubKey(this.code);

  static Bip85GpgSubKey fromCode(int code) {
    for (final subKey in values) {
      if (subKey.code == code) return subKey;
    }
    throw const Bip85Exception(Bip85InvalidGpgSubKeyError());
  }
}

final class Bip85Mnemonic {
  final List<String> words;
  final String sentence;
  final Bip85Language language;
  final Bip85WordCount wordCount;

  factory Bip85Mnemonic({
    required List<String> words,
    required Bip85Language language,
    required Bip85WordCount wordCount,
  }) {
    if (words.length != wordCount.words) {
      throw const Bip85Exception(Bip85InvalidWordCountError());
    }
    return Bip85Mnemonic._(List.unmodifiable(words), language, wordCount);
  }

  Bip85Mnemonic._(this.words, this.language, this.wordCount)
    : sentence = words.join(language.separator);

  @override
  String toString() =>
      'Bip85Mnemonic([redacted], language: ${language.name}, wordCount: ${wordCount.words})';

  @override
  bool operator ==(Object other) {
    if (other is! Bip85Mnemonic ||
        language != other.language ||
        wordCount != other.wordCount) {
      return false;
    }
    for (var i = 0; i < words.length; i++) {
      if (words[i] != other.words[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(language, wordCount, Object.hashAll(words));
}
