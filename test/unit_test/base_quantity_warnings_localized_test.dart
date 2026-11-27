import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_l10n.dart';

// The three base-quantity warnings in the advanced-mode meal editor were
// English literals in a form that is otherwise fully translated, and the
// macro names inside one of them were English too. They now come from the
// ARBs, and a key that exists only in `intl_en.arb` falls back to English
// silently — which is exactly how they went unnoticed.

/// A string is translated when it differs from English and carries none of
/// the English words the original had.
void expectTranslated(String en, String other, List<String> forbidden) {
  expect(other, isNot(en), reason: 'still identical to the English text');
  for (final word in forbidden) {
    expect(
      other.toLowerCase(),
      isNot(contains(word)),
      reason: '"$word" is still English in: $other',
    );
  }
}

void main() {
  group('base-quantity warnings are translated', () {
    test('Russian', () {
      // qty is the base quantity the user typed, 100 g by default.
      expectTranslated(
        l10nEn.macroExceedsBaseQty('Углеводы', '100'),
        l10nRu.macroExceedsBaseQty('Углеводы', '100'),
        ['cannot exceed', 'base quantity'],
      );
      expectTranslated(
        l10nEn.totalMacrosExceedBaseQty('150.0', '100'),
        l10nRu.totalMacrosExceedBaseQty('150.0', '100'),
        ['exceed', 'base quantity'],
      );
      expectTranslated(
        l10nEn.kcalTooHighForBaseQty('100'),
        l10nRu.kcalTooHighForBaseQty('100'),
        ['seems too high'],
      );
    });

    test('German', () {
      expectTranslated(
        l10nEn.macroExceedsBaseQty('Kohlenhydrate', '100'),
        l10nDe.macroExceedsBaseQty('Kohlenhydrate', '100'),
        ['cannot exceed', 'base quantity'],
      );
      expectTranslated(
        l10nEn.totalMacrosExceedBaseQty('150.0', '100'),
        l10nDe.totalMacrosExceedBaseQty('150.0', '100'),
        ['exceed', 'base quantity'],
      );
      expectTranslated(
        l10nEn.kcalTooHighForBaseQty('100'),
        l10nDe.kcalTooHighForBaseQty('100'),
        ['seems too high'],
      );
    });

    test('Spanish', () {
      expectTranslated(
        l10nEn.macroExceedsBaseQty('Carbohidratos', '100'),
        l10nEs.macroExceedsBaseQty('Carbohidratos', '100'),
        ['cannot exceed'],
      );
      expectTranslated(
        l10nEn.totalMacrosExceedBaseQty('150.0', '100'),
        l10nEs.totalMacrosExceedBaseQty('150.0', '100'),
        ['exceed'],
      );
      expectTranslated(
        l10nEn.kcalTooHighForBaseQty('100'),
        l10nEs.kcalTooHighForBaseQty('100'),
        ['seems too high'],
      );
    });

    test('Chinese', () {
      expectTranslated(
        l10nEn.macroExceedsBaseQty('碳水化合物', '100'),
        l10nZh.macroExceedsBaseQty('碳水化合物', '100'),
        ['cannot exceed'],
      );
      expectTranslated(
        l10nEn.totalMacrosExceedBaseQty('150.0', '100'),
        l10nZh.totalMacrosExceedBaseQty('150.0', '100'),
        ['exceed'],
      );
      expectTranslated(
        l10nEn.kcalTooHighForBaseQty('100'),
        l10nZh.kcalTooHighForBaseQty('100'),
        ['seems too high'],
      );
    });
  });

  test('the quantity is still interpolated, not baked into the text', () {
    // A translation that hardcodes 100 g would read wrong at any other base.
    expect(l10nRu.macroExceedsBaseQty('Углеводы', '250'), contains('250'));
    expect(l10nRu.totalMacrosExceedBaseQty('150.0', '250'), contains('250'));
    expect(l10nRu.kcalTooHighForBaseQty('250'), contains('250'));
  });
}
