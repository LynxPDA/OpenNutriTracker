import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/add_meal/util/food_emoji_resolver.dart';

void main() {
  group('resolveFoodEmoji — null / empty', () {
    test('null name → null', () {
      expect(resolveFoodEmoji(null), isNull);
    });

    test('empty name → null', () {
      expect(resolveFoodEmoji(''), isNull);
    });

    test('whitespace-only name → null', () {
      expect(resolveFoodEmoji('   '), isNull);
    });

    test('leading comma → null', () {
      // split(',').first is empty after trim.
      expect(resolveFoodEmoji(', whatever'), isNull);
    });
  });

  group('resolveFoodEmoji — direct lookup', () {
    test('single-word head matches', () {
      expect(resolveFoodEmoji('milk'), '🥛');
    });

    test('multi-word head matches', () {
      expect(resolveFoodEmoji('sweet potato'), '🍠');
    });

    test('case-insensitive', () {
      expect(resolveFoodEmoji('MILK'), '🥛');
      expect(resolveFoodEmoji('Olive Oil'), '🫒');
    });

    test('USDA comma-separated description: first token is the head', () {
      expect(
        resolveFoodEmoji('Milk, fluid, nonfat, calcium fortified (fat free or skim)'),
        '🥛',
      );
      expect(
        resolveFoodEmoji('Apples, raw, fuji, with skin'),
        '🍎',
      );
    });

    test('leading/trailing whitespace is trimmed', () {
      expect(resolveFoodEmoji('  apple  '), '🍎');
    });
  });

  group('resolveFoodEmoji — auto-generated variants', () {
    test('regular +s plural is generated from the singular', () {
      // 'eggs' / 'apples' aren't listed; auto-generated from 'egg' / 'apple'.
      expect(resolveFoodEmoji('eggs'), '🥚');
      expect(resolveFoodEmoji('apples'), '🍎');
    });

    test('multi-word noun also matches without internal spaces', () {
      // 'olive oil' is listed; 'oliveoil' and 'oliveoils' are auto-gen.
      expect(resolveFoodEmoji('olive oil'), '🫒');
      expect(resolveFoodEmoji('olive oils'), '🫒');
      expect(resolveFoodEmoji('oliveoil'), '🫒');
      expect(resolveFoodEmoji('oliveoils'), '🫒');
    });

    test('irregular plurals must be listed explicitly', () {
      // -ies, -oes, etc. don't reduce from the singular by +s, so they need
      // to be in the map verbatim. These regress if someone removes them.
      expect(resolveFoodEmoji('cherries'), '🍒');
      expect(resolveFoodEmoji('strawberries'), '🍓');
      expect(resolveFoodEmoji('potatoes'), '🥔');
      expect(resolveFoodEmoji('tomatoes'), '🍅');
    });
  });

  group('resolveFoodEmoji — no false positives', () {
    test('mushrooms use the neutral icon, not a fly agaric', () {
      expect(
        resolveFoodEmoji('Шампиньоны', tokens: ['Champignon mushrooms']),
        isNull,
      );
      expect(resolveFoodEmoji('fungi'), isNull);
    });

    test('mushrooms do not override the dish icon', () {
      expect(resolveFoodEmoji('Mushroom pizza'), '🍕');
      expect(resolveFoodEmoji('Mushroom soup'), '🍲');
      expect(resolveFoodEmoji('Truffle cheese'), '🧀');
      expect(resolveFoodEmoji('Mushroom nuggets'), isNull);
    });
    test('unknown noun returns null (no fallback fabrication)', () {
      // 'seaweed' is intentionally omitted — no good emoji.
      expect(resolveFoodEmoji('seaweed'), isNull);
    });

    test("'s'-ending non-plural that isn't in the map returns null", () {
      // 'bass' isn't listed (only 'sea bass' is). The resolver no longer
      // strips trailing 's' from the input, so 'bass' must not match
      // anything in the map — guards against future map additions that
      // might accidentally introduce a 'bas' key.
      expect(resolveFoodEmoji('bass'), isNull);
    });

    test('one-character input does not throw', () {
      expect(() => resolveFoodEmoji('s'), returnsNormally);
      expect(resolveFoodEmoji('s'), isNull);
    });
  });

  group('resolveFoodEmoji — anti-regressions', () {
    // Adjacent string literals in Dart get silently concatenated. A missing
    // comma between two list entries collapses them into a single garbled
    // string, breaking both. These spot-checks would have caught that.
    test('yoghurt (UK spelling) and ice cream both resolve', () {
      expect(resolveFoodEmoji('yoghurt'), '🍦');
      expect(resolveFoodEmoji('ice cream'), '🍦');
    });

    test('greens (explicit map entry, no singular) resolves', () {
      // 'greens' is listed verbatim — there's no singular 'green' in the
      // map. With the new approach the input isn't manipulated, so we'd
      // miss this if 'greens' got removed.
      expect(resolveFoodEmoji('greens'), '🥬');
    });
  });

  group('resolveFoodEmoji — localised and multi-word bundled rows', () {
    // #1401: the shipped table names each food in the active locale, so a
    // Russian UI asked this resolver about "Гречка" and got nothing back.
    // Every one of the 6,169 bundled rows fell to the fork icon. The caller
    // now passes the row's English name and its slug as extra tokens.

    test('the localised name alone matches nothing', () {
      expect(resolveFoodEmoji('Гречка'), isNull);
    });

    test('the English name passed as a token resolves the row', () {
      expect(
        resolveFoodEmoji('Гречка', tokens: ['Buckwheat']),
        '🌾',
      );
    });

    test('the slug alone resolves a row whose name is a locale away', () {
      expect(
        resolveFoodEmoji('Молоко', tokens: ['cow_milk']),
        '🥛',
      );
    });

    test('a multi-word name matches on its noun, not its first word', () {
      // "Boiled green buckwheat": "green" is in no noun list, "boiled" is
      // not either; the food noun is the last word and must win.
      expect(resolveFoodEmoji('Boiled green buckwheat'), '🌾');
    });

    test('a word has to be a known noun, not a prefix of one', () {
      // A branded name must not slip in on a prefix match.
      expect(resolveFoodEmoji('Buckwheaties'), isNull);
    });

    test('the visible name is tried before the tokens', () {
      // The user renamed the food; the rename wins over the shipped English
      // name, so the card follows what the row now says.
      expect(
        resolveFoodEmoji('apple', tokens: ['buckwheat']),
        '🍎',
      );
    });
  });
}
