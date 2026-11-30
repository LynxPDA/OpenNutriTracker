# The bundled food table

The app ships an offline food table so that a first search returns something
before any network call, and so that common foods — buckwheat, kefir, borscht —
are findable by their Russian name rather than by whatever Open Food Facts
happens to hold for them.

- Data: `assets/data/bundled_foods.json` — 7090 rows, 2.9 MB raw.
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
  "kcal": 92, "protein": 3.4, "fat": 0.6, "carbs": 19.9
}
```

All values are per 100 g, and these four are the whole row: `kcal`, `protein`,
`fat` and `carbs`. There is no mineral or vitamin column, on purpose — see
"Four numbers, and no more" below.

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
crawled once and committed. They carry the same four numbers as a seed row and
nothing else.

### Four numbers, and no more

The table used to carry a nutrient panel — twenty-odd minerals and vitamins,
crawled from a source that publishes them. It no longer does, and the reason is
that the panel could not be vouched for. Four defect classes came out of
checking it against the macros and against another reference table:

- **Two conventions in one column.** Some rows reported carbohydrate as the
  total and some as what the body absorbs, so a row's own fibre could be added
  twice or not at all.
- **A unit that was wrong by a thousand.** One mineral arrived in micrograms
  while the reader expected milligrams.
- **Values a reference table contradicts by an order of magnitude.** A dried
  seaweed at 133 mg of iron per 100 g is 47 times what the USDA publishes for
  the same food.
- **Numbers that contradict each other inside one row** — sugar above
  carbohydrate, saturated fat above fat.

A macro figure that is wrong shows up as a wrong total on the Home ring, which
a user notices. A vitamin figure that is wrong shows up as nothing at all: it
fills a bar nobody can sanity-check against what they ate. Rather than ship a
panel with a handful of unverifiable columns, the app draws four numbers, and
the table carries what it draws.

The diary, the meal-detail card and the meal editor therefore report energy,
protein, fat and carbohydrate. `MealNutrimentsDBO` still declares the old
fields — a Hive field number is permanent — but nothing reads or writes them.

### What is deliberately absent

- **No photos and no descriptions.** The table answers a search; a picture is
  another 4 MB in the APK and a caption is text nobody reads in a food log.
- **No source names, URLs or attribution inside the data.** The rows are
  numbers and names.
- **No additives or supplements.** A food, not a product label.

## The rules a row must satisfy

`tools/bundled_foods/checks.dart` holds them, and `validate.dart` and the
dataset test apply the same functions rather than copies of the arithmetic.

- **Atwater must hold**: `4·protein + 9·fat + 4·carbs` within 30 %, or
  20 kcal, of the stated energy. This is the plain sum. It used to allow a
  second reading that charged fibre at 2 kcal/g and alcohol at 7, because the
  table carried both; with neither column in the file there is one reading
  left, and a row that fails it is a row whose numbers contradict each other.
- **No nutrient column.** `carbs` here means what the reference table calls
  digestible carbohydrate; a row that added its fibre into that number would
  fail Atwater and be dropped. The validator rejects an unexpected key
  outright, so a rebuild cannot quietly reintroduce a panel.
- **Macros must fit inside 100 g** — `protein + fat + carbs ≤ 101`.
- **No duplicate name in the same language**, after folding `ё → е`, case and
  punctuation.
- **Every id is a permanent ASCII slug** under 80 characters, and `builtin:`
  prefixed. A logged intake stores it.

### Why the plain Atwater sum is enough now

The old rule needed the fibre correction because the table carried a fibre
column, and the `4P + 9F + 4C` sum then rejected a large share of any real
catalogue: a cabbage at 25 kcal/100 g implies 29, because fibre that a source
already counted inside its carbohydrate was being charged 4 kcal/g instead of
2.

That correction was a workaround for a column this table no longer has. The
`carbs` a row stores is the digestible figure the source reports, so the plain
sum is the right one, and the catalogue was rebuilt to match: the rows that had
the fibre inside their carbohydrate were recalculated before the column was
removed. A rebuild reads `carbs` the same way.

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
