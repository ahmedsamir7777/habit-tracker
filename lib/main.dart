import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'updater.dart';

// ---------- Palette (Streqa iPhone look) ----------
const kBgDark = Color(0xFF0B0D10);
const kCardDark = Color(0xFF1A1E24);
const kCardDark2 = Color(0xFF22272F);
const kGreen = Color(0xFF9BD189);
const kSubDark = Color(0xFF9AA3AE);

const kMonthNames = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
];
const kDayNames = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const kDayLetters = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];

const kHabitColors = <Color>[
  Color(0xFF9BD189), Color(0xFFF1948A), Color(0xFFF5B041), Color(0xFF82C99B),
  Color(0xFF76C7C0), Color(0xFF85A8E8), Color(0xFFBB9AF7), Color(0xFF7ED957),
  Color(0xFFB5E048), Color(0xFFFFD93D), Color(0xFFFFB703), Color(0xFFFB8500),
  Color(0xFFFF6B6B), Color(0xFF8E9BFF), Color(0xFF6C8CFF), Color(0xFF4DA3FF),
  Color(0xFF22D3EE), Color(0xFF2DD4BF), Color(0xFF34D399), Color(0xFFA8B8C8),
  Color(0xFF8B5E5E), Color(0xFF3D5A80), Color(0xFFF472B6), Color(0xFFE879F9),
  Color(0xFFA78BFA), Color(0xFF9E9E9E),
];
const kEmojis = [
  '⭐', '💧', '🥛', '🏃', '💪', '🚴', '🏊', '🧘', '🛏️', '🍳', '🧹', '🏠',
  '🪴', '📚', '💰', '❤️', '🎨', '💼', '🌅', '🌙', '☀️', '🎯', '🔥', '✅',
  '🧠', '📝', '🎵', '🍎', '🚭', '🙏',
];
const kCategories = [
  'فن 🎨', 'الشؤون المالية 📈', 'اللياقة 🔁', 'الصحة ❤️', 'التغذية 🍽️',
  'اجتماعي 👥', 'دراسة 📚', 'عمل 💼', 'أخرى 🔷', 'صباح 🌅', 'يوم ☀️', 'مساء 🌙',
];

String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

// ---------- Model ----------
class Habit {
  Habit({
    required this.name,
    this.description = '',
    this.emoji = '⭐',
    this.colorValue = 0xFF9BD189,
    this.category = '',
    this.timesPerDay = 1,
    Set<String>? doneDays,
  }) : doneDays = doneDays ?? {};

  String name;
  String description;
  String emoji;
  int colorValue;
  String category;
  int timesPerDay;
  final Set<String> doneDays;

  Color get color => Color(colorValue);
  bool get doneToday => doneDays.contains(dayKey(DateTime.now()));

  Map<String, dynamic> toJson() => {
        'name': name,
        'description': description,
        'emoji': emoji,
        'color': colorValue,
        'category': category,
        'timesPerDay': timesPerDay,
        'done': doneDays.toList(),
      };

  // Backward compatible with v1 ({name, done}) so old data migrates in place.
  factory Habit.fromJson(Map<String, dynamic> j) => Habit(
        name: j['name'] as String? ?? 'عادة',
        description: j['description'] as String? ?? '',
        emoji: j['emoji'] as String? ?? '⭐',
        colorValue: (j['color'] as num?)?.toInt() ?? 0xFF9BD189,
        category: j['category'] as String? ?? '',
        timesPerDay: (j['timesPerDay'] as num?)?.toInt() ?? 1,
        doneDays: ((j['done'] as List?) ?? []).cast<String>().toSet(),
      );

  int get streak {
    var count = 0;
    var day = dateOnly(DateTime.now());
    if (!doneDays.contains(dayKey(day))) {
      day = day.subtract(const Duration(days: 1));
    }
    while (doneDays.contains(dayKey(day))) {
      count++;
      day = day.subtract(const Duration(days: 1));
    }
    return count;
  }

  int get bestStreak {
    if (doneDays.isEmpty) return 0;
    final days = doneDays.map(DateTime.parse).toList()..sort();
    var best = 1, run = 1;
    for (var i = 1; i < days.length; i++) {
      if (days[i].difference(days[i - 1]).inDays == 1) {
        run++;
        if (run > best) best = run;
      } else {
        run = 1;
      }
    }
    return best;
  }

  int get weekDone {
    var c = 0;
    for (var i = 0; i < 7; i++) {
      if (doneDays.contains(dayKey(DateTime.now().subtract(Duration(days: i))))) c++;
    }
    return c;
  }
}

class Settings {
  String themeMode = 'dark'; // dark | light | system
  int accentValue = 0xFF9BD189;
  int weekStart = 1; // 1=Mon .. 7=Sun
  bool highlightToday = true;
  bool celebration = true;
  bool sound = true;
  bool reminderOn = true;
  int reminderHour = 20;
  int reminderMinute = 0;
  bool weeklyReminder = false;

  Color get accent => Color(accentValue);
  ThemeMode get mode => themeMode == 'light'
      ? ThemeMode.light
      : themeMode == 'system'
          ? ThemeMode.system
          : ThemeMode.dark;

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode, 'accent': accentValue, 'weekStart': weekStart,
        'highlightToday': highlightToday, 'celebration': celebration,
        'sound': sound, 'reminderOn': reminderOn,
        'reminderHour': reminderHour, 'reminderMinute': reminderMinute,
        'weeklyReminder': weeklyReminder,
      };

  void load(Map<String, dynamic> j) {
    themeMode = j['themeMode'] as String? ?? themeMode;
    accentValue = (j['accent'] as num?)?.toInt() ?? accentValue;
    weekStart = (j['weekStart'] as num?)?.toInt() ?? weekStart;
    highlightToday = j['highlightToday'] as bool? ?? highlightToday;
    celebration = j['celebration'] as bool? ?? celebration;
    sound = j['sound'] as bool? ?? sound;
    reminderOn = j['reminderOn'] as bool? ?? reminderOn;
    reminderHour = (j['reminderHour'] as num?)?.toInt() ?? reminderHour;
    reminderMinute = (j['reminderMinute'] as num?)?.toInt() ?? reminderMinute;
    weeklyReminder = j['weeklyReminder'] as bool? ?? weeklyReminder;
  }
}

