import 'package:integration_test/integration_test.dart';

import '../test/media_watching_test.dart' as watching;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerMediaWatchingWorkflowTests();
}

// Shows watched partway: In progress, the backlog, and back.
void registerMediaWatchingWorkflowTests() =>
    watching.registerMediaWatchingTests();
