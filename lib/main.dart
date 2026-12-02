import 'package:flutter/material.dart';

import 'ui/bench_page.dart';
import 'ui/theme.dart';

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Flutter Web 워커 성능 비교',
        debugShowCheckedModeBanner: false,
        theme: T.theme(),
        home: const BenchPage(),
      );
}
