import 'package:integration_test/integration_test.dart';

import '../test/food_tags_ui_test.dart' as tags;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerFoodTagsWorkflowTests();
}

// Tags field, bulk Add/Remove tags, tag filter, Search and Rename tag.
void registerFoodTagsWorkflowTests() => tags.registerFoodTagsUiTests();
