import 'package:flutter/material.dart';
import 'app/app.dart';
import 'core/network/supabase_service.dart';
import 'core/di/service_locator.dart';
import 'features/notifications/services/study_reminder_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!await SupabaseService.init()) {
    runApp(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Text(
              'Không thể khởi động StudyDeck AI. Vui lòng mở lại ứng dụng.'),
        ),
      ),
    ));
    return;
  }
  await setupServiceLocator();
  StudyReminderService.instance.start();
  runApp(const StudyDeckApp());
}
