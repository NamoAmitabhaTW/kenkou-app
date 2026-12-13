import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'core/media/album_queue.dart';
import 'core/media/temporary_images.dart';
import 'core/storage/backup_exclusion.dart';
import 'features/kenkou/data/certificate_file.dart';
import 'firebase_options.dart';

const _appCheckDebugToken =
    kDebugMode ? String.fromEnvironment('APP_CHECK_DEBUG_TOKEN') : '';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final debugToken = _appCheckDebugToken.isEmpty ? null : _appCheckDebugToken;
  if (kDebugMode && debugToken == null) {
    debugPrint('[APP_CHECK] 沒有帶 debug token:AI 活動會被 Cloud Functions 擋下。'
        '請用 flutter run --dart-define-from-file=dart_defines.json');
  }
  await FirebaseAppCheck.instance.activate(
    providerApple: kDebugMode
        ? AppleDebugProvider(debugToken: debugToken)
        : const AppleAppAttestProvider(),
    providerAndroid: kDebugMode
        ? AndroidDebugProvider(debugToken: debugToken)
        : const AndroidPlayIntegrityProvider(),
  );
  await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(true);
  runApp(const FutureModeApp());
  unawaited(BackupExclusion.apply());
  unawaited(sweepTemporaryImages(extraFileNames: [kCertificateFilePattern]));
  unawaited(AlbumQueue.shared.start());
  AppLifecycleListener(onResume: () => unawaited(AlbumQueue.shared.drain()));
}
