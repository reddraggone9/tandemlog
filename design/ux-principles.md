# UX principles

The household's accumulated UI preferences as short rules. Every UX brief and independent
screenshot review checks against this list (see the UX pass in `AGENTS.md`).
Add a rule, with its date, whenever a household member corrects a UI; replace a rule instead of
contradicting it. Rules dated 9-30–10-24 come from earlier decisions made with Nibbler, the previous maintainer agent.

## Content
1. Less is more: every label, line and control earns its place; drop what says the same thing on every row (11-02).
2. Show the actual values and what changed (`Field: old → new`), not metadata about the change (11-02).
3. No internal IDs, UUIDs, action codes or storage jargon. Show an ID only when it's the only way to tell things apart, e.g. an unnamed device (11-02).
4. Don't show a line that is always the same or always unknown ("User not recorded") (11-02).
5. A heading states what's shared; rows don't repeat it. Group by relative day (Today, Yesterday, weekday + date) instead of a full date on every row. An expanded group's summary is its heading: parts don't repeat its action (`Oat milk`, not `Food added: Oat milk`), and it drops its own item-names line while the parts show (10-26, 11-02, 11-05).
6. Precision matches use: times to the second at most; show a UTC offset only when it differs from the device's current one (11-02).
7. Name things the way the person knows them: food name and brand, task title, device name (11-02).
8. Lines that don't apply disappear entirely instead of showing blanks or placeholders (10-28).
9. Defaults instead of setup questions; no permanent explanatory text or manual refresh buttons. Help is on demand, behind a ? next to the editor title (9-30–10-24).
10. Labels use the app's own field names (Start/Due, not "planned"/"deadline") (9-30–10-24).

## Layout
11. Consistent spacing: tight within a group, one even gap between groups; never a mix of padded single lines and packed lists (11-02).
12. A dialog's title is the thing itself, not a generic "Details"; don't repeat the title as the first line (11-02).
13. Rows of the same kind look alike: a special list reuses the regular row's line order and style (10-28).
14. Size to content; no large empty bands between content and buttons (10-27).
15. One control per job; no two adjacent pickers that do the same thing (10-27).
16. A single-line field stays one line at narrow widths and large text: ellipsize, never wrap a hint taller than a filled value (10-27).
17. Bound long content on rows (e.g. 3 change lines, then "+N more"); details show everything (11-02).
18. Dialogs use the space they have: a list dialog fills the window height (insets only) instead of a fixed box (11-03).
19. Nothing moves under the finger and nothing resizes a dialog: suggestions are overlays; entering selection adds no checkbox column or row shift; changing the selection while a side pane is open swaps its content in place without a closing flash (9-30–10-24, 10-28, 10-29).
20. Editor dialogs stay vertically centered, not pinned to the bottom of the window (10-27).
21. Layout follows window width, not device type; Tasks and Food share components and behave the same instead of drifting apart (9-30–10-24, 10-28).
22. Grouped changes can be expanded: one action that changed several things shows a readable summary that opens inline into ordinary rows, not a special dialog (11-03). The rows inside read as its contents (smaller text) and show they can be tapped; the expand chevron never splits the summary's words (11-05).

## Actions and discovery
23. Offer the next action the person will want from where they are: open the item, the store link, Undo (10-28, 11-02).
24. Hide an action or entry when it can't apply (deleted item, empty filter) instead of showing it disabled (10-28, 11-02).
25. Secondary states live where they belong (a filter entry with its count), not as banners above the list (10-28).
26. An indicator must be explained where it leads: a warning dot on a button needs a matching mark on the entry inside (10-28).
27. Selection, search and editing stay usable together; one mode shouldn't silently hide or clear another (10-28).
28. Links show readable labels: the store's name (`Walmart`), never the raw URL (11-03).
29. Plain status wording over internal terms: `Next due 2026-11-10`, not `Next occurrence kept` (11-03).
30. Validation: errors appear beside the field and Save becomes Review errors; a fresh form never starts red; quick capture and simple forms just disable the action (9-30–10-24).
31. Bulk actions feel like one action: one Undo reverses them (9-30–10-24).

## Startup and errors
32. Never show an error or onboarding screen before something has actually failed or nothing is set up; while the workspace opens, show the app name and a progress bar only (11-03).
33. Error screens lead with what happened and what to do, in plain words; technical details are collapsed, with Copy (11-03).
34. Startup never freezes the UI: the progress bar keeps moving (11-03).

## Evidence for review
35. Review captures: dark theme, real native build, cropped Before | After; label widget or synthetic captures as such (10-26).
36. Release notes: user-visible changes only, one change per bullet (10-27).

