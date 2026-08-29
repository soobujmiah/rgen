import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/home_screen.dart';
import 'services/theme_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  runApp(const RgenApp());
}

class RgenApp extends StatefulWidget {
  const RgenApp({super.key});
  @override
  State<RgenApp> createState() => _RgenAppState();
}

class _RgenAppState extends State<RgenApp> {
  final themeService = ThemeService();

  @override
  void initState() {
    super.initState();
    themeService.addListener(() => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RGEN Pro',
      debugShowCheckedModeBanner: false,
      theme: themeService.lightTheme,
      darkTheme: themeService.darkTheme,
      themeMode: themeService.mode,
      home: const HomeScreen(),
    );
  }
}
