import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../debug_log.dart';

const privacyPolicyUrl =
    'https://snapdragon-troodon-7ae.notion.site/Kenkou-Privacy-Policy-41a98f1c05db806894bdc71e20517a03';

Future<void> showPrivacyPolicy(BuildContext context) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final uri = Uri.tryParse(privacyPolicyUrl);
  final opened = uri != null &&
      await privacyPolicyOpened(
        () => launchUrl(uri, mode: LaunchMode.inAppBrowserView),
        iOS: defaultTargetPlatform == TargetPlatform.iOS,
      );
  if (opened) return;
  messenger?.showSnackBar(const SnackBar(
    content: Text('隱私權政策現在打不開，請連上網路再試一次', style: TextStyle(fontSize: 18)),
  ));
}

@visibleForTesting
Future<bool> privacyPolicyOpened(
  Future<bool> Function() launch, {
  required bool iOS,
}) async {
  try {
    return await launch() || iOS;
  } on PlatformException catch (e) {
    debugLog('PRIVACY', '開隱私權政策:${e.code} ${e.message}');
    return iOS && e.code == 'Error';
  } catch (e) {
    debugLog('PRIVACY', '開不了隱私權政策:$e');
    return false;
  }
}
