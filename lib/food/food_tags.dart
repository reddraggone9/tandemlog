/// Tags on foods (design/food-tags.md). A tag is a path written the way it is
/// typed and shown, `Snacks > Candy > Hard candy`; a food in a tag is also in
/// every tag above it. The app gives no tag a meaning of its own.
const foodTagSeparator = ' > ';
const maximumFoodTags = 50, maximumFoodTagLength = 200, maximumFoodTagDepth = 6;

const foodTagHint = 'For example Snacks > Candy.';

/// The tag [text] names: levels split at `>`, `->`, `→` or `›`, trimmed, with
/// single spaces. Null when a level is empty or the tag is out of bounds.
String? parseFoodTag(String text) {
  if (text.contains('\u0000')) return null;
  final levels = [
    for (final level in text.split(RegExp('->|[>→›]')))
      level.trim().replaceAll(RegExp(r'\s+'), ' '),
  ];
  if (levels.any((l) => l.isEmpty) || levels.length > maximumFoodTagDepth) {
    return null;
  }
  final tag = levels.join(foodTagSeparator);
  return tag.length > maximumFoodTagLength ? null : tag;
}

/// [tag] is written as [parseFoodTag] returns it. Plain ASCII, as nearly every
/// tag is, is read in one pass; every edit, open and sync checks each tag.
bool isFoodTag(String tag) {
  if (tag.isEmpty || tag.length > maximumFoodTagLength) return false;
  const space = 0x20, separator = 0x3e;
  var depth = 1, before = space, last = space;
  for (var i = 0; i < tag.length; i++) {
    final unit = tag.codeUnitAt(i);
    if (unit < space || unit > 0x7e) return parseFoodTag(tag) == tag;
    if (unit == separator) {
      // A level ends in one space, and the next begins after another.
      if (last != space || before == separator || i < 2) return false;
      if (++depth > maximumFoodTagDepth) return false;
    } else if (last == separator && unit != space) {
      return false;
    } else if (unit == space && last == space) {
      return false;
    }
    before = last;
    last = unit;
  }
  return last != space && last != separator;
}

/// What is being typed, spelled as a tag as far as it goes, for matching and
/// for the Add option.
String foodTagQuery(String text, Iterable<String> known) {
  final spaced = text
      .replaceAll(RegExp(r'\s*(?:->|[>→›])\s*'), foodTagSeparator)
      .trim();
  final tag = parseFoodTag(spaced);
  return tag == null ? spaced : spellFoodTag(tag, known);
}

String _key(String tag) => tag.toLowerCase();

/// Same tag, ignoring case.
bool sameFoodTag(String a, String b) => _key(a) == _key(b);

/// [tag] is [parent] or lies below it, ignoring case.
bool foodTagWithin(String tag, String parent) =>
    sameFoodTag(tag, parent) ||
    _key(tag).startsWith('${_key(parent)}$foodTagSeparator');

/// A valid stored list: parsed spelling, no repeats, within bounds.
bool isFoodTagList(Object? value) =>
    value is List &&
    value.length <= maximumFoodTags &&
    value.every((t) => t is String && isFoodTag(t)) &&
    value.map((t) => _key(t as String)).toSet().length == value.length;

int compareFoodTags(String a, String b) {
  final left = _key(a).split(foodTagSeparator),
      right = _key(b).split(foodTagSeparator);
  for (var i = 0; i < left.length && i < right.length; i++) {
    final level = left[i].compareTo(right[i]);
    if (level != 0) return level;
  }
  final depth = left.length.compareTo(right.length);
  return depth != 0 ? depth : a.compareTo(b);
}

/// [tags] sorted, without repeats and without a tag another one lies below:
/// Snacks > Candy already says Snacks.
List<String> tidyFoodTags(Iterable<String> tags) {
  final unique = <String, String>{};
  for (final tag in tags) {
    unique.putIfAbsent(_key(tag), () => tag);
  }
  return unique.values
      .where(
        (tag) => !unique.values.any(
          (other) => !sameFoodTag(other, tag) && foodTagWithin(other, tag),
        ),
      )
      .toList()
    ..sort(compareFoodTags);
}

/// Every tag [tags] names, the ones above them included, one spelling each.
List<String> foodTagsWithParents(Iterable<String> tags) {
  final all = <String, String>{};
  for (final tag in tags.toList()..sort(compareFoodTags)) {
    final levels = tag.split(foodTagSeparator);
    for (var depth = 1; depth <= levels.length; depth++) {
      final path = levels.take(depth).join(foodTagSeparator);
      all.putIfAbsent(_key(path), () => path);
    }
  }
  return all.values.toList()..sort(compareFoodTags);
}

/// [tag] with the levels that already exist in [known] spelled as there, so
/// typing `snacks > candy` joins `Snacks > Candy`. [known] includes parents.
String spellFoodTag(String tag, Iterable<String> known) {
  final spelled = {for (final k in known) _key(k): k};
  final levels = tag.split(foodTagSeparator);
  for (var depth = levels.length; depth > 0; depth--) {
    final path = levels.take(depth).join(foodTagSeparator);
    final existing = spelled[_key(path)];
    if (existing != null) {
      return [existing, ...levels.skip(depth)].join(foodTagSeparator);
    }
  }
  return tag;
}

/// The filter rule: any of the chosen tags within one top-level tag, and all
/// of the chosen top-level tags. Candy or Nuts; Snacks and Dairy-free.
bool matchesFoodTags(Iterable<String> tags, Iterable<String> chosen) {
  final groups = <String, List<String>>{};
  for (final tag in chosen) {
    (groups[_key(tag).split(foodTagSeparator).first] ??= []).add(tag);
  }
  return groups.values.every(
    (group) => group.any((c) => tags.any((t) => foodTagWithin(t, c))),
  );
}

/// [tags] after taking [remove] off (with everything below each) and adding
/// [add].
List<String> changeFoodTags(
  Iterable<String> tags, {
  Iterable<String> add = const [],
  Iterable<String> remove = const [],
}) => tidyFoodTags([
  ...tags.where((t) => !remove.any((r) => foodTagWithin(t, r))),
  ...add,
]);

/// [tags] with [from] and everything below it moved to [to], or taken off
/// when [to] is null.
List<String> renameFoodTag(Iterable<String> tags, String from, String? to) =>
    tidyFoodTags([
      for (final tag in tags)
        if (!foodTagWithin(tag, from))
          tag
        else if (to != null)
          [
            to,
            ...tag
                .split(foodTagSeparator)
                .skip(from.split(foodTagSeparator).length),
          ].join(foodTagSeparator),
    ]);
