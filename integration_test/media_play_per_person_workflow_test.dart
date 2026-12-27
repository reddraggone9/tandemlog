import 'package:integration_test/integration_test.dart';

import '../test/media_play_per_person_test.dart' as play;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerMediaPlayPerPersonWorkflowTests();
}

// Whose play it is: the game page and the list rows, on each person's side.
void registerMediaPlayPerPersonWorkflowTests() =>
    play.registerMediaPlayPerPersonUiTests();
