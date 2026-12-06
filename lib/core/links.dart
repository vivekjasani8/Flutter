import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// The game's web pages: `site/`, on Firebase Hosting in beadbloom-prod
/// (docs/FIREBASE_SETUP.md → 8).
abstract final class AppLinks {
  static final privacy = Uri.parse('https://beadbloom-prod.web.app/privacy');
}

/// Opens a web page; false if it couldn't. Tests record the pages instead.
typedef LinkOpener = Future<bool> Function(Uri page);

/// Opens [page] in a browser tab inside the app (Custom Tabs on Android,
/// Safari on iPhone), so the player comes straight back to the game.
Future<bool> openInBrowser(Uri page) async {
  try {
    return await launchUrl(page, mode: LaunchMode.inAppBrowserView);
  } on Object catch (e) {
    debugPrint('Could not open $page: $e');
    return false;
  }
}
