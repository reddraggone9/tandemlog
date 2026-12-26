import 'package:integration_test/integration_test.dart';

import '../test/media_owned_addons_test.dart' as addons;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerMediaOwnedAddonsWorkflowTests();
}

// Owned add-ons: the game page's rows, ⋮ Add owned add-on, both dialogs.
void registerMediaOwnedAddonsWorkflowTests() =>
    addons.registerMediaOwnedAddonsUiTests();
