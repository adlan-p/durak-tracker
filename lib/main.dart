import 'package:flutter/material.dart';

import 'data/game_repository.dart';
import 'state/game_controller.dart';
import 'ui/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = GameController(createRepository());
  await controller.init();
  runApp(DurakApp(controller: controller));
}

class DurakApp extends StatelessWidget {
  const DurakApp({super.key, required this.controller});
  final GameController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Дурак — Трекер карт',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32)),
      ),
      home: HomeScreen(controller: controller),
    );
  }
}
