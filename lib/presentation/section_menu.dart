import 'package:flutter/material.dart';

import '../storage/local_settings.dart' show AppSection;

export '../storage/local_settings.dart' show AppSection;

String sectionName(AppSection section) => switch (section) {
  AppSection.tasks => 'Tasks',
  AppSection.food => 'Food',
  AppSection.media => 'Media',
};

IconData sectionIcon(AppSection section) => switch (section) {
  AppSection.tasks => Icons.check_circle_outline,
  AppSection.food => Icons.kitchen_outlined,
  AppSection.media => Icons.video_library_outlined,
};

/// Section navigation belongs to the current toolbar, beside its controls.
class SectionMenu extends StatelessWidget {
  const SectionMenu({
    super.key,
    required this.section,
    required this.compact,
    required this.onSelected,
  });

  final AppSection section;
  final bool compact;
  final ValueChanged<AppSection>? onSelected;

  @override
  Widget build(BuildContext context) {
    final name = sectionName(section);
    final theme = Theme.of(context);
    return PopupMenuButton<AppSection>(
      key: const ValueKey('section-menu'),
      enabled: onSelected != null,
      tooltip: 'Switch section (current: $name)',
      initialValue: section,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final option in AppSection.values)
          CheckedPopupMenuItem<AppSection>(
            key: ValueKey('module-${option.name}'),
            value: option,
            checked: option == section,
            child: Semantics(
              selected: option == section,
              child: Row(
                children: [
                  Icon(sectionIcon(option)),
                  const SizedBox(width: 12),
                  Text(sectionName(option)),
                ],
              ),
            ),
          ),
      ],
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  sectionIcon(section),
                  size: 24,
                  color: theme.colorScheme.primary,
                ),
                if (!compact) ...[
                  const SizedBox(width: 8),
                  Text(
                    name,
                    style: theme.textTheme.titleLarge!.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const Icon(Icons.arrow_drop_down, size: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