// ---------- Store ----------
class Store extends ChangeNotifier {
  List<Habit> habits = [];
  final Settings settings = Settings();
  bool loaded = false;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final rawSettings = prefs.getString('settings_v2');
    if (rawSettings != null) {
      settings.load(jsonDecode(rawSettings) as Map<String, dynamic>);
    }
    final raw = prefs.getString('habits');
    if (raw == null) {
      habits = [
        Habit(name: 'شرب الماء', description: 'حافظ على ترطيب جسمك طوال اليوم',
            emoji: '💧', colorValue: 0xFF76C7C0, category: 'الصحة ❤️'),
        Habit(name: 'تتبع المصروفات', description: 'سجّل ما أنفقته اليوم',
            emoji: '💰', colorValue: 0xFFF5B041, category: 'الشؤون المالية 📈'),
      ];
      await _persistHabits(prefs);
    } else {
      habits = (jsonDecode(raw) as List)
          .map((e) => Habit.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    loaded = true;
    notifyListeners();
    await syncWidget();
    await scheduleReminders(settings);
  }

  Future<void> _persistHabits(SharedPreferences prefs) =>
      prefs.setString('habits', jsonEncode(habits.map((h) => h.toJson()).toList()));

  Future<void> saveHabits() async {
    final prefs = await SharedPreferences.getInstance();
    await _persistHabits(prefs);
    notifyListeners();
    await syncWidget();
  }

  Future<void> saveSettings({bool reschedule = false}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('settings_v2', jsonEncode(settings.toJson()));
    notifyListeners();
    if (reschedule) await scheduleReminders(settings);
  }

  Future<void> syncWidget() async {
    final today = dayKey(DateTime.now());
    final done = habits.where((h) => h.doneDays.contains(today)).length;
    final lines = habits
        .take(4)
        .map((h) => '${h.doneToday ? '✅' : '⭕'} ${h.emoji} ${h.name}')
        .join('\n');
    await HomeWidget.saveWidgetData<String>(
        'summary', 'النهاردة: $done من ${habits.length}\n$lines');
    await HomeWidget.saveWidgetData<String>('summary_date', today);
    await HomeWidget.updateWidget(
        androidName: 'HabitWidgetProvider',
        qualifiedAndroidName: 'com.ahmed.habit_tracker.HabitWidgetProvider');
  }

  // Computed stats
  int get totalCompletions =>
      habits.fold(0, (s, h) => s + h.doneDays.length);
  int get bestStreak =>
      habits.fold(0, (m, h) => h.bestStreak > m ? h.bestStreak : m);
  int get currentBestStreak =>
      habits.fold(0, (m, h) => h.streak > m ? h.streak : m);
  int get perfectDays {
    if (habits.isEmpty) return 0;
    final all = <String>{};
    for (final h in habits) {
      all.addAll(h.doneDays);
    }
    return all.where((d) => habits.every((h) => h.doneDays.contains(d))).length;
  }

  int get distinctDays {
    final all = <String>{};
    for (final h in habits) {
      all.addAll(h.doneDays);
    }
    return all.length;
  }
}

// ---------- Notifications ----------
final _notifications = FlutterLocalNotificationsPlugin();
bool _notifReady = false;

Future<void> _initNotifications() async {
  if (_notifReady) return;
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Africa/Cairo'));
  await _notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
  );
  final android = _notifications.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.requestNotificationsPermission();
  _notifReady = true;
}

Future<void> scheduleReminders(Settings s) async {
  await _initNotifications();
  const details = NotificationDetails(
    android: AndroidNotificationDetails('habits', 'تذكيرات العادات',
        importance: Importance.high, priority: Priority.high),
  );
  await _notifications.cancel(id: 1);
  await _notifications.cancel(id: 2);
  if (s.reminderOn) {
    var when = tz.TZDateTime.now(tz.local);
    when = tz.TZDateTime(tz.local, when.year, when.month, when.day,
        s.reminderHour, s.reminderMinute);
    if (when.isBefore(tz.TZDateTime.now(tz.local))) {
      when = when.add(const Duration(days: 1));
    }
    await _notifications.zonedSchedule(
      id: 1,
      title: 'عاداتي',
      body: 'علّمت على عاداتك النهاردة؟ متكسرش السلسلة!',
      scheduledDate: when,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }
  if (s.weeklyReminder) {
    var when = tz.TZDateTime.now(tz.local);
    // Next Sunday 20:00
    var add = (DateTime.sunday - when.weekday) % 7;
    when = tz.TZDateTime(tz.local, when.year, when.month, when.day + add, 20);
    if (when.isBefore(tz.TZDateTime.now(tz.local))) {
      when = when.add(const Duration(days: 7));
    }
    await _notifications.zonedSchedule(
      id: 2,
      title: 'الملخص الأسبوعي',
      body: 'راجع كيف سار أسبوعك في عاداتك 📊',
      scheduledDate: when,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }
}

// ---------- App ----------
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HabitApp());
}

class HabitApp extends StatefulWidget {
  const HabitApp({super.key});
  @override
  State<HabitApp> createState() => _HabitAppState();
}

class _HabitAppState extends State<HabitApp> {
  final store = Store();

  @override
  void initState() {
    super.initState();
    store.load();
  }

