import 'package:flutter/material.dart';

import 'features/learning/pilot/pilot_view.dart';
import 'features/learning/widgets/learning_overview.dart';

/// Standalone Learning entry without authentication, services or account state.
void main() {
  runApp(
    MaterialApp(
      initialRoute: '/learning',
      theme: ThemeData(fontFamily: 'BeVietnamPro'),
      routes: {
        '/learning': (_) => pilotEnabled
            ? const LearningOverview(offlinePreview: true)
            : const Scaffold(body: Center(child: Text('Chế độ thử đang tắt.'))),
      },
    ),
  );
}
