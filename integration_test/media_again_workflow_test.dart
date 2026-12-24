import 'package:integration_test/integration_test.dart';

import '../test/media_again_test.dart' as again;

// A show watched again as its list counts it, and lists that start at the top.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  again.registerMediaAgainTests();
}
