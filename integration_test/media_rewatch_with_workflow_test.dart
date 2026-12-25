import 'package:integration_test/integration_test.dart';

import '../test/media_rewatch_with_test.dart' as planned;

// A viewing planned with someone, and the pages of its seasons.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  planned.registerMediaRewatchWithTests();
}