  ThemeData _theme(Brightness b, Color accent) {
    final dark = b == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      scaffoldBackgroundColor: dark ? kBgDark : const Color(0xFFF4F6F4),
      colorScheme: ColorScheme.fromSeed(
          seedColor: accent, brightness: b, primary: accent),
      cardColor: dark ? kCardDark : Colors.white,
      dividerColor: dark ? const Color(0xFF262C34) : const Color(0xFFE3E7E3),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) => MaterialApp(
        title: 'عاداتي',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light, store.settings.accent),
        darkTheme: _theme(Brightness.dark, store.settings.accent),
        themeMode: store.settings.mode,
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: HomeShell(store: store),
      ),
    );
  }
}

// ---------- Shared UI helpers ----------
bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color cardBg(BuildContext c) => Theme.of(c).cardColor;
Color subText(BuildContext c) =>
    isDark(c) ? kSubDark : const Color(0xFF6B7280);

Widget sectionTitle(BuildContext c, String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(t,
          style: TextStyle(fontSize: 14, color: subText(c))),
    );

class Segmented extends StatelessWidget {
  const Segmented(
      {super.key, required this.labels, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: cardBg(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: i == index ? accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(labels[i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: i == index
                              ? const Color(0xFF14240F)
                              : subText(context))),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------- Habit card ----------
class HabitCard extends StatelessWidget {
  const HabitCard({
    super.key,
    required this.habit,
    required this.store,
    this.view = 0, // 0 grid, 1 week, 2 month
    this.preview = false,
    this.onEdit,
    this.onDelete,
  });
  final Habit habit;
  final Store store;
  final int view;
  final bool preview;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  Future<void> _toggle(BuildContext context, DateTime day) async {
    if (preview) return;
    final k = dayKey(day);
    final wasDone = habit.doneDays.contains(k);
    if (wasDone) {
      habit.doneDays.remove(k);
    } else {
      habit.doneDays.add(k);
    }
    await store.saveHabits();
    if (!wasDone && dayKey(day) == dayKey(DateTime.now())) {
      if (store.settings.sound) SystemSound.play(SystemSoundType.click);
      HapticFeedback.lightImpact();
      final allDone = store.habits.isNotEmpty &&
          store.habits.every((h) => h.doneToday);
      if (allDone && store.settings.celebration && context.mounted) {
        showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('🎉 يوم مكتمل!'),
            content: const Text('خلصت كل عاداتك النهاردة. كمل كده ومتكسرش السلسلة!'),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('عاااش')),
            ],
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = habit.color;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52, height: 52,
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: Text(habit.emoji, style: const TextStyle(fontSize: 26)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(habit.name,
                        style: const TextStyle(
                            fontSize: 19, fontWeight: FontWeight.bold)),
                    if (habit.description.isNotEmpty)
                      Text(habit.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: subText(context))),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 3),
                      decoration: BoxDecoration(
                        color: c.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                          habit.timesPerDay > 1
                              ? 'يومي · ${habit.timesPerDay} مرات'
                              : 'يومي',
                          style: TextStyle(
                              color: c, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
              if (!preview)
                IconButton(
                  icon: const Icon(Icons.more_horiz),
                  onPressed: () => _menu(context),
                ),
              GestureDetector(
                onTap: () => _toggle(context, DateTime.now()),
                child: Container(
                  width: 52, height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: habit.doneToday ? c : Colors.transparent,
                    border: Border.all(
                        color: habit.doneToday
                            ? c
                            : subText(context).withValues(alpha: 0.6),
                        width: 2),
                  ),
                  child: Icon(Icons.check,
                      color: habit.doneToday
                          ? const Color(0xFF14240F)
                          : subText(context)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (view == 0) _grid(context),
          if (view == 1) _week(context),
          if (view == 2) _month(context),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: habit.weekDone / 7,
              minHeight: 4,
              backgroundColor: Theme.of(context).dividerColor,
              color: c,
            ),
          ),
        ],
      ),
    );
  }

  void _menu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('تعديل العادة'),
            onTap: () {
              Navigator.pop(context);
              onEdit?.call();
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
            title: const Text('حذف العادة'),
            onTap: () {
              Navigator.pop(context);
              onDelete?.call();
            },
          ),
        ]),
      ),
    );
  }

  Widget _grid(BuildContext context) {
    final today = dateOnly(DateTime.now());
    const weeks = 14;
    // Start of current week (Monday), then go back.
    final thisMonday = today.subtract(Duration(days: today.weekday - 1));
    final start = thisMonday.subtract(const Duration(days: 7 * (weeks - 1)));
    final months = [
      kMonthNames[today.month - 1],
      kMonthNames[(today.month + 10) % 12],
      kMonthNames[(today.month + 9) % 12],
    ];
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (final m in months)
              Text(m, style: TextStyle(fontSize: 12, color: subText(context))),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var w = 0; w < weeks; w++)
                      Column(
                        children: [
                          for (var d = 0; d < 7; d++)
                            _cell(context, start.add(Duration(days: w * 7 + d))),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Column(
              children: [
                for (var d = 0; d < 7; d++)
                  SizedBox(
                    height: 15,
                    child: Text(kDayLetters[d],
                        style:
                            TextStyle(fontSize: 10, color: subText(context))),
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _cell(BuildContext context, DateTime day) {
    final today = dateOnly(DateTime.now());
    final done = habit.doneDays.contains(dayKey(day));
    final isToday = day == today;
    final future = day.isAfter(today);
    return GestureDetector(
      onTap: future ? null : () => _toggle(context, day),
      child: Container(
        width: 13, height: 13,
        margin: const EdgeInsets.only(bottom: 2),
        decoration: BoxDecoration(
          color: done
              ? habit.color
              : (isDark(context)
                  ? const Color(0xFF262C34)
                  : const Color(0xFFE3E7E3)),
          borderRadius: BorderRadius.circular(3),
          border: isToday && store.settings.highlightToday
              ? Border.all(color: habit.color, width: 1.6)
              : null,
        ),
      ),
    );
  }

  Widget _week(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final start = today.subtract(Duration(days: today.weekday - 1));
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 6; i >= 0; i--)
          Builder(builder: (context) {
            final day = start.add(Duration(days: i));
            final done = habit.doneDays.contains(dayKey(day));
            final future = day.isAfter(today);
            return Column(children: [
              Text(kDayLetters[i],
                  style: TextStyle(fontSize: 12, color: subText(context))),
              const SizedBox(height: 4),
              GestureDetector(
                onTap: future ? null : () => _toggle(context, day),
                child: Container(
                  width: 38, height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? habit.color : Colors.transparent,
                    border: Border.all(
                        color: day == today
                            ? habit.color
                            : subText(context).withValues(alpha: 0.5),
                        width: day == today ? 2 : 1),
                  ),
                  alignment: Alignment.center,
                  child: done
                      ? const Icon(Icons.check,
                          size: 18, color: Color(0xFF14240F))
                      : Text('${day.day}',
                          style: TextStyle(color: subText(context))),
                ),
              ),
            ]);
          }),
      ],
    );
  }

  Widget _month(BuildContext context) {
    final now = DateTime.now();
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${kMonthNames[now.month - 1]} ${now.year}',
            style: TextStyle(color: subText(context))),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6, runSpacing: 6,
          children: [
            for (var d = 1; d <= daysInMonth; d++)
              Builder(builder: (context) {
                final day = DateTime(now.year, now.month, d);
                final done = habit.doneDays.contains(dayKey(day));
                final future = day.isAfter(dateOnly(now));
                return GestureDetector(
                  onTap: future ? null : () => _toggle(context, day),
                  child: Container(
                    width: 34, height: 34,
                    decoration: BoxDecoration(
                      color: done
                          ? habit.color
                          : (isDark(context)
                              ? const Color(0xFF262C34)
                              : const Color(0xFFE3E7E3)),
                      borderRadius: BorderRadius.circular(8),
                      border: d == now.day && store.settings.highlightToday
                          ? Border.all(color: habit.color, width: 1.6)
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text('$d',
                        style: TextStyle(
                            fontSize: 12,
                            color: done
                                ? const Color(0xFF14240F)
                                : subText(context))),
                  ),
                );
              }),
          ],
        ),
      ],
    );
  }
}

