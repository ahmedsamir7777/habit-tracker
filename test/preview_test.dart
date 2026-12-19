import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/main.dart';

Future<void> _loadFont(String family, String path) async {
  final bytes = await File(path).readAsBytes();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(Uint8List.fromList(bytes))));
  await loader.load();
}

void main() {
  testWidgets('habit detail preview', (tester) async {
    await tester.runAsync(() async {
      await _loadFont('NotoSansArabic',
          '/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf');
      await _loadFont('NotoSansArabicBold',
          '/usr/share/fonts/truetype/noto/NotoSansArabic-Bold.ttf');
      await _loadFont('MaterialIcons',
          '/home/hatch/workspace/android-dev/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
      await _loadFont(
          'NotoColorEmoji', '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf');
    });

    final today = dateOnly(DateTime.now());
    Set<String> done(List<int> daysAgo) => {
          for (final d in daysAgo)
            dayKey(today.subtract(Duration(days: d)))
        };
    final water = Habit(
      name: 'شرب الماء',
      description: 'حافظ على ترطيب جسمك طوال اليوم',
      emoji: '🥛',
      colorValue: 0xFF9BD189,
      category: 'الصحة ❤️',
      timesPerDay: 7,
      favorite: true,
      createdAt: dayKey(today.subtract(const Duration(days: 45))),
      doneDays: done([0, 1, 2, 3, 4, 6, 7, 8, 9, 11, 12, 13, 15, 16, 18, 20]),
      notes: {
        dayKey(today.subtract(const Duration(days: 1))):
            'شربت ٧ أكواب وكملت الهدف 💧',
        dayKey(today.subtract(const Duration(days: 4))):
            'نسيت الصبح وعوضت بالليل',
      },
    );
    final store = Store()
      ..habits = [
        water,
        Habit(
            name: 'قراءة ٢٠ صفحة',
            emoji: '📖',
            colorValue: 0xFF76C7C0,
            category: 'دراسة 📚',
            favorite: true,
            createdAt: dayKey(today.subtract(const Duration(days: 30))),
            doneDays: done([0, 1, 3, 5, 8])),
        Habit(
            name: 'ممارسة الرياضة',
            emoji: '🚴',
            colorValue: 0xFFF5B041,
            category: 'اللياقة 🔁',
            createdAt: dayKey(today.subtract(const Duration(days: 30))),
            doneDays: done([1, 4, 7])),
        Habit(
            name: 'تتبع المصروفات',
            emoji: '💰',
            colorValue: 0xFFBB8FCE,
            category: 'الشؤون المالية 📈',
            createdAt: dayKey(today.subtract(const Duration(days: 30))),
            doneDays: done([2, 3])),
      ];

    tester.view.physicalSize = const Size(412 * 2, 1700 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B0D10),
        fontFamily: 'NotoSansArabic',
        fontFamilyFallback: const ['NotoColorEmoji'],
        
        dividerColor: const Color(0xFF262C33),
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: HabitDetailScreen(habit: water, store: store),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await expectLater(find.byType(HabitDetailScreen),
        matchesGoldenFile('goldens/habit_detail_v2_4_0.png'));
  });
}
