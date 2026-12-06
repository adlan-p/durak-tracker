import 'dart:convert';

enum Suit { spades, hearts, diamonds, clubs }

extension SuitInfo on Suit {
  String get symbol => const ['♠', '♥', '♦', '♣'][index];
  String get title => const ['Пики', 'Червы', 'Бубны', 'Трефы'][index];
  bool get isRed => this == Suit.hearts || this == Suit.diamonds;
}

class PlayingCard {
  const PlayingCard(this.suit, this.rank);
  final Suit suit;
  final int rank; // 2..14 (11=В, 12=Д, 13=К, 14=Т)

  /// Уникальный id: масть * 20 + достоинство. Тот же формат использует Kotlin.
  int get id => suit.index * 20 + rank;

  String get rankLabel {
    switch (rank) {
      case 11:
        return 'В';
      case 12:
        return 'Д';
      case 13:
        return 'К';
      case 14:
        return 'Т';
      default:
        return '$rank';
    }
  }
}

/// Неизменяемое состояние партии. Формат JSON совпадает с Kotlin-версией.
class GameState {
  GameState({
    required this.deckSize,
    required this.trump,
    List<int> out = const [],
    List<int> history = const [],
    this.version = 0,
  })  : out = List.unmodifiable(out),
        history = List.unmodifiable(history);

  static const int maxHistory = 500;

  final int deckSize; // 24 | 36 | 52
  final int trump; // индекс Suit
  final List<int> out; // id вышедших карт
  final List<int> history; // стек действий для отмены (id карт)
  final int version;

  late final Set<int> outSet = out.toSet();

  Suit get trumpSuit => Suit.values[trump];
  int get minRank => deckSize == 24 ? 9 : (deckSize == 36 ? 6 : 2);

  String get deckLabel => deckSize == 36 ? '36 карт' : '$deckSize карты';

  bool isValidId(int id) =>
      id >= 0 && id ~/ 20 < 4 && id % 20 >= minRank && id % 20 <= 14;

  List<PlayingCard> cardsOf(Suit s) =>
      [for (var r = minRank; r <= 14; r++) PlayingCard(s, r)];

  int get outCount => out.length;
  int get remaining => deckSize - out.length;
  int get outTrumps => out.where((id) => id ~/ 20 == trump).length;
  int get trumpsRemaining => deckSize ~/ 4 - outTrumps;

  GameState toggle(int id) {
    if (!isValidId(id)) return this;
    final newOut =
        outSet.contains(id) ? out.where((e) => e != id).toList() : [...out, id];
    var hist = [...history, id];
    if (hist.length > maxHistory) hist = hist.sublist(hist.length - maxHistory);
    return GameState(
        deckSize: deckSize,
        trump: trump,
        out: newOut,
        history: hist,
        version: version + 1);
  }

  GameState undo() {
    if (history.isEmpty) return this;
    final last = history.last;
    final newOut = outSet.contains(last)
        ? out.where((e) => e != last).toList()
        : [...out, last];
    return GameState(
        deckSize: deckSize,
        trump: trump,
        out: newOut,
        history: history.sublist(0, history.length - 1),
        version: version + 1);
  }

  GameState reset() => GameState(
      deckSize: deckSize, trump: trump, version: version + 1);

  Map<String, dynamic> toJson() => {
        'deckSize': deckSize,
        'trump': trump,
        'out': out,
        'history': history,
        'version': version,
      };

  String encode() => jsonEncode(toJson());

  /// Возвращает null при повреждённых данных.
  static GameState? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return null;
      final deck = m['deckSize'];
      final trump = m['trump'];
      if (deck is! int || (deck != 24 && deck != 36 && deck != 52)) return null;
      if (trump is! int || trump < 0 || trump > 3) return null;
      final base = GameState(deckSize: deck, trump: trump);
      List<int>? readList(dynamic v) {
        if (v is! List) return null;
        final r = <int>[];
        for (final e in v) {
          if (e is! int || !base.isValidId(e)) return null;
          r.add(e);
        }
        return r;
      }

      final out = readList(m['out']);
      final hist = readList(m['history']);
      if (out == null || hist == null || out.toSet().length != out.length) {
        return null;
      }
      final v = m['version'];
      return GameState(
          deckSize: deck,
          trump: trump,
          out: out,
          history: hist,
          version: v is int ? v : 0);
    } catch (_) {
      return null;
    }
  }
}
