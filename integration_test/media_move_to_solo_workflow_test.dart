import 'package:integration_test/integration_test.dart';

import '../test/media_move_to_solo_test.dart' as solo;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerMediaMoveToSoloWorkflowTests();
}

// Dropping what two people share, and Move to Solo from rows and the page.
void registerMediaMoveToSoloWorkflowTests() =>
    solo.registerMediaMoveToSoloUiTests();
