import 'package:flutter/material.dart';
import 'api.dart';
import 'screens/role_screen.dart';
import 'screens/parent_screen.dart';
import 'screens/child_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Api.init();
  runApp(const KinderSicherungApp());
}

class KinderSicherungApp extends StatelessWidget {
  const KinderSicherungApp({super.key});

  @override
  Widget build(BuildContext context) {
    final home = switch (Api.role) {
      'parent' when Api.token != null => const ParentScreen(),
      'child' when Api.token != null => const ChildScreen(),
      _ => const RoleScreen(),
    };
    return MaterialApp(
      title: 'KinderSicherung',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF2E7D6B), useMaterial3: true),
      darkTheme: ThemeData(
          colorSchemeSeed: const Color(0xFF2E7D6B), brightness: Brightness.dark, useMaterial3: true),
      home: home,
    );
  }
}
