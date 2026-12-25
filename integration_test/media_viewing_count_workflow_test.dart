import 'package:integration_test/integration_test.dart';

import '../test/media_viewing_count_test.dart' as viewing;

// A show watched with someone, one of whom had seen part of it years before.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  viewing.registerMediaViewingCountTests();
}