// ---------- Shell ----------
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store});
  final Store store;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => runUpdateCheck(context));
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final accent = store.settings.accent;
    final pages = [
      TodayScreen(store: store),
      StatsScreen(store: store),
      JourneyScreen(store: store),
      SettingsScreen(store: store),
    ];
    final tabs = [
      (Icons.check_circle_outline, 'اليوم'),
      (Icons.bar_chart, 'الإحصاءات'),
      (Icons.emoji_events_outlined, 'الرحلة'),
      (Icons.settings_outlined, 'الإعدادات'),
    ];
    return Scaffold(
      body: SafeArea(
        child: store.loaded
            ? pages[_tab]
            : const Center(child: CircularProgressIndicator()),
      ),
      bottomNavigationBar: Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: cardBg(context),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _tab = i),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 22, vertical: 5),
                      decoration: BoxDecoration(
                        color: i == _tab ? accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Icon(tabs[i].$1,
                          color: i == _tab
                              ? const Color(0xFF14240F)
                              : subText(context)),
                    ),
                    const SizedBox(height: 2),
                    Text(tabs[i].$2,
                        style: TextStyle(
                            fontSize: 12,
                            color: i == _tab ? accent : subText(context))),
                  ]),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------- Today ----------
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.store});
  final Store store;
  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  int _view = 0;
  int _sort = 0; // 0 manual, 1 streak, 2 name
  String _query = '';
  bool _searching = false;

  Future<void> _addOrEdit([Habit? existing]) async {
    final result = await Navigator.push<Habit>(
      context,
      MaterialPageRoute(
          builder: (_) => AddHabitScreen(store: widget.store, existing: existing)),
    );
    if (result == null) return;
    if (existing == null) {
      widget.store.habits.add(result);
    } else {
      existing
        ..name = result.name
        ..description = result.description
        ..emoji = result.emoji
        ..colorValue = result.colorValue
        ..category = result.category
        ..timesPerDay = result.timesPerDay;
    }
    await widget.store.saveHabits();
  }

  Future<void> _delete(Habit h) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('حذف العادة؟'),
        content: Text('هتحذف «${h.name}» وكل سجلها. متأكد؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok == true) {
      widget.store.habits.remove(h);
      await widget.store.saveHabits();
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.store.settings.accent;
    var habits = widget.store.habits
        .where((h) => h.name.contains(_query))
        .toList();
    if (_sort == 1) habits.sort((a, b) => b.streak.compareTo(a.streak));
    if (_sort == 2) habits.sort((a, b) => a.name.compareTo(b.name));

    Widget iconBtn(IconData icon, VoidCallback onTap, {bool filled = false}) =>
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 48, height: 48,
            margin: const EdgeInsets.only(left: 8),
            decoration: BoxDecoration(
              color: filled ? accent : cardBg(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Icon(icon,
                color: filled ? const Color(0xFF14240F) : null),
          ),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(children: [
          const Expanded(
            child: Text('عاداتي',
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900)),
          ),
          iconBtn(Icons.search, () => setState(() => _searching = !_searching)),
          iconBtn(Icons.star_border, () {
            setState(() => _sort = (_sort + 1) % 3);
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(['الترتيب: اليدوي', 'الترتيب: الأطول سلسلة', 'الترتيب: الاسم'][_sort])));
          }),
          iconBtn(Icons.swap_vert, () {
            setState(() => _sort = (_sort + 1) % 3);
          }),
          iconBtn(Icons.add, () => _addOrEdit(), filled: true),
        ]),
        if (_searching) ...[
          const SizedBox(height: 12),
          TextField(
            autofocus: true,
            onChanged: (v) => setState(() => _query = v.trim()),
            decoration: InputDecoration(
              hintText: 'ابحث عن عادة…',
              filled: true,
              fillColor: cardBg(context),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Segmented(
          labels: const ['شبكة ▦', 'أسبوع ◎', 'شهر ☰'],
          index: _view,
          onChanged: (i) => setState(() => _view = i),
        ),
        const SizedBox(height: 16),
        if (habits.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 60),
            child: Column(children: [
              const Text('🌱', style: TextStyle(fontSize: 56)),
              const SizedBox(height: 12),
              Text('لسه مفيش عادات. دوس + وابدأ أول عادة.',
                  style: TextStyle(color: subText(context), fontSize: 16)),
            ]),
          ),
        for (final h in habits)
          HabitCard(
            habit: h,
            store: widget.store,
            view: _view,
            onEdit: () => _addOrEdit(h),
            onDelete: () => _delete(h),
          ),
      ],
    );
  }
}

