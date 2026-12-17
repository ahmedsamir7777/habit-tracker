import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'updater.dart';

final _notifications = FlutterLocalNotificationsPlugin();

Future<void> _setupReminders() async {
  tzdata.initializeTimeZones();
  await _notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
  );
  final android = _notifications.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.requestNotificationsPermission();
  var when = tz.TZDateTime.now(tz.local);
  when = tz.TZDateTime(tz.local, when.year, when.month, when.day, 20);
  if (when.isBefore(tz.TZDateTime.now(tz.local))) {
    when = when.add(const Duration(days: 1));
  }
  await _notifications.zonedSchedule(
    id: 1,
    title: 'عاداتي اليومية',
    body: 'علّمت على عاداتك النهاردة؟ متكسرش السلسلة!',
    scheduledDate: when,
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails('habits', 'تذكيرات العادات',
          importance: Importance.high, priority: Priority.high),
    ),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    matchDateTimeComponents: DateTimeComponents.time,
  );
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _setupReminders();
  runApp(const HabitApp());
}

class HabitApp extends StatelessWidget {
  const HabitApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'عاداتي',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF7C4DFF),
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const HomeScreen(),
    );
  }
}

String _key(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class Habit {
  Habit(this.name, this.doneDays);
  final String name;
  final Set<String> doneDays;

  Map<String, dynamic> toJson() => {'name': name, 'done': doneDays.toList()};

  factory Habit.fromJson(Map<String, dynamic> j) => Habit(
        j['name'] as String,
        (j['done'] as List).cast<String>().toSet(),
      );

  int get streak {
    var count = 0;
    var day = DateTime.now();
    if (!doneDays.contains(_key(day))) {
      day = day.subtract(const Duration(days: 1));
    }
    while (doneDays.contains(_key(day))) {
      count++;
      day = day.subtract(const Duration(days: 1));
    }
    return count;
  }

  int get weekDone {
    var count = 0;
    for (var i = 0; i < 7; i++) {
      if (doneDays
          .contains(_key(DateTime.now().subtract(Duration(days: i))))) {
        count++;
      }
    }
    return count;
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Habit> _habits = [];

  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => runUpdateCheck(context));
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('habits');
    if (raw != null) {
      setState(() {
        _habits = (jsonDecode(raw) as List)
            .map((e) => Habit.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'habits', jsonEncode(_habits.map((h) => h.toJson()).toList()));
    final today = _key(DateTime.now());
    final done = _habits.where((h) => h.doneDays.contains(today)).length;
    await HomeWidget.saveWidgetData<String>(
        'summary', 'النهاردة: $done من ${_habits.length} عادات اتعملت');
    await HomeWidget.updateWidget(
        androidName: 'HabitWidgetProvider',
        qualifiedAndroidName: 'com.ahmed.habit_tracker.HabitWidgetProvider');
  }

  Future<void> _addHabit() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('عادة جديدة'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration:
              const InputDecoration(hintText: 'مثال: شرب مية، قراءة، رياضة'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('إضافة')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      setState(() => _habits.add(Habit(name, {})));
      await _save();
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = _key(DateTime.now());
    final doneToday =
        _habits.where((h) => h.doneDays.contains(today)).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('عاداتي اليومية'),
        actions: [
          IconButton(
            icon: const Icon(Icons.system_update),
            tooltip: 'فحص التحديثات (إصدار $appVersion)',
            onPressed: () => runUpdateCheck(context, manual: true),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addHabit,
        icon: const Icon(Icons.add),
        label: const Text('عادة جديدة'),
      ),
      body: _habits.isEmpty
          ? const Center(
              child: Text('لسه مفيش عادات.\nدوس «عادة جديدة» وابدأ أول عادة.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18)))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'النهاردة: $doneToday من ${_habits.length} عادات اتعملت',
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                for (final habit in _habits)
                  Card(
                    child: ListTile(
                      leading: Checkbox(
                        value: habit.doneDays.contains(today),
                        onChanged: (v) async {
                          setState(() {
                            if (v == true) {
                              habit.doneDays.add(today);
                            } else {
                              habit.doneDays.remove(today);
                            }
                          });
                          await _save();
                        },
                      ),
                      title:
                          Text(habit.name, style: const TextStyle(fontSize: 18)),
                      subtitle: Text(
                          'سلسلة: ${habit.streak} يوم · الأسبوع ده: ${habit.weekDone}/7'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'حذف العادة',
                        onPressed: () async {
                          setState(() => _habits.remove(habit));
                          await _save();
                        },
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Center(child: Text('إصدار $appVersion')),
              ],
            ),
    );
  }
}
Future<void> runUpdateCheck(BuildContext context, {bool manual = false}) async {
  final update = await checkForUpdate();
  if (!context.mounted) return;
  if (update == null) {
    if (manual) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أنت على أحدث إصدار ($appVersion)')),
      );
    }
    return;
  }
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('في تحديث جديد'),
      content: Text('إصدار ${update.version} متاح. تحدّث دلوقتي؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('بعدين')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حدّث')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final progress = ValueNotifier<double>(0);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      title: const Text('بينزّل التحديث'),
      content: ValueListenableBuilder<double>(
        valueListenable: progress,
        builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
          LinearProgressIndicator(value: v > 0 ? v : null),
          const SizedBox(height: 12),
          Text('${(v * 100).round()}%'),
        ]),
      ),
    ),
  );
  try {
    await downloadAndInstall(update, onProgress: (v) => progress.value = v);
  } catch (e) {
    if (!context.mounted) return;
    Navigator.pop(context);
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('التحديث ما كملش'),
        content: Text('حصلت مشكلة: $e'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('تمام')),
        ],
      ),
    );
    return;
  }
  if (context.mounted) Navigator.pop(context);
}
