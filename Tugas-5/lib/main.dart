import 'dart:async';
import 'package:flutter/material.dart';

import 'app.dart';
import 'presentation/widgets/app_error_screen.dart';

void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    ErrorWidget.builder = (details) => AppErrorScreen(
          title: 'Tampilan mengalami kendala',
          message:
              'Bagian aplikasi ini gagal ditampilkan. Coba muat ulang aplikasi.',
          details: details.exceptionAsString(),
          onRetry: AppRecovery.retry,
          inline: true,
        );
    runApp(const RondaDigitalApp());
  }, (error, stack) {
    debugPrint('Unhandled error: $error\n$stack');
    AppRecovery.report(error, stack);
  });
}