// ---------- Add / edit habit ----------
class AddHabitScreen extends StatefulWidget {
  const AddHabitScreen({super.key, required this.store, this.existing});
  final Store store;
  final Habit? existing;
  @override
  State<AddHabitScreen> createState() => _AddHabitScreenState();
}

class _AddHabitScreenState extends State<AddHabitScreen> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _desc =
      TextEditingController(text: widget.existing?.description ?? '');
  late int _color = widget.existing?.colorValue ?? kHabitColors.first.toARGB32();
  late String _emoji = widget.existing?.emoji ?? '⭐';
  late String _category = widget.existing?.category ?? '';
  late int _times = widget.existing?.timesPerDay ?? 1;
  bool _reminder = false;

  Habit get _preview => Habit(
        name: _name.text.trim().isEmpty ? 'سقاية النباتات' : _name.text.trim(),
        description: _desc.text.trim(),
        emoji: _emoji,
        colorValue: _color,
        category: _category,
        timesPerDay: _times,
      );

  InputDecoration _field(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: cardBg(context),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(
                color: Theme.of(context).dividerColor)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(
                color: Theme.of(context).dividerColor)),
      );

  @override
  Widget build(BuildContext context) {
    final accent = widget.store.settings.accent;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Row(children: [
              IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context)),
              Expanded(
                child: Text(
                    widget.existing == null ? 'إضافة عادة' : 'تعديل عادة',
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.bold)),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: const Color(0xFF14240F)),
                onPressed: () {
                  if (_name.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('اكتب اسم العادة الأول')));
                    return;
                  }
                  Navigator.pop(context, _preview);
                },
                child: const Text('حفظ'),
              ),
            ]),
            sectionTitle(context, 'الاسم'),
            TextField(
                controller: _name,
                onChanged: (_) => setState(() {}),
                decoration: _field('سقاية النباتات')),
            sectionTitle(context, 'الوصف · اختياري'),
            TextField(
                controller: _desc,
                onChanged: (_) => setState(() {}),
                maxLines: 2,
                decoration: _field('لماذا يهمّك هذا؟')),
            sectionTitle(context, 'اللون'),
            Wrap(
              spacing: 14, runSpacing: 14,
              children: [
                for (final c in kHabitColors)
                  GestureDetector(
                    onTap: () => setState(() => _color = c.toARGB32()),
                    child: Container(
                      width: 46, height: 46,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: _color == c.toARGB32()
                            ? Border.all(color: c, width: 3)
                            : null,
                      ),
                      child: _color == c.toARGB32()
                          ? const Icon(Icons.check,
                              color: Color(0xFF14240F))
                          : null,
                    ),
                  ),
              ],
            ),
            sectionTitle(context, 'أيقونة'),
            Wrap(
              spacing: 10, runSpacing: 10,
              children: [
                for (final e in kEmojis)
                  GestureDetector(
                    onTap: () => setState(() => _emoji = e),
                    child: Container(
                      width: 56, height: 56,
                      decoration: BoxDecoration(
                        color: _emoji == e
                            ? Color(_color).withValues(alpha: 0.25)
                            : cardBg(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: _emoji == e
                                ? Color(_color)
                                : Theme.of(context).dividerColor),
                      ),
                      alignment: Alignment.center,
                      child: Text(e, style: const TextStyle(fontSize: 26)),
                    ),
                  ),
              ],
            ),
            sectionTitle(context, 'الفئات'),
            Wrap(
              spacing: 8, runSpacing: 8,
              children: [
                for (final cat in kCategories)
                  GestureDetector(
                    onTap: () => setState(
                        () => _category = _category == cat ? '' : cat),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: _category == cat
                            ? accent.withValues(alpha: 0.25)
                            : cardBg(context),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                            color: _category == cat
                                ? accent
                                : Theme.of(context).dividerColor),
                      ),
                      child: Text(cat),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(
                color: cardBg(context),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Column(children: [
                ListTile(
                  leading: const Text('🔁', style: TextStyle(fontSize: 22)),
                  title: const Text('كم مرة'),
                  subtitle: const Text('يومي'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Text('🎯', style: TextStyle(fontSize: 22)),
                  title: const Text('مرات في اليوم'),
                  subtitle: Text(_times == 1
                      ? 'مرة واحدة يوميًا'
                      : '$_times مرات يوميًا'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                        icon: const Icon(Icons.remove),
                        onPressed: () =>
                            setState(() => _times = _times > 1 ? _times - 1 : 1)),
                    Text('$_times',
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold)),
                    IconButton(
                        icon: const Icon(Icons.add),
                        onPressed: () => setState(() => _times++)),
                  ]),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Text('🔔', style: TextStyle(fontSize: 22)),
                  title: const Text('التذكيرات'),
                  subtitle: Text(_reminder
                      ? 'تذكير يومي الساعة ${widget.store.settings.reminderHour}:00'
                      : 'لا شيء'),
                  value: _reminder,
                  activeTrackColor: accent,
                  onChanged: (v) => setState(() => _reminder = v),
                ),
              ]),
            ),
            sectionTitle(context, 'معاينة'),
            HabitCard(habit: _preview, store: widget.store, preview: true),
          ],
        ),
      ),
    );
  }
}

