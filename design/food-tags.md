# Tags on foods

Status: **in 2026.12.1-rc.17 (prerelease).** Request: "Arbitrary tags
for foods (e.g. Dairy-Free); make them capable of hierarchy (e.g. snacks -> candy
-> hard candy)", as "a small change to the food inventory" (2026-12-22).

## UX brief

The questions it answers: what dairy-free snack is there; what candy is there;
and does a food bought again still have its tags.

- **A tag belongs to the product**, like Brand and Keep at least, so every
  container has it, including ones a receipt import creates later.
- **A tag is a path**, typed and shown the same way: `Snacks > Candy > Hard candy`
  (`->` works too). A food in a tag is in every tag above it. The parent is
  implied: it isn't stored or shown a second time. Typing another letter case
  joins the existing spelling.
- **Editor (Add and Edit):** one Tags field after Container size, the control
  Tasks' tags use. Add shows the tags of the food the typed description names.
- **Several foods:** Add tags and Remove tags, as in Tasks; other tags stay.
  Tagging never merges foods, even two with the same description.
- **More filters:** Tags first; with none yet, a line says so and where to add
  one (request 2026-12-23: the filter couldn't be found). Within one top-level
  tag any choice matches (Candy or Nuts); different top-level tags must all match
  (Snacks and Dairy-free). Tasks' tags stay match-any: they have no levels.
- **Search** looks in tags too, so `candy` finds ginger chews.
- **Rename tag…** under a single chosen tag in More filters: renames or moves it
  with everything below it on every food, in stock or not; an existing name
  joins the two; Remove tag takes it off. One Undo each.
  A filter in use follows the rename and its Undo.
- **Nothing left:** a filter that matches no food says `No matching food` and that
  a filter is on. A new search or filter starts at the top of its results.
- **Next action:** open the food from the filtered list; Undo after a wrong tag.

Left out: tags on rows (density), a tag screen, colors and icons, and any meaning
of the app's own. A tag such as Dairy-free is a word someone typed. The app never
sets one, and shows no mark that would make it read as a checked statement about
allergens.

## Method

- `product.edit` **revision 3** is a product.edit whose values contain `tags`:
  a list of at most 50 paths, unique ignoring case, each at most 200 characters
  and 6 levels, levels joined by ` > `, with no empty level. A record without
  that key keeps its earlier revision. An install that predates tags stops with
  "Update the app; history was preserved" and writes nothing.
- The value is the food's whole list and merges like every product field: last
  writer wins. The editor, the bulk editor and the CLI send what to add and take
  off, applied to the list as it is at Save, so only two devices tagging the same
  food while apart can lose a change.
- Merging products keeps the tags of all of them.
- Code: `lib/food/food_tags.dart` (paths, matching, renaming);
  `planFoodProductChanges` (`addTags`/`removeTags`), `planFoodTags` and
  `planFoodTagRename`; `FoodStore.add(addTags:, removeTags:)`, `changeTags`,
  `renameTag`.
- Agent CLI: `tags` on products, `foodTags` in `context`; `--tag` on `food list`,
  `food search` and `products list`; `food add --tag`; `products set --tag/--untag`;
  `products tag FILE` for a reviewed list; `products rename-tag`.
- Performance: a tag edit is the same single-product edit as Keeps for. A rename
  writes one product edit per food with the tag. Filtering and Search look up each
  container's product in the catalog. The filter and the rename have
  [budgets](performance-gate.md#food-tags-prospective-coverage-2026-12-23); the
  rename has one of its own, because it edits every food with the tag.

## UX review (2026-12-23, independent, widget captures)

No scene failed. Applied: tag options have narrower sides and More filters is as
wide as the editor, so a three-level tag fits a phone; Rename tag says so in its
title and names the tags below it; Remove tag keeps the left edge at 200% text; the
field's hint shows a path until a tag has levels. Kept: More filters grows by a row
when Rename tag… applies, the Tags box is as tall as in Tasks, and the shared
picker marks a chosen tag with the theme's tick, which on Dairy-free is a selection
and not a claim. Not judged there: touch, on-screen keyboard and screen readers.
