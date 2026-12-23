import 'package:integration_test/integration_test.dart';

import '../test/media_slot_filter_test.dart' as slots;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerMediaSlotFilterWorkflowTests();
}

// The Slot filter, a goal's own line, the only platform.
void registerMediaSlotFilterWorkflowTests() =>
    slots.registerMediaSlotFilterTests();