// ---------- Stats ----------
class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final achievements = computeAchievements(store);
    final unlocked = achievements.where((a) => a.done).length;
    final cards = [
      ('🧵', '${store.habits.length}', 'العادات النشطة'),
      ('🎯', '${store.perfectDays}', 'أيام تحقيق الهدف'),
      ('✅', '$unlocked', 'الإنجازات'),
      ('🔥', '${store.bestStreak}', 'أفضل سلسلة'),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const Text('الإحصاءات',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900)),
        const SizedBox(height: 16),
        Row(
          children: [
            for (final c in cards)
              Expanded(
                child: Container(
                  margin: const EdgeInsets.only(left: 8),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: cardBg(context),
                    borderRadius: BorderRadius.circular(20),
                    border:
                        Border.all(color: Theme.of(context).dividerColor),
                  ),
                  child: Column(children: [
                    Text(c.$1, style: const TextStyle(fontSize: 24)),
                    const SizedBox(height: 4),
                    Text(c.$2,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                    Text(c.$3,
                        textAlign: TextAlign.center,
                        style:
                            TextStyle(fontSize: 11, color: subText(context))),
                  ]),
                ),
              ),
          ],
        ),
        sectionTitle(context, 'العادات'),
        for (final h in store.habits)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg(context),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Row(children: [
              Container(
                width: 52, height: 52,
                decoration: BoxDecoration(
                  color: h.color.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: Text(h.emoji, style: const TextStyle(fontSize: 26)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(h.name,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    if (h.description.isNotEmpty)
                      Text(h.description,
                          style: TextStyle(color: subText(context))),
                    Text(
                        '🔥 سلسلة ${h.streak} · الأسبوع ${h.weekDone}/7 · الكلي ${h.doneDays.length}',
                        style: TextStyle(color: subText(context))),
                  ],
                ),
              ),
              SizedBox(
                width: 56, height: 56,
                child: Stack(alignment: Alignment.center, children: [
                  CircularProgressIndicator(
                    value: h.weekDone / 7,
                    strokeWidth: 5,
                    color: h.color,
                    backgroundColor: Theme.of(context).dividerColor,
                  ),
                  Text('${h.weekDone}/7',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ]),
              ),
            ]),
          ),
      ],
    );
  }
}

// ---------- Achievements / Journey ----------
class Achievement {
  const Achievement(this.emoji, this.name, this.current, this.target);
  final String emoji;
  final String name;
  final int current;
  final int target;
  bool get done => current >= target;
}

List<Achievement> computeAchievements(Store s) {
  final total = s.totalCompletions;
  final streak = s.bestStreak;
  final habits = s.habits.length;
  final perfect = s.perfectDays;
  final days = s.distinctDays;
  return [
    Achievement('👟', 'الخطوة الأولى', total, 1),
    Achievement('🌱', 'البداية', total, 10),
    Achievement('💪', 'ملتزم', total, 50),
    Achievement('💯', 'المئوي', total, 100),
    Achievement('📅', 'عام من النمو', days, 365),
    Achievement('🔥', 'مشتعل', streak, 7),
    Achievement('⚡', 'لا يُوقف', streak, 30),
    Achievement('🧠', 'تكوّنت العادة', streak, 66),
    Achievement('🏆', 'أسطوري', streak, 100),
    Achievement('🎯', 'بناء روتين', habits, 5),
    Achievement('🗂️', 'مهندس الحياة', habits, 10),
    Achievement('🚀', 'قوة جبارة', total, 500),
    Achievement('🗓️', 'إنجاز شهري', perfect, 30),
    Achievement('💎', 'مُخلص', perfect, 20),
    Achievement('⏳', 'سلسلة أسبوعين', streak, 14),
    Achievement('🛡️', 'إرادة من حديد', total, 200),
    Achievement('🏅', 'نصف قرن', perfect, 50),
    Achievement('👑', 'نادي الألف', total, 1000),
    Achievement('🌟', 'في القمة', perfect, 21),
    Achievement('🙌', 'الحضور', days, 25),
    Achievement('🤹', 'بارع التوازن', perfect, 10),
    Achievement('📝', 'المُدوّن', days, 10),
    Achievement('🌤️', 'محارب العطلة', days, 20),
    Achievement('🌳', 'مُخضرم', habits, 6),
  ];
}

