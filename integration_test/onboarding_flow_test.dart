import 'package:integration_test/integration_test.dart';
import '../test/features/login_screen_test.dart' as flow;

// Run the same HTTP/Google/SharedPreferences fixtures on the actual Android
// Flutter engine. No production main, real OAuth or Supabase writes are used.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  flow.main();
}
