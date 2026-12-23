import 'package:integration_test/integration_test.dart';

import '../test/media_playthrough_notes_ui_test.dart' as notes;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerMediaPlaythroughNotesWorkflowTests();
}

// Notes on a playthrough beside the game's: rows, sections, both editors.
void registerMediaPlaythroughNotesWorkflowTests() =>
    notes.registerMediaPlaythroughNotesUiTests();