class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key, required this.store});
  final Store store;
  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final accent = store.settings.accent;
    final achievements = computeAchievements(store);
    final unlocked = achievements.where((a) => a.done).length;
    final xp = store.totalCompletions * 10 + unlocked * 25;
    final level = xp ~/ 100 + 1;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const Text('الرحلة',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900)),
        const SizedBox(height: 16),
        Segmented(
          labels: const ['الإنجازات', 'الملخص الأسبوعي'],
          index: _tab,
          onChanged: (i) => setState(() => _tab = i),
        ),
        const SizedBox(height: 16),
        if (_tab == 0) ...[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: accent.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  CircleAvatar(
                    backgroundColor: accent,
                    child: const Icon(Icons.auto_awesome,
                        color: Color(0xFF14240F)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('المستوى $level',
                        style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: accent)),
                  ),
                  Text('XP ${xp % 100}/100',
                      style: TextStyle(color: subText(context))),
                ]),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (xp % 100) / 100,
                    minHeight: 10,
                    backgroundColor: Theme.of(context).dividerColor,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                    'تحصل على 10 XP عن كل يوم مكتمل، بالإضافة إلى 25 XP عن كل إنجاز تفتحه. مجموعك: $xp XP',
                    style: TextStyle(color: subText(context))),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(children: [
            const Expanded(
              child: Text('الإنجازات',
                  style:
                      TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            ),
            Text('$unlocked/${achievements.length}',
                style: TextStyle(color: subText(context))),
          ]),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.78,
            ),
            itemCount: achievements.length,
            itemBuilder: (context, i) {
              final a = achievements[i];
              return Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cardBg(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: a.done
                          ? accent.withValues(alpha: 0.6)
                          : Theme.of(context).dividerColor),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: isDark(context)
                          ? Colors.black
                          : const Color(0xFFEFF3EF),
                      child: Text(a.emoji,
                          style: const TextStyle(fontSize: 24)),
                    ),
                    const SizedBox(height: 8),
                    Text(a.name,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: (a.current / a.target).clamp(0, 1),
                        minHeight: 4,
                        backgroundColor: Theme.of(context).dividerColor,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('${a.current}/${a.target}',
                        style:
                            TextStyle(fontSize: 12, color: subText(context))),
                  ],
                ),
              );
            },
          ),
        ] else ...[
          _weeklySummary(context),
        ],
      ],
    );
  }

  Widget _weeklySummary(BuildContext context) {
    final store = widget.store;
    final accent = store.settings.accent;
    var weekDone = 0;
    for (final h in store.habits) {
      weekDone += h.weekDone;
    }
    final weekTarget = store.habits.length * 7;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: accent.withValues(alpha: 0.35)),
          ),
          child: Column(children: [
            Row(children: [
              Icon(Icons.menu_book_outlined, color: accent),
              const SizedBox(width: 8),
              Text('الملخص الأسبوعي',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: accent)),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _miniStat(context, '✅', '$weekDone', 'الأيام المنجزة')),
              const SizedBox(width: 12),
              Expanded(
                  child: _miniStat(
                      context, '🔥', '${store.bestStreak}', 'أفضل سلسلة')),
            ]),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: const Color(0xFF14240F),
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16))),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('الملخص الكامل'),
                  content: Text(
                      'أنجزت $weekDone من $weekTarget عادة هذا الأسبوع '
                      '(${weekTarget == 0 ? 0 : (weekDone * 100 / weekTarget).round()}%).\n'
                      'أفضل سلسلة: ${store.bestStreak} يوم.\n'
                      'أيام مكتملة بالكامل: ${store.perfectDays}.\n\n'
                      '${store.habits.map((h) => '${h.emoji} ${h.name}: ${h.weekDone}/7').join('\n')}'),
                  actions: [
                    FilledButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('تمام')),
                  ],
                ),
              ),
              child: const Text('عرض الملخص الكامل',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            color: cardBg(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: SwitchListTile(
            secondary: const Text('🔔', style: TextStyle(fontSize: 24)),
            title: const Text('تذكير الملخص الأسبوعي',
                style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text(
                'احصل على تنبيه مساء الأحد لمراجعة كيف سار أسبوعك.'),
            value: store.settings.weeklyReminder,
            activeTrackColor: accent,
            onChanged: (v) async {
              store.settings.weeklyReminder = v;
              await store.saveSettings(reschedule: true);
            },
          ),
        ),
      ],
    );
  }

  Widget _miniStat(BuildContext context, String emoji, String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: cardBg(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(children: [
        Text(emoji, style: const TextStyle(fontSize: 26)),
        Text(value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        Text(label, style: TextStyle(color: subText(context))),
      ]),
    );
  }
}

// ---------- Settings ----------
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store});
  final Store store;

  Widget _group(BuildContext context, String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sectionTitle(context, title),
        Container(
          decoration: BoxDecoration(
            color: cardBg(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
              children[i],
            ],
          ]),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, String emoji, String title,
      String subtitle, VoidCallback onTap) {
    return ListTile(
      leading: Text(emoji, style: const TextStyle(fontSize: 24)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: subtitle.isEmpty ? null : Text(subtitle),
      trailing: const Icon(Icons.chevron_left),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const Text('الإعدادات',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900)),
        _group(context, 'التطبيق', [
          _tile(context, '🛠️', 'عام',
              'بداية الأسبوع، الاحتفالات، الأصوات وعرض البطاقة', () {
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => GeneralScreen(store: store)));
          }),
          _tile(context, '🎨', 'الثيم',
              s.themeMode == 'dark'
                  ? 'داكن'
                  : s.themeMode == 'light'
                      ? 'فاتح'
                      : 'النظام', () {
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => ThemeScreen(store: store)));
          }),
          _tile(context, '🔔', 'التذكيرات', 'إدارة الإشعارات لكل عاداتك', () {
            Navigator.push(context,
                MaterialPageRoute(
                    builder: (_) => RemindersScreen(store: store)));
          }),
        ]),
        _group(context, 'البيانات', [
          _tile(context, '🗂️', 'استيراد/تصدير البيانات',
              'صدّر عاداتك وإنجازاتك كملف JSON.', () => _exportImport(context)),
        ]),
        _group(context, 'الخصوصية والأمان', [
          ListTile(
            leading: const Text('🔒', style: TextStyle(fontSize: 24)),
            title: const Text('قفل التطبيق',
                style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('متوقف · قريبًا'),
            enabled: false,
          ),
        ]),
        _group(context, 'التحديث', [
          _tile(context, '⬇️', 'فحص التحديثات', 'إصدار $appVersion',
              () => runUpdateCheck(context, manual: true)),
        ]),
        const SizedBox(height: 24),
        Center(
          child: Column(children: [
            const Text('عاداتي',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            Text('إصدار $appVersion',
                style: TextStyle(color: subText(context))),
          ]),
        ),
      ],
    );
  }

  Future<void> _exportImport(BuildContext context) async {
    final exported = jsonEncode({
      'habits': store.habits.map((h) => h.toJson()).toList(),
      'settings': store.settings.toJson(),
    });
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final controller = TextEditingController();
        return AlertDialog(
          title: const Text('استيراد/تصدير البيانات'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('التصدير بينسخ بياناتك للحافظة. الاستيراد: الصق JSON تحت ودوس استيراد.'),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 4,
                decoration: const InputDecoration(
                    hintText: 'الصق بيانات JSON هنا للاستيراد',
                    border: OutlineInputBorder()),
              ),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: exported));
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('اتنسخت بياناتك للحافظة ✅')));
                }
              },
              child: const Text('تصدير (نسخ)'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final data =
                      jsonDecode(controller.text) as Map<String, dynamic>;
                  final habits = (data['habits'] as List)
                      .map((e) => Habit.fromJson(e as Map<String, dynamic>))
                      .toList();
                  store.habits = habits;
                  if (data['settings'] is Map<String, dynamic>) {
                    store.settings
                        .load(data['settings'] as Map<String, dynamic>);
                    await store.saveSettings(reschedule: true);
                  }
                  await store.saveHabits();
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('تم الاستيراد بنجاح ✅')));
                  }
                } catch (_) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                          content: Text('البيانات دي مش سليمة، راجعها')));
                }
              },
              child: const Text('استيراد'),
            ),
          ],
        );
      },
    );
  }
}

