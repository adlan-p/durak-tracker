// ignore_for_file: prefer_const_constructors
import 'package:durak_tracker/models/game_state.dart';
import 'package:flutter_test/flutter_test.dart';

GameState fresh(int deck, int trump) =>
    GameState(deckSize: deck, trump: trump);

void main() {
  test('36 и 52 карты: размеры и козыри для каждой масти', () {
    for (final deck in [24, 36, 52]) {
      for (var t = 0; t < 4; t++) {
        final s = fresh(deck, t);
        expect(Suit.values.expand(s.cardsOf).length, deck);
        expect(s.remaining, deck);
        expect(s.trumpsRemaining, deck ~/ 4);
      }
    }
    expect(fresh(24, 0).cardsOf(Suit.spades).first.rank, 9);
    expect(fresh(36, 0).cardsOf(Suit.spades).first.rank, 6);
    expect(fresh(52, 0).cardsOf(Suit.spades).first.rank, 2);
  });

  test('колода 24: шестёрки недопустимы, 24 карты разбираются из JSON', () {
    expect(fresh(24, 0).toggle(PlayingCard(Suit.hearts, 8).id).outCount, 0);
    final s = fresh(24, 1).toggle(PlayingCard(Suit.hearts, 9).id);
    expect(s.outCount, 1);
    expect(s.trumpsRemaining, 5);
    expect(GameState.tryParse(s.encode())!.deckSize, 24);
  });

  test('id карт уникальны', () {
    final s = fresh(52, 1);
    final ids = Suit.values.expand(s.cardsOf).map((c) => c.id).toSet();
    expect(ids.length, 52);
  });

  test('отметка и возврат карт, счётчики', () {
    var s = fresh(36, Suit.hearts.index);
    final heartAce = PlayingCard(Suit.hearts, 14).id;
    final spadeAce = PlayingCard(Suit.spades, 14).id;
    s = s.toggle(heartAce).toggle(spadeAce);
    expect(s.outCount, 2);
    expect(s.remaining, 34);
    expect(s.outTrumps, 1);
    expect(s.trumpsRemaining, 8);
    s = s.toggle(heartAce);
    expect(s.outCount, 1);
    expect(s.trumpsRemaining, 9);
  });

  test('недопустимая карта игнорируется (двойка в колоде 36)', () {
    final s = fresh(36, 0).toggle(PlayingCard(Suit.spades, 2).id);
    expect(s.outCount, 0);
  });

  test('несколько отмен подряд', () {
    var s = fresh(36, 0);
    final a = PlayingCard(Suit.clubs, 6).id;
    final b = PlayingCard(Suit.clubs, 7).id;
    final c = PlayingCard(Suit.spades, 9).id;
    s = s.toggle(a).toggle(b).toggle(c).toggle(a); // a вышла, вернулась
    expect(s.outSet, {b, c});
    s = s.undo(); // снова вышла a
    expect(s.outSet, {a, b, c});
    s = s.undo().undo();
    expect(s.outSet, {a});
    s = s.undo();
    expect(s.outCount, 0);
    expect(s.undo().outCount, 0);
  });

  test('сброс сохраняет колоду и козырь, чистит историю', () {
    var s = fresh(52, 3).toggle(PlayingCard(Suit.clubs, 2).id);
    s = s.reset();
    expect(s.outCount, 0);
    expect(s.history, isEmpty);
    expect(s.deckSize, 52);
    expect(s.trump, 3);
  });

  test('сериализация и повреждённые данные', () {
    final s = fresh(36, 2).toggle(PlayingCard(Suit.diamonds, 10).id);
    final r = GameState.tryParse(s.encode())!;
    expect(r.out, s.out);
    expect(r.history, s.history);
    expect(r.trump, 2);
    expect(GameState.tryParse('{мусор'), isNull);
    expect(GameState.tryParse(null), isNull);
    expect(GameState.tryParse('{"deckSize":40,"trump":0,"out":[],"history":[]}'),
        isNull);
    expect(GameState.tryParse('{"deckSize":36,"trump":0,"out":[2],"history":[]}'),
        isNull);
  });
}
