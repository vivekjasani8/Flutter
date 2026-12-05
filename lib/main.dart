import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait only (also set in AndroidManifest.xml and Info.plist).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const BeadBloomApp());
}

/// Placeholder shell for Phase 0. Routing, theme and Firebase init arrive in
/// later phases (see docs/PLAN.md).
class BeadBloomApp extends StatelessWidget {
  const BeadBloomApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bead Bloom',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E9E6B)),
        scaffoldBackgroundColor: const Color(0xFFFFF6E4),
      ),
      home: const Scaffold(
        body: Center(
          child: Text(
            'Bead Bloom',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}
