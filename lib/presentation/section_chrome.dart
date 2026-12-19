import 'package:flutter/material.dart';

// Pieces every section (Tasks, Food, Media) shares so that where they do the
// same job they look the same (rc.9, request 2026-12-18: "The search bar
// moves slightly and changes size"; "The empty list looks different between
// 'Tasks' and 'Food'. I prefer the former.").

/// Space around a section's search field (as Tasks' capture slot).
const sectionSearchPadding = EdgeInsets.fromLTRB(16, 8, 16, 8);

/// Where a section's list starts below its search field (Tasks' list
/// padding): an empty state sits at the same height in every section.
const sectionListTopInset = 8.0;

/// A section's search field decoration: the theme's outlined field at its
/// normal height, a label naming what is searched, and Clear when there is
/// text.
InputDecoration sectionSearchDecoration({
  required String label,
  Widget prefixIcon = const Icon(Icons.search),
  Widget? suffixIcon,
}) => InputDecoration(
  labelText: label,
  prefixIcon: prefixIcon,
  suffixIcon: suffixIcon,
);

/// An empty list: an icon, a bold line saying what is empty and, when it
/// helps, a line on what to do (the Tasks style).
class SectionEmptyState extends StatelessWidget {
  const SectionEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.hint,
    this.top = 0,
  });
  final IconData icon;
  final String title;
  final String? hint;

  /// Extra space above, for a list without Tasks' [sectionListTopInset].
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(16, 56 + top, 16, 56),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          ),
          if (hint != null) ...[
            const SizedBox(height: 8),
            Text(hint!, textAlign: TextAlign.center),
          ],
        ],
      ),
    ),
  );
}
