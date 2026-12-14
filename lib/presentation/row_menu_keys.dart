import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The keys that open a row's menu from the keyboard: Context Menu and
/// Shift+F10 (design/product-behavior.md "Direct and bulk editing"). Task
/// rows and Media rows share this so both answer the same keys.
bool isRowMenuKey(KeyEvent event) =>
    event is KeyDownEvent &&
    (event.logicalKey == LogicalKeyboardKey.contextMenu ||
        (event.logicalKey == LogicalKeyboardKey.f10 &&
            HardwareKeyboard.instance.isShiftPressed));

/// Opens [onMenu] with the row-menu keys while focus is on [child] or inside
/// it (a row's InkWell or ListTile). Adds no focus stop of its own. A null
/// [onMenu] leaves the keys to the rest of the tree.
class RowMenuKeys extends StatelessWidget {
  const RowMenuKeys({super.key, required this.onMenu, required this.child});
  final VoidCallback? onMenu;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: (_, event) {
      final menu = onMenu;
      if (menu == null || !isRowMenuKey(event)) return KeyEventResult.ignored;
      menu();
      return KeyEventResult.handled;
    },
    child: child,
  );
}
