# Bundled food seed format

One row per line, tab-separated, `#` starts a comment line. Everything here
is hand-written: this file is the layer that carries the value, because
nobody else can tell us that a Russian user searching "гречка" means
buckwheat.

Columns, in order:

| # | Column | Required | Notes |
|---|--------|----------|-------|
| 1 | `id` | yes | `snake_case`, unique, stable. Becomes `builtin:<id>`. Never rename one: a logged intake keeps the code. |
| 2 | `category` | yes | One of `grains`, `vegetables`, `fruit`, `dairy`, `meat`, `fish`, `eggs`, `legumes`, `nuts`, `oils`, `bakery`, `dishes`, `drinks`, `sweets`, `other`. Drives the card emoji. |
| 3 | `en` | yes | English name. Also the join key against USDA when `ndb` is set. |
| 4 | `ru` | yes | Russian name. |
| 5 | `de` | yes | German name. |
| 6 | `es` | yes | Spanish name. |
| 7 | `zh` | yes | Chinese name. |
| 8 | `kcal` | yes | Per 100 g. |
| 9 | `protein` | yes | Per 100 g, grams. |
| 10 | `fat` | yes | Per 100 g, grams. |
| 11 | `carbs` | yes | Per 100 g, grams. |
| 12 | `fiber` | no | Per 100 g; empty means unknown, written as `0`. |
| 13 | `sugars` | no | Per 100 g. |
| 14 | `satfat` | no | Per 100 g. |
| 15 | `sodium` | no | Per 100 g, **milligrams**. |
| 16 | `serving` | no | One serving in grams, e.g. `150`. Empty means no portion offered. |
| 17 | `aliases_ru` | no | `;`-separated extra search terms. |
| 18 | `aliases_en` | no | `;`-separated. |
| 19 | `ndb` | no | USDA NDB number. When set, `validate.dart` checks the row against USDA and warns on a large disagreement. |

Why so few required columns: a wrong number is worse than a missing one, so
micronutrients stay optional. `kcal`/`protein`/`fat`/`carbs` are required
because a food without them cannot be logged.

## Rules

- **No brands.** They belong in Open Food Facts, where they have barcodes.
  "Кола" is a dish; "Coca-Cola Zero" is a product.
- **No alcohol, no supplements.**
- **Atwater must hold**: `4*protein + 9*fat + 4*carbs` within 15 % of
  `kcal`. A row that fails is a typo, and `validate.dart` rejects it.
- Values are for the food **as eaten**: "Гречка варёная", not dry groats.
  The dry row exists separately because the numbers differ by 3×.
- Portion weights are what make "2 яйца" resolvable without a network call.
  Add one when the food is normally counted rather than weighed.