class GeneralScreen extends StatelessWidget {
  const GeneralScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    return Scaffold(
      appBar: AppBar(title: const Text('عام')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg(context),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('يبدأ الأسبوع يوم',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8, runSpacing: 8,
                  children: [
                    for (var i = 1; i <= 7; i++)
                      GestureDetector(
                        onTap: () async {
                          s.weekStart = i;
                          await store.saveSettings();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          decoration: BoxDecoration(
                            color: s.weekStart == i
                                ? s.accent
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color: Theme.of(context).dividerColor),
                          ),
                          child: Text(kDayNames[i - 1],
                              style: TextStyle(
                                  color: s.weekStart == i
                                      ? const Color(0xFF14240F)
                                      : null,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: cardBg(context),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Column(children: [
              SwitchListTile(
                title: const Text('إبراز اليوم',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('ارسم إطارًا حول خانة اليوم في كل مكان'),
                value: s.highlightToday,
                activeTrackColor: s.accent,
                onChanged: (v) async {
                  s.highlightToday = v;
                  await store.saveSettings();
                },
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('تأثيرات الاحتفال',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text(
                    'احتفال عند إكمال كل عادات اليوم وبلوغ إنجاز في سلسلتك.'),
                value: s.celebration,
                activeTrackColor: s.accent,
                onChanged: (v) async {
                  s.celebration = v;
                  await store.saveSettings();
                },
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('صوت الإتمام',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                value: s.sound,
                activeTrackColor: s.accent,
                onChanged: (v) async {
                  s.sound = v;
                  await store.saveSettings();
                },
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

class ThemeScreen extends StatelessWidget {
  const ThemeScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final modes = [('light', 'فاتح'), ('dark', 'داكن'), ('system', 'النظام')];
    final index = modes.indexWhere((m) => m.$1 == s.themeMode);
    return Scaffold(
      appBar: AppBar(title: const Text('الثيم')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Segmented(
            labels: [for (final m in modes) m.$2],
            index: index < 0 ? 1 : index,
            onChanged: (i) async {
              s.themeMode = modes[i].$1;
              await store.saveSettings();
            },
          ),
          sectionTitle(context, 'اللون المميّز'),
          Wrap(
            spacing: 14, runSpacing: 14,
            children: [
              for (final c in kHabitColors.take(12))
                GestureDetector(
                  onTap: () async {
                    s.accentValue = c.toARGB32();
                    await store.saveSettings();
                  },
                  child: Container(
                    width: 52, height: 52,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: s.accentValue == c.toARGB32()
                          ? Border.all(color: c, width: 3)
                          : null,
                    ),
                    child: s.accentValue == c.toARGB32()
                        ? const Icon(Icons.check, color: Color(0xFF14240F))
                        : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text('اللون المميّز يصبغ الأزرار والحلقات وكل عادة بقيت على لون التطبيق.',
              style: TextStyle(color: subText(context))),
          sectionTitle(context, 'معاينة'),
          if (store.habits.isNotEmpty)
            HabitCard(habit: store.habits.first, store: store, preview: true),
        ],
      ),
    );
  }
}

class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    return Scaffold(
      appBar: AppBar(title: const Text('التذكيرات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            decoration: BoxDecoration(
              color: cardBg(context),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Column(children: [
              SwitchListTile(
                secondary: const Text('🔔', style: TextStyle(fontSize: 24)),
                title: const Text('تذكير يومي',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                    'الساعة ${s.reminderHour}:${s.reminderMinute.toString().padLeft(2, '0')}'),
                value: s.reminderOn,
                activeTrackColor: s.accent,
                onChanged: (v) async {
                  s.reminderOn = v;
                  await store.saveSettings(reschedule: true);
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.access_time),
                title: const Text('وقت التذكير'),
                trailing: Text(
                    '${s.reminderHour}:${s.reminderMinute.toString().padLeft(2, '0')}'),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime:
                        TimeOfDay(hour: s.reminderHour, minute: s.reminderMinute),
                  );
                  if (picked != null) {
                    s.reminderHour = picked.hour;
                    s.reminderMinute = picked.minute;
                    s.reminderOn = true;
                    await store.saveSettings(reschedule: true);
                  }
                },
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Text('📊', style: TextStyle(fontSize: 24)),
                title: const Text('تذكير الملخص الأسبوعي',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('مساء الأحد لمراجعة أسبوعك'),
                value: s.weeklyReminder,
                activeTrackColor: s.accent,
                onChanged: (v) async {
                  s.weeklyReminder = v;
                  await store.saveSettings(reschedule: true);
                },
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

// ---------- Updater UI ----------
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
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('بعدين')),
        FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حدّث')),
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
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('تمام')),
        ],
      ),
    );
    return;
  }
  if (context.mounted) Navigator.pop(context);
}
