# The bundled food table

The app ships an offline food table so that a first search returns something
before any network call, and so that common foods — buckwheat, kefir, borscht —
are findable by their Russian name rather than by whatever Open Food Facts
happens to hold for them.

- Data: `assets/data/bundled_foods.json` — 7425 rows, 2.6 MB raw.
- Generator: `tools/bundled_foods/`.
- Command: `just bundled_foods` to rebuild, `just check_bundled_foods` to check
  the committed file.

The output is **committed**. A build must never need the network, and a user's
offline search must not depend on a download that happened on the
maintainer's machine.

## What a row carries

```jsonc
{
  "id": "builtin:grechka",           // permanent; a logged intake keeps it
  "category": "grains",              // optional; written by a rebuild
  "unit": "g",
  "names": { "en": "...", "ru": "...", "de": "...", "es": "...", "zh": "..." },
  "translated": true,                // false when the name is Russian-only
  "kcal": 92, "protein": 3.4, "fat": 0.6, "carbs": 19.9,
  "fiber": 2.7, "sugars": 0.9, "saturatedFat": 0.1, "sodium": 4,
  "calcium": 18, "iron": 1.3, "vitaminC": 0        // the rest of the panel
}
```

All values are per 100 g. `kcal`, `protein`, `fat` and `carbs` are required
because a food without them cannot be logged; every other field is optional,
because a missing number is honest and a wrong one is not.

### Two kinds of row

**Translated rows** (`"translated": true`) carry all five locales. These are
generic foods — "Гречка", "Кефир", "Борщ" — and a rebuild produces them.

**Brand-only rows** (`"translated": false`) carry a Russian name and nothing
else. A German UI showing "Творожок Чудо" is correct: the product is called
that, and inventing a German transliteration of a brand would be worse than
leaving it as it is written. `validate.dart` enforces the split — a row with
`translated: true` must have all five locales, and a row without it must have
`ru` alone.

Rows recovered from a catalogue rather than rebuilt carry no `category` and no
`translated` field at all. Nothing renders from the category — the card emoji
comes from the head noun of the name in `resolveFoodEmoji` — so a row without
it is complete.

## Where the rows come from

Two layers, because they answer two different questions.

**Curated seeds** — `tools/bundled_foods/seeds/*.tsv`, hand-written. This is
the layer that carries the judgement: nobody else can say that a search for
"гречка" means buckwheat, that a bowl of borscht is 300 g, or that "сырники"
should be one food and not four. A seed row supplies the id, the category, the
five names, the aliases and the serving weight.

**Catalogue rows** — built from a public reference table of food composition,
crawled once and committed. Every row in it carries a full micronutrient panel
in the units the app displays, which is what makes the diary's nutrient section
show more than macros for a food nobody has scanned a barcode for.

### What is deliberately absent

- **No photos and no descriptions.** The table answers a search; a picture is
  another 4 MB in the APK and a caption is text nobody reads in a food log.
- **No source names, URLs or attribution inside the data.** The rows are
  numbers and names.
- **No additives or supplements.** A food, not a product label.

## The rules a row must satisfy

`tools/bundled_foods/checks.dart` holds them, and `validate.dart` and the
dataset test apply the same functions rather than copies of the arithmetic.

- **Atwater must hold**: `4·protein + 9·fat + 4·netCarbs + 2·fibre +
  7·alcohol` within 30 %, or 20 kcal, of the stated energy.
- **A row may be read two ways, and must pass at least one.** A catalogue that
  reports carbohydrate as a total has fibre inside it, so fibre is subtracted
  before being charged 4 kcal/g and added back at 2. A catalogue that reports
  only what the body absorbs has fibre beside the carbohydrate, so the plain
  sum is right. The two readings differ only by how fibre's 2 kcal/g is
  charged, and a row that satisfies neither is a row whose numbers contradict
  each other.
- **Alcohol is charged at 7 kcal/g.** Without that term a vodka reads 235 kcal
  and 0.4 g of carbohydrate, and every wine and spirit in the table fails the
  energy check for a reason that has nothing to do with a wrong number.
- **Macros must fit inside 100 g** — `protein + fat + carbs ≤ 101`.
- **No duplicate name in the same language**, after folding `ё → е`, case and
  punctuation.
- **Every id is a permanent ASCII slug** under 80 characters, and `builtin:`
  prefixed. A logged intake stores it.

### Why the Atwater rule counts fibre at 2 kcal/g

The obvious formula, `4P + 9F + 4C`, rejects a large share of any real
catalogue: a cabbage at 25 kcal/100 g implies 29. That is not an error in the
cabbage; it is the formula double-charging fibre, which a source that reports
carbohydrate "by difference" has already counted inside it. Subtracting fibre
first and charging it 2 kcal/g brings the rejection rate down to the handful of
rows that deserve it — dried spices and cocoa, where the carbohydrate is mostly
fibre and ash.

## Rebuilding

1. Collect the source table into `tools/bundled_foods/.cache/`. The cache is
   gitignored: it is a build input, not a shipped artefact.
2. `just bundled_foods` — it merges, validates and writes the asset, and names
   the row at fault if the numbers do not hold together.
3. `just test` — the dataset test reads the committed file.

A row is dropped, never patched, when its own numbers contradict each other:
a source that states 105 kcal for a fish whose macros imply 143 is wrong about
one of them, and picking which one would be a guess.

### Merging a new source into an existing table

A record whose name matches a shipped row **fills in the fields that row does
not have**, and never overwrites a value it already carries — those numbers are
what users have logged against. `fiber` is the exception: the validator
subtracts fibre from the stored carbohydrate, so adding fibre to a row whose
carbohydrate is already net would make it fail a check it passed before the
merge touched it.

A record with a new name becomes a whole row. Its carbohydrate is stored as a
total, with fibre added to the absorbed figure the source reports, so the app's
own subtraction lands on the source's number.