37. Suggestions live in the field they change: dimmed until accepted, with an in-field apply button; no separate offer line (request, 2026-11-13).
38. The app bar stays one row at phone width (down to 360 dp) and at 200% text; above a list sit the app bar and at most one full-width control, normally search (12-10, 12-12). Current method, revisable: a mode that doesn't fit the bar goes in its menu, and the search hint names the current view (12-12).
39. A menu shows which groups are one-of and which stack (12-12). Current method, revisable: radio marks (filled and empty) for a one-of choice, checkboxes for filters that stack; assistive tech hears radio or checkbox items, checked or not (12-12).
40. Long free text (notes) uses the full width; its date or label goes on a small line above, never in a side column that squeezes the text. Written formatting (Markdown) is shown formatted, links by their labels (12-12).
41. Dialogs: the title is the thing, on one line; a destructive or side action sits at the left edge, apart from Cancel/Save, and never wraps next to or over Cancel at large text. A choice between a few options shows every option in full (radio rows), never a value a dropdown cuts off (12-12, rc.3 review). Current method, revisable: shared `MediaDialogTitle`/`MediaDialogActions`/`MediaChoiceField` in the Media section.
42. One thing, one word: the same run, count or state reads the same on every screen and in the CLI (`I play, Dana watches`, the run's `3 of 7`); two different things get two different words (`Left out of Solo run` vs `Not counted in Starfall`) (12-12, rc.3 review).
43. One control, one look across sections: a reorder handle is `drag_indicator` (the six dots) in Tasks, checklists and Media alike (12-13). The same holds for Add, the search field and an empty list: Media's Add is the shared outlined button (its long press adds to the other queue), every search field has the same size, place and label style, and an empty list shows an icon, a bold line and a hint, as Tasks (request 12-18: "I prefer the former"). Current method, revisable: `toolbarAction`, `sectionSearchDecoration`/`sectionSearchPadding`, `SectionEmptyState`.
44. A menu offers only what applies to what is on screen: a filter with nothing to keep is left out unless it is checked, and a choice that doesn't apply to the chosen kind (Games vs Shows & movies) isn't offered (12-13).
45. Notes are one undated field per thing (a game, a list, one playthrough), not a journal of dated notes: dates belong on what happened (a playthrough), not on notes (request 12-13: "I was imagining more of a single, undated notes field"). Current method, revisable: one Markdown block, tap to edit, merged like task notes. Where two notes fields can be on one page, each says whose it is in its heading, its Add row and its editor, never a bare "Notes" (requests 2026-12-14: "that seems a little confusing", 2026-12-23: a field on both).
46. A row's menu opens where it was asked for (long press, right click, the row's menu keys) as a popover, in every section; never a bottom sheet that can be far from the row on a tall window (request 12-14). A row that opens no page and folds nothing, and an episode's wherever it stands, opens its menu on a plain tap, so nobody has to know a gesture, and what writes on it is a control of its own that can be seen, as a task's checkbox (request 12-22: "Hold for context menu and tap to mark watched on episodes feels a little odd"). Current method, revisable: `showMediaMenu` in Media, `showMenu` in Tasks and Food.
47. Buttons in one action row share one height and shape; the main one is filled, the rest outlined (request 12-14: "These buttons look a little wonky").
48. Actions fit what the thing is: a film or show is watched, not started (Watched, Watched S1E4, Just me / With …); words follow (Last watched, Earlier viewings) (request 12-14).
49. Every cut title can be read in full without opening an editor: rows stay one line, and the page a row opens shows the whole title wrapped when its app bar cuts it (request 12-18: "It's fine to cut them off to keep the views reasonable, but there should be a way to see the whole thing"). Current method, revisable: `MediaBarTitle` reports a cut, `MediaFullTitle` shows it in the header.
50. The section toolbar behaves the same in Tasks, Food and Media at the same width: the same controls, in the same places, changing at the same breakpoints (request 12-19: "The Tasks, Food, and Media toolbar should all behave the same at the same widths"). What one section adds (Tasks' count) fits in room every section reserves and never moves the controls. Current method, revisable: `TaskToolbar` budgets the heading as the widest section name plus `999 completed`; Add, Undo and Filter go icon-only below 600 px or when enlarged text leaves the labelled ones no room; the labelled ones stand one 8 px gap apart.
51. A field with several values shows them on one line joined with " · ", never commas (a value may hold one: "Lampwick Co., Ltd.") and never one per line ("The details page is already tall") (request 12-19). Prose that names people or things in a sentence keeps its commas. Current method, revisable: `joinValues` in `lib/domain/value_list.dart` everywhere a field's values are shown (Media header and Details, match choices, Add results, Slot, Activity store links, product values and tags).
52. A list's rows don't repeat the list's name in front of a real subtitle: decided row by row, a row drops the name only when a subtitle separator follows it (a colon, or a hyphen, en dash or em dash with spaces around it) and shows what follows; every other row keeps its full title, so a list mixes subtitles and full titles and no row is cut to a fragment like "2", "the Hedgehog" or "for Wii U" (requests 12-19: "That sounds like a good change", then "I don't think I like that" about those fragments). Ignoring case; a row that would be empty keeps its full title; the entry page shows the full title. An application of 5. Current method, revisable: `memberRowTitles` on the list page and its Hidden by filter page; a missing cover's letter is the shown title's.
53. One folding style: every row that folds others looks and behaves the same wherever it is, and what it holds is set off the same way (request 12-22: "That picture shows three different folding list styles. Is that intentional?"). Current method, revisable: `mediaFoldColor` and `MediaGroupRail` in Media lists.
54. Season and episode numbers have no leading zeros, everywhere: `S1E13`, never `S01E13` (request 12-22: "I think I prefer without, but either way that should probably be consistent everywhere, no?").
55. A recent date keeps its day, also across New Year (request 2027-01-01: "That would let me tell at a glance if I played something yesterday or three weeks ago"): a year replaces the day only when day and month alone could mean another year. Current method: `mediaShortDate`.
