import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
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
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر'
];
const kDayNames = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد'
];
const kDayLetters = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];

const kHabitColors = <Color>[
  Color(0xFF9BD189),
  Color(0xFFF1948A),
  Color(0xFFF5B041),
  Color(0xFF82C99B),
  Color(0xFF76C7C0),
  Color(0xFF85A8E8),
  Color(0xFFBB9AF7),
  Color(0xFF7ED957),
  Color(0xFFB5E048),
  Color(0xFFFFD93D),
  Color(0xFFFFB703),
  Color(0xFFFB8500),
  Color(0xFFFF6B6B),
  Color(0xFF8E9BFF),
  Color(0xFF6C8CFF),
  Color(0xFF4DA3FF),
  Color(0xFF22D3EE),
  Color(0xFF2DD4BF),
  Color(0xFF34D399),
  Color(0xFFA8B8C8),
  Color(0xFF8B5E5E),
  Color(0xFF3D5A80),
  Color(0xFFF472B6),
  Color(0xFFE879F9),
  Color(0xFFA78BFA),
  Color(0xFF9E9E9E),
];
const kEmojis = [
  '⭐',
  '💧',
  '🥛',
  '🏃',
  '💪',
  '🚴',
  '🏊',
  '🧘',
  '🛏️',
  '🍳',
  '🧹',
  '🏠',
  '🪴',
  '📚',
  '💰',
  '❤️',
  '🎨',
  '💼',
  '🌅',
  '🌙',
  '☀️',
  '🎯',
  '🔥',
  '✅',
  '🧠',
  '📝',
  '🎵',
  '🍎',
  '🚭',
  '🙏',
];
const kCategories = [
  'فن 🎨',
  'الشؤون المالية 📈',
  'اللياقة 🔁',
  'الصحة ❤️',
  'التغذية 🍽️',
  'اجتماعي 👥',
  'دراسة 📚',
  'عمل 💼',
  'أخرى 🔷',
  'صباح 🌅',
  'يوم ☀️',
  'مساء 🌙',
];

String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Western digits -> Arabic-Indic digits (١٢٣) like the Streqa screenshot.
String arNum(Object v) => v.toString().replaceAllMapped(
    RegExp(r'[0-9]'), (m) => '٠١٢٣٤٥٦٧٨٩'[int.parse(m.group(0)!)]);

// ---------- Model ----------
class Habit {
  Habit({
    required this.name,
    this.description = '',
    this.emoji = '⭐',
    this.colorValue = 0xFF9BD189,
    this.category = '',
    this.timesPerDay = 1,
    this.freqType = 'daily',
    List<int>? freqDays,
    this.freqCount = 1,
    List<String>? reminderTimes,
    List<int>? reminderDays,
    this.streakSaver = false,
    this.favorite = false,
    this.archived = false,
    String? createdAt,
    Map<String, String>? notes,
    Map<String, int>? dayCounts,
    Set<String>? doneDays,
  })  : freqDays = freqDays ?? [],
        reminderTimes = reminderTimes ?? [],
        reminderDays = reminderDays ?? [],
        createdAt = createdAt ?? dayKey(DateTime.now()),
        notes = notes ?? {},
        dayCounts = dayCounts ?? {},
        doneDays = doneDays ?? {};

  String name;
  String description;
  String emoji;
  int colorValue;
  String category;
  int timesPerDay;
  String freqType; // daily|weekdays|interval|weekly|monthly
  List<int> freqDays;
  int freqCount;
  List<String> reminderTimes; // "HH:mm", unlimited
  List<int> reminderDays; // 1..7, empty = every day
  bool streakSaver;
  bool favorite;
  bool archived;
  String createdAt; // dayKey tracking started
  final Map<String, String> notes; // dayKey -> note
  final Map<String, int> dayCounts; // dayKey -> times done (partial days)
  final Set<String> doneDays;

  String get freqLabel {
    switch (freqType) {
      case 'weekdays':
        return freqDays.isEmpty
            ? 'أيام محددة'
            : freqDays.map((d) => kDayNames[d - 1]).join(' · ');
      case 'interval':
        return 'كل $freqCount أيام';
      case 'weekly':
        return '$freqCount مرات في الأسبوع';
      case 'monthly':
        return freqCount == 1 ? 'مرة في الشهر' : '$freqCount مرات في الشهر';
      default:
        return timesPerDay > 1 ? 'يومي · $timesPerDay مرات' : 'يومي';
    }
  }

  Color get color => Color(colorValue);
  bool get doneToday => doneDays.contains(dayKey(DateTime.now()));

  Map<String, dynamic> toJson() => {
        'name': name,
        'description': description,
        'emoji': emoji,
        'color': colorValue,
        'category': category,
        'timesPerDay': timesPerDay,
        'freqType': freqType,
        'freqDays': freqDays,
        'freqCount': freqCount,
        'reminderTimes': reminderTimes,
        'reminderDays': reminderDays,
        'streakSaver': streakSaver,
        'favorite': favorite,
        'archived': archived,
        'createdAt': createdAt,
        'notes': notes,
        'dayCounts': dayCounts,
        'done': doneDays.toList(),
      };

  // Backward compatible with v1 ({name, done}) so old data migrates in place.
  factory Habit.fromJson(Map<String, dynamic> j) {
    final done = ((j['done'] as List?) ?? []).cast<String>().toSet();
    final sorted = done.toList()..sort();
    return Habit(
      name: j['name'] as String? ?? 'عادة',
      description: j['description'] as String? ?? '',
      emoji: j['emoji'] as String? ?? '⭐',
      colorValue: (j['color'] as num?)?.toInt() ?? 0xFF9BD189,
      category: j['category'] as String? ?? '',
      timesPerDay: (j['timesPerDay'] as num?)?.toInt() ?? 1,
      freqType: j['freqType'] as String? ?? 'daily',
      freqDays: ((j['freqDays'] as List?) ?? [])
          .cast<num>()
          .map((e) => e.toInt())
          .toList(),
      freqCount: (j['freqCount'] as num?)?.toInt() ?? 1,
      reminderTimes:
          ((j['reminderTimes'] as List?) ?? []).cast<String>().toList(),
      reminderDays: ((j['reminderDays'] as List?) ?? [])
          .cast<num>()
          .map((e) => e.toInt())
          .toList(),
      streakSaver: j['streakSaver'] as bool? ?? false,
      favorite: j['favorite'] as bool? ?? false,
      archived: j['archived'] as bool? ?? false,
      createdAt: j['createdAt'] as String? ??
          (sorted.isEmpty ? dayKey(DateTime.now()) : sorted.first),
      notes: ((j['notes'] as Map?) ?? {})
          .map((k, v) => MapEntry(k.toString(), v.toString())),
      dayCounts: ((j['dayCounts'] as Map?) ?? {})
          .map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
      doneDays: done,
    );
  }

  DateTime get createdDate => DateTime.parse(createdAt);
  int countOn(DateTime day) {
    final k = dayKey(day);
    if (doneDays.contains(k)) return timesPerDay;
    return dayCounts[k] ?? 0;
  }

  bool isPartial(DateTime day) {
    final c = countOn(day);
    return c > 0 && c < timesPerDay;
  }

  bool isRestDay(DateTime day) =>
      freqType == 'weekdays' &&
      freqDays.isNotEmpty &&
      !freqDays.contains(day.weekday);

  /// Tap a day: increments toward timesPerDay, full -> done, tap when done
  /// resets. Returns true when the day just became fully done.
  bool toggleDay(DateTime day) {
    final k = dayKey(day);
    if (doneDays.contains(k)) {
      doneDays.remove(k);
      dayCounts.remove(k);
      return false;
    }
    final next = (dayCounts[k] ?? 0) + 1;
    if (next >= timesPerDay) {
      doneDays.add(k);
      dayCounts.remove(k);
      return true;
    }
    dayCounts[k] = next;
    return false;
  }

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
      if (doneDays.contains(dayKey(DateTime.now().subtract(Duration(days: i)))))
        c++;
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
  int fontScaleIdx = 2; // 0..4
  List<String> categories = List.of(kCategories);
  // Lock-screen wallpaper
  String wallLayout = 'كامل';
  String wallBg = 'الغسق';
  String wallCards = 'زجاجية';
  String wallPos = 'أعلى';
  bool wallShowYear = true;
  bool wallShowWeek = true;
  bool wallShowToday = true;
  bool wallAuto = false;
  String wallImagePath = '';
  String smallWidgetHabit = ''; // '' = first habit automatically
  String plantName = '';
  int plantLastStage = 0; // 0 = not seen yet (baseline set silently)

  Color get accent => Color(accentValue);
  ThemeMode get mode => themeMode == 'light'
      ? ThemeMode.light
      : themeMode == 'system'
          ? ThemeMode.system
          : ThemeMode.dark;

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode,
        'accent': accentValue,
        'weekStart': weekStart,
        'highlightToday': highlightToday,
        'celebration': celebration,
        'sound': sound,
        'reminderOn': reminderOn,
        'reminderHour': reminderHour,
        'reminderMinute': reminderMinute,
        'weeklyReminder': weeklyReminder,
        'fontScaleIdx': fontScaleIdx,
        'categories': categories,
        'wallLayout': wallLayout,
        'wallBg': wallBg,
        'wallCards': wallCards,
        'wallPos': wallPos,
        'wallShowYear': wallShowYear,
        'wallShowWeek': wallShowWeek,
        'wallShowToday': wallShowToday,
        'wallAuto': wallAuto,
        'wallImagePath': wallImagePath,
        'smallWidgetHabit': smallWidgetHabit,
        'plantName': plantName,
        'plantLastStage': plantLastStage,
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
    fontScaleIdx = (j['fontScaleIdx'] as num?)?.toInt() ?? fontScaleIdx;
    if (j['categories'] is List) {
      categories = (j['categories'] as List).cast<String>().toList();
    }
    wallLayout = j['wallLayout'] as String? ?? wallLayout;
    wallBg = j['wallBg'] as String? ?? wallBg;
    wallCards = j['wallCards'] as String? ?? wallCards;
    wallPos = j['wallPos'] as String? ?? wallPos;
    wallShowYear = j['wallShowYear'] as bool? ?? wallShowYear;
    wallShowWeek = j['wallShowWeek'] as bool? ?? wallShowWeek;
    wallShowToday = j['wallShowToday'] as bool? ?? wallShowToday;
    wallAuto = j['wallAuto'] as bool? ?? wallAuto;
    wallImagePath = j['wallImagePath'] as String? ?? wallImagePath;
    smallWidgetHabit = j['smallWidgetHabit'] as String? ?? smallWidgetHabit;
    plantName = j['plantName'] as String? ?? plantName;
    plantLastStage = (j['plantLastStage'] as num?)?.toInt() ?? plantLastStage;
  }
}

// ---------- Store ----------
class Store extends ChangeNotifier {
  List<Habit> habits = [];
  List<Habit> get activeHabits => habits.where((h) => !h.archived).toList();
  List<Habit> get archivedHabits => habits.where((h) => h.archived).toList();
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
        Habit(
            name: 'شرب الماء',
            description: 'حافظ على ترطيب جسمك طوال اليوم',
            emoji: '💧',
            colorValue: 0xFF76C7C0,
            category: 'الصحة ❤️'),
        Habit(
            name: 'تتبع المصروفات',
            description: 'سجّل ما أنفقته اليوم',
            emoji: '💰',
            colorValue: 0xFFF5B041,
            category: 'الشؤون المالية 📈'),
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
    await scheduleReminders(settings, habits);
  }

  Future<void> _persistHabits(SharedPreferences prefs) => prefs.setString(
      'habits', jsonEncode(habits.map((h) => h.toJson()).toList()));

  Future<void> saveHabits() async {
    final prefs = await SharedPreferences.getInstance();
    await _persistHabits(prefs);
    notifyListeners();
    await syncWidget();
    await scheduleReminders(settings, habits);
  }

  Future<void> saveSettings({bool reschedule = false}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('settings_v2', jsonEncode(settings.toJson()));
    notifyListeners();
    if (reschedule) await scheduleReminders(settings, habits);
  }

  Future<void> syncWidget() async {
    final habits = activeHabits;
    final today = dayKey(DateTime.now());
    final done = habits.where((h) => h.doneDays.contains(today)).length;
    final lines = habits
        .take(4)
        .map((h) => '${h.doneToday ? '✅' : '⭕'} ${h.emoji} ${h.name}')
        .join('\n');
    await HomeWidget.saveWidgetData<String>(
        'summary', 'النهاردة: $done من ${habits.length}\n$lines');
    await HomeWidget.saveWidgetData<String>('summary_date', today);
    // Small varied widgets data: chosen habit, else first habit.
    Habit? first;
    for (final h in habits) {
      if (h.name == settings.smallWidgetHabit) first = h;
    }
    first ??= habits.isEmpty ? null : habits.first;
    await HomeWidget.saveWidgetData<String>('small_habit',
        first == null ? '🌱 عاداتي' : '${first.emoji} ${first.name}');
    await HomeWidget.saveWidgetData<String>(
        'small_habit_sub',
        first == null
            ? 'ابدأ أول عادة'
            : '🔥 سلسلة ${first.streak} · ${first.doneToday ? 'اتعملت ✅' : 'لسه النهاردة ⭕'}');
    await HomeWidget.saveWidgetData<String>(
        'progress_text', '$done/${habits.length}');
    await HomeWidget.saveWidgetData<int>('progress_pct',
        habits.isEmpty ? 0 : (done * 100 / habits.length).round());
    final top = [...habits]..sort((a, b) => b.streak.compareTo(a.streak));
    await HomeWidget.saveWidgetData<String>(
        'streaks',
        top.isEmpty
            ? 'لسه مفيش سلاسل'
            : top
                .take(3)
                .map((h) => '🔥 ${h.streak}  ${h.emoji} ${h.name}')
                .join('\n'));
    for (final name in [
      'HabitWidgetProvider',
      'SmallHabitWidgetProvider',
      'ProgressWidgetProvider',
      'StreaksWidgetProvider',
    ]) {
      await HomeWidget.updateWidget(
          androidName: name,
          qualifiedAndroidName: 'com.ahmed.habit_tracker.$name');
    }
  }

  // Computed stats
  int get totalCompletions => habits.fold(0, (s, h) => s + h.doneDays.length);
  int get bestStreak =>
      habits.fold(0, (m, h) => h.bestStreak > m ? h.bestStreak : m);
  int get currentBestStreak =>
      habits.fold(0, (m, h) => h.streak > m ? h.streak : m);
  int get perfectDays {
    final active = activeHabits;
    if (active.isEmpty) return 0;
    final all = <String>{};
    for (final h in active) {
      all.addAll(h.doneDays);
    }
    return all.where((d) => active.every((h) => h.doneDays.contains(d))).length;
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

Future<void> scheduleReminders(Settings s,
    [List<Habit> habits = const []]) async {
  await _initNotifications();
  // Exact alarms when the permission is granted (SCHEDULE_EXACT_ALARM is in
  // the manifest; allowed by default on Android 13), otherwise fall back to
  // inexact so reminders still fire instead of failing.
  final android = _notifications.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  final canExact = await android?.canScheduleExactNotifications() ?? false;
  final scheduleMode = canExact
      ? AndroidScheduleMode.exactAllowWhileIdle
      : AndroidScheduleMode.inexactAllowWhileIdle;
  const details = NotificationDetails(
    android: AndroidNotificationDetails('habits', 'تذكيرات العادات',
        importance: Importance.high, priority: Priority.high),
  );
  await _notifications.cancelAll();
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
      androidScheduleMode: scheduleMode,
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
      androidScheduleMode: scheduleMode,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }
  // Per-habit unlimited reminder times. IDs: 1000 + habit*100 + slot (cap 90/habit).
  var total = 0;
  for (var hi = 0; hi < habits.length && total < 400; hi++) {
    final h = habits[hi];
    if (h.archived) continue;
    final days =
        h.reminderDays.isEmpty ? const [1, 2, 3, 4, 5, 6, 7] : h.reminderDays;
    var slot = 0;
    for (final t in h.reminderTimes) {
      final parts = t.split(':');
      if (parts.length != 2) continue;
      final hour = int.tryParse(parts[0]) ?? 20;
      final minute = int.tryParse(parts[1]) ?? 0;
      if (days.length == 7) {
        if (slot >= 90 || total >= 400) break;
        var when = tz.TZDateTime.now(tz.local);
        when = tz.TZDateTime(
            tz.local, when.year, when.month, when.day, hour, minute);
        if (when.isBefore(tz.TZDateTime.now(tz.local))) {
          when = when.add(const Duration(days: 1));
        }
        await _notifications.zonedSchedule(
          id: 1000 + hi * 100 + slot++,
          title: '${h.emoji} ${h.name}',
          body: h.description.isEmpty
              ? 'وقت عادتك، متكسرش السلسلة!'
              : h.description,
          scheduledDate: when,
          notificationDetails: details,
          androidScheduleMode: scheduleMode,
          matchDateTimeComponents: DateTimeComponents.time,
        );
        total++;
      } else {
        for (final d in days) {
          if (slot >= 90 || total >= 400) break;
          var when = tz.TZDateTime.now(tz.local);
          var add = (d - when.weekday) % 7;
          when = tz.TZDateTime(
              tz.local, when.year, when.month, when.day + add, hour, minute);
          if (when.isBefore(tz.TZDateTime.now(tz.local))) {
            when = when.add(const Duration(days: 7));
          }
          await _notifications.zonedSchedule(
            id: 1000 + hi * 100 + slot++,
            title: '${h.emoji} ${h.name}',
            body: h.description.isEmpty
                ? 'وقت عادتك، متكسرش السلسلة!'
                : h.description,
            scheduledDate: when,
            notificationDetails: details,
            androidScheduleMode: scheduleMode,
            matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          );
          total++;
        }
      }
    }
    // Streak saver: one-shot 21:00 tonight if not done, else tomorrow.
    // Rescheduled on every app open / habit save, so completing the habit
    // cancels tonight's warning.
    if (h.streakSaver) {
      var when = tz.TZDateTime.now(tz.local);
      when = tz.TZDateTime(tz.local, when.year, when.month, when.day, 21);
      if (h.doneToday || when.isBefore(tz.TZDateTime.now(tz.local))) {
        when = when.add(const Duration(days: 1));
      }
      await _notifications.zonedSchedule(
        id: 1000 + hi * 100 + 95,
        title: '🔥 منقذ السلسلة',
        body:
            'سلسلة «${h.name}» على وشك الانقطاع! علّم عليها قبل ما اليوم يخلص.',
        scheduledDate: when,
        notificationDetails: details,
        androidScheduleMode: scheduleMode,
      );
    }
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
        builder: (context, child) {
          const scales = [0.85, 0.95, 1.0, 1.12, 1.25];
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
                textScaler: TextScaler.linear(
                    scales[store.settings.fontScaleIdx.clamp(0, 4)])),
            child:
                Directionality(textDirection: TextDirection.rtl, child: child!),
          );
        },
        home: HomeShell(store: store),
      ),
    );
  }
}

// ---------- Shared UI helpers ----------
bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color cardBg(BuildContext c) => Theme.of(c).cardColor;
Color subText(BuildContext c) => isDark(c) ? kSubDark : const Color(0xFF6B7280);

Widget sectionTitle(BuildContext c, String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(t, style: TextStyle(fontSize: 14, color: subText(c))),
    );

class Segmented extends StatelessWidget {
  const Segmented(
      {super.key,
      required this.labels,
      required this.index,
      required this.onChanged});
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
    final becameDone = habit.toggleDay(day);
    await store.saveHabits();
    if (context.mounted) maybeAutoWallpaper(context, store);
    if (becameDone && dayKey(day) == dayKey(DateTime.now())) {
      if (store.settings.sound) SystemSound.play(SystemSoundType.click);
      HapticFeedback.lightImpact();
      final allDone = store.activeHabits.isNotEmpty &&
          store.activeHabits.every((h) => h.doneToday);
      if (allDone && store.settings.celebration && context.mounted) {
        showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('🎉 يوم مكتمل!'),
            content:
                const Text('خلصت كل عاداتك النهاردة. كمل كده ومتكسرش السلسلة!'),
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
    return GestureDetector(
      onTap: preview
          ? null
          : () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        HabitDetailScreen(habit: habit, store: store)),
              ),
      child: Container(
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
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child:
                      Text(habit.emoji, style: const TextStyle(fontSize: 26)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Flexible(
                          child: Text(habit.name,
                              style: const TextStyle(
                                  fontSize: 19, fontWeight: FontWeight.bold)),
                        ),
                        if (habit.favorite)
                          const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Icon(Icons.star,
                                size: 18, color: Color(0xFFFFD93D)),
                          ),
                      ]),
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
                        child: Text(habit.freqLabel,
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
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: habit.doneToday ? c : Colors.transparent,
                      border: Border.all(
                          color: habit.doneToday
                              ? c
                              : subText(context).withValues(alpha: 0.6),
                          width: 2),
                    ),
                    alignment: Alignment.center,
                    child: habit.isPartial(DateTime.now())
                        ? Text(
                            '${habit.countOn(DateTime.now())}/${habit.timesPerDay}',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, color: c))
                        : Icon(Icons.check,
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
      ),
    );
  }

  void _menu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.open_in_new_outlined),
            title: const Text('فتح تفاصيل العادة'),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        HabitDetailScreen(habit: habit, store: store)),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('تعديل العادة'),
            onTap: () {
              Navigator.pop(context);
              onEdit?.call();
            },
          ),
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: const Text('مشاركة البطاقة'),
            onTap: () {
              Navigator.pop(context);
              showShareCard(context, habit, store);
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
                            _cell(
                                context, start.add(Duration(days: w * 7 + d))),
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
        width: 13,
        height: 13,
        margin: const EdgeInsets.only(bottom: 2),
        decoration: BoxDecoration(
          color: done
              ? habit.color
              : habit.isPartial(day)
                  ? habit.color.withValues(alpha: 0.45)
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
                  width: 38,
                  height: 38,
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
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var d = 1; d <= daysInMonth; d++)
              Builder(builder: (context) {
                final day = DateTime(now.year, now.month, d);
                final done = habit.doneDays.contains(dayKey(day));
                final future = day.isAfter(dateOnly(now));
                return GestureDetector(
                  onTap: future ? null : () => _toggle(context, day),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: done
                          ? habit.color
                          : habit.isPartial(day)
                              ? habit.color.withValues(alpha: 0.45)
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

// ---------- Habit detail (Streqa screenshot) ----------
class ArchivedScreen extends StatelessWidget {
  const ArchivedScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('العادات المؤرشفة 📦')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final archived = store.archivedHabits;
          if (archived.isEmpty) {
            return const Center(child: Text('مفيش عادات مؤرشفة.'));
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              for (final h in archived)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg(context),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Theme.of(context).dividerColor),
                  ),
                  child: Row(children: [
                    GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                HabitDetailScreen(habit: h, store: store)),
                      ),
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: h.color.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        alignment: Alignment.center,
                        child:
                            Text(h.emoji, style: const TextStyle(fontSize: 26)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  HabitDetailScreen(habit: h, store: store)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(h.name,
                                style: const TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.bold)),
                            Text(
                                '🔥 سلسلة ${h.streak} · الكلي ${h.doneDays.length}',
                                style: TextStyle(color: subText(context))),
                          ],
                        ),
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: () async {
                        h.archived = false;
                        await store.saveHabits();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content:
                                  Text('رجعت «${h.name}» لقائمة اليوم ✅')));
                        }
                      },
                      child: const Text('إرجاع'),
                    ),
                  ]),
                ),
            ],
          );
        },
      ),
    );
  }
}

class HabitDetailScreen extends StatefulWidget {
  const HabitDetailScreen(
      {super.key, required this.habit, required this.store});
  final Habit habit;
  final Store store;
  @override
  State<HabitDetailScreen> createState() => _HabitDetailScreenState();
}

class _HabitDetailScreenState extends State<HabitDetailScreen> {
  late DateTime _month;
  final _gridScroll = ScrollController();
  double _scrollFrac = 1;
  late Habit _current = widget.habit;

  Habit get h => _current;

  // Habits shown in the switcher strip: favorites first, then by
  // category, then name. The opened habit stays visible even if archived.
  List<Habit> get _switcherHabits {
    final list = [...store.activeHabits];
    if (!list.contains(_current)) list.insert(0, _current);
    list.sort((a, b) {
      if (a.favorite != b.favorite) return a.favorite ? -1 : 1;
      final c = a.category.compareTo(b.category);
      if (c != 0) return c;
      return a.name.compareTo(b.name);
    });
    return list;
  }

  int get _completionRate {
    final today = dateOnly(DateTime.now());
    var eligible = 0, done = 0;
    for (var d = h.createdDate;
        !d.isAfter(today);
        d = d.add(const Duration(days: 1))) {
      if (h.isRestDay(d)) continue;
      eligible++;
      if (h.doneDays.contains(dayKey(d))) done++;
    }
    return eligible == 0 ? 0 : (done * 100 / eligible).round();
  }

  String get _bestWeekdayLabel {
    if (h.doneDays.isEmpty) return 'لسه مفيش';
    final counts = List.filled(8, 0);
    for (final k in h.doneDays) {
      counts[DateTime.parse(k).weekday]++;
    }
    var best = 1;
    for (var i = 2; i <= 7; i++) {
      if (counts[i] > counts[best]) best = i;
    }
    return kDayNames[best - 1];
  }
  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _gridScroll.addListener(() {
      if (!_gridScroll.hasClients) return;
      final max = _gridScroll.position.maxScrollExtent;
      setState(() =>
          _scrollFrac = max <= 0 ? 1 : (_gridScroll.offset / max).clamp(0, 1));
    });
  }

  @override
  void dispose() {
    _gridScroll.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await store.saveHabits();
    if (mounted) setState(() {});
  }

  Future<void> _toggleDay(DateTime day) async {
    final becameDone = h.toggleDay(day);
    await store.saveHabits();
    if (!mounted) return;
    setState(() {});
    maybeAutoWallpaper(context, store);
    if (becameDone && dayKey(day) == dayKey(DateTime.now())) {
      if (store.settings.sound) SystemSound.play(SystemSoundType.click);
      HapticFeedback.lightImpact();
    }
  }

  Future<void> _edit() async {
    final result = await Navigator.push<Habit>(
      context,
      MaterialPageRoute(
          builder: (_) => AddHabitScreen(store: store, existing: h)),
    );
    if (result == null) return;
    h
      ..name = result.name
      ..description = result.description
      ..emoji = result.emoji
      ..colorValue = result.colorValue
      ..category = result.category
      ..timesPerDay = result.timesPerDay
      ..freqType = result.freqType
      ..freqDays = result.freqDays
      ..freqCount = result.freqCount
      ..reminderTimes = result.reminderTimes
      ..reminderDays = result.reminderDays
      ..streakSaver = result.streakSaver;
    await _save();
  }

  Future<void> _reminders() async {
    final r = await Navigator.push<(List<String>, List<int>, bool)>(
      context,
      MaterialPageRoute(
        builder: (_) => HabitRemindersScreen(
          times: h.reminderTimes,
          days: h.reminderDays,
          streakSaver: h.streakSaver,
          accent: store.settings.accent,
        ),
      ),
    );
    if (r == null) return;
    h
      ..reminderTimes = r.$1
      ..reminderDays = r.$2
      ..streakSaver = r.$3;
    await _save();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('حذف العادة؟'),
        content: Text('هتحذف «${h.name}» وكل سجلها وملاحظاتها. متأكد؟'),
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
      store.habits.remove(h);
      await store.saveHabits();
      if (!mounted) return;
      final rest = _switcherHabits;
      if (rest.isEmpty) {
        Navigator.pop(context);
      } else {
        setState(() => _current = rest.first);
      }
    }
  }

  Future<void> _noteFor(DateTime day) async {
    final k = dayKey(day);
    final controller = TextEditingController(text: h.notes[k] ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(
            'ملاحظة ${arNum(day.day)} ${kMonthNames[day.month - 1]} ${arNum(day.year)}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'اكتب ملاحظتك عن اليوم ده…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          if ((h.notes[k] ?? '').isNotEmpty)
            TextButton(
              onPressed: () {
                h.notes.remove(k);
                Navigator.pop(context, true);
              },
              child: const Text('مسح الملاحظة'),
            ),
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () {
                final text = controller.text.trim();
                if (text.isEmpty) {
                  h.notes.remove(k);
                } else {
                  h.notes[k] = text;
                }
                Navigator.pop(context, true);
              },
              child: const Text('حفظ')),
        ],
      ),
    );
    if (saved == true) await _save();
  }

  void _analysis() {
    final today = dateOnly(DateTime.now());
    var eligible = 0, doneEligible = 0;
    for (var d = h.createdDate;
        !d.isAfter(today);
        d = d.add(const Duration(days: 1))) {
      if (h.isRestDay(d)) continue;
      eligible++;
      if (h.doneDays.contains(dayKey(d))) doneEligible++;
    }
    final rate = eligible == 0 ? 0 : (doneEligible * 100 / eligible).round();
    var last30Eligible = 0, last30Done = 0;
    for (var i = 0; i < 30; i++) {
      final d = today.subtract(Duration(days: i));
      if (d.isBefore(h.createdDate) || h.isRestDay(d)) continue;
      last30Eligible++;
      if (h.doneDays.contains(dayKey(d))) last30Done++;
    }
    final last30Rate =
        last30Eligible == 0 ? 0 : (last30Done * 100 / last30Eligible).round();
    final monthDone = h.doneDays
        .where((k) => k.startsWith(
            '${today.year}-${today.month.toString().padLeft(2, '0')}'))
        .length;
    final weekdayCounts = List.filled(8, 0);
    for (final k in h.doneDays) {
      weekdayCounts[DateTime.parse(k).weekday]++;
    }
    var bestWeekday = 1;
    for (var i = 2; i <= 7; i++) {
      if (weekdayCounts[i] > weekdayCounts[bestWeekday]) bestWeekday = i;
    }
    final rows = <(String, String)>[
      ('🔥 السلسلة الحالية', '${arNum(h.streak)} يوم'),
      ('🏆 أفضل سلسلة', '${arNum(h.bestStreak)} يوم'),
      ('✅ إجمالي الإنجاز', '${arNum(h.doneDays.length)} يوم'),
      ('🎯 نسبة الإنجاز من بدء التتبّع', '${arNum(rate)}٪'),
      ('📅 آخر ٣٠ يوم', '${arNum(last30Rate)}٪'),
      ('🗓️ الأسبوع الحالي', '${arNum(h.weekDone)}/٧'),
      ('🌙 الشهر الحالي', '${arNum(monthDone)} يوم'),
      (
        '⭐ أفضل يوم في الأسبوع',
        h.doneDays.isEmpty ? 'لسه مفيش' : kDayNames[bestWeekday - 1]
      ),
      ('📝 ملاحظات مكتوبة', arNum(h.notes.length)),
      (
        '🌱 بدء التتبّع',
        '${arNum(h.createdDate.day)} ${kMonthNames[h.createdDate.month - 1]} ${arNum(h.createdDate.year)}'
      ),
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('تحليل كامل · ${h.emoji} ${h.name}',
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  Expanded(
                      child: Text(r.$1, style: const TextStyle(fontSize: 16))),
                  Text(r.$2,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                ]),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _iconBtn(Widget child, VoidCallback onTap, {double size = 56}) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: cardBg(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          alignment: Alignment.center,
          child: child,
        ),
      );

  Widget _chip(String text, {bool tinted = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: tinted
              ? h.color.withValues(alpha: 0.22)
              : (isDark(context)
                  ? const Color(0xFF14181D)
                  : const Color(0xFFE8ECE8)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                color: tinted ? h.color : subText(context),
                fontWeight: FontWeight.w600,
                fontSize: 15)),
      );

  String get _categoryLabel =>
      h.category.replaceAll(RegExp(r'[^\u0600-\u06FF ]'), '').trim();

  @override
  Widget build(BuildContext context) {
    final accent = store.settings.accent;
    final today = dateOnly(DateTime.now());
    final doneToday = h.doneToday;
    final partialToday = h.isPartial(today);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
          children: [
            // Top bar: back (right in RTL), star / archive / trash (left)
            Row(children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.arrow_forward, size: 28),
                ),
              ),
              const Spacer(),
              _iconBtn(
                Icon(h.favorite ? Icons.star : Icons.star_border,
                    size: 27,
                    color: h.favorite ? const Color(0xFFFFD93D) : null),
                () async {
                  h.favorite = !h.favorite;
                  await _save();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(h.favorite
                            ? 'اتضافت للمفضلة ⭐ وهتظهر أول القائمة'
                            : 'اتشالت من المفضلة')));
                  }
                },
              ),
              const SizedBox(width: 10),
              _iconBtn(
                Text(h.archived ? '📤' : '📦',
                    style: const TextStyle(fontSize: 25)),
                () async {
                  h.archived = !h.archived;
                  await _save();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(h.archived
                            ? 'اتأرشفت «${h.name}» ومش هتظهر في اليوم. ترجعها من «العادات المؤرشفة» 📦'
                            : 'رجعت «${h.name}» لقائمة اليوم ✅')));
                  }
                },
              ),
              const SizedBox(width: 10),
              _iconBtn(
                const Icon(Icons.delete_outline, size: 27),
                _delete,
              ),
            ]),
            const SizedBox(height: 14),
            _habitSwitcher(context),
            const SizedBox(height: 18),
            // Name + emoji square
            Row(children: [
              Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  color: h.color.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(22),
                ),
                alignment: Alignment.center,
                child: Text(h.emoji, style: const TextStyle(fontSize: 42)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(h.name,
                        style: const TextStyle(
                            fontSize: 34, fontWeight: FontWeight.w900)),
                    if (h.description.isNotEmpty)
                      Text(h.description,
                          style:
                              TextStyle(color: subText(context), fontSize: 15)),
                    if (h.archived)
                      const Text('📦 مؤرشفة — مش ظاهرة في قائمة اليوم',
                          style: TextStyle(
                              color: Color(0xFFF5B041),
                              fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _chip(h.freqType == 'daily' ? 'يومي' : h.freqLabel, tinted: true),
              if (h.timesPerDay > 1)
                _chip('${arNum(h.timesPerDay)} مرات يوميًا', tinted: true),
              if (_categoryLabel.isNotEmpty) _chip(_categoryLabel),
              if (h.favorite) _chip('⭐ مفضلة'),
            ]),
            const SizedBox(height: 18),
            // Complete button + note / share / bell / edit
            Row(children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => _toggleDay(today),
                  child: Container(
                    height: 64,
                    decoration: BoxDecoration(
                      color:
                          doneToday ? h.color.withValues(alpha: 0.35) : accent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      doneToday
                          ? 'مكتمل ✓ — دوس للإلغاء'
                          : partialToday
                              ? 'إكمال (${arNum(h.countOn(today))}/${arNum(h.timesPerDay)})'
                              : 'وضع علامة مكتمل',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: doneToday ? h.color : const Color(0xFF14240F)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _iconBtn(const Text('📝', style: TextStyle(fontSize: 26)),
                  () => _noteFor(today),
                  size: 64),
              const SizedBox(width: 10),
              _iconBtn(const Icon(Icons.north_east, size: 27),
                  () => showShareCard(context, h, store),
                  size: 64),
              const SizedBox(width: 10),
              _iconBtn(
                  const Text('🔔', style: TextStyle(fontSize: 26)), _reminders,
                  size: 64),
              const SizedBox(width: 10),
              _iconBtn(const Icon(Icons.edit_outlined, size: 27), _edit,
                  size: 64),
            ]),
            const SizedBox(height: 18),
            _statsCard(context),
            const SizedBox(height: 18),
            _recordCard(context),
            const SizedBox(height: 18),
            _calendarCard(context),
            const SizedBox(height: 18),
            GestureDetector(
              onTap: _analysis,
              child: Container(
                height: 62,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(20),
                ),
                alignment: Alignment.center,
                child: Text('تحليل كامل',
                    style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                        color: accent)),
              ),
            ),
          ],
        ),
      ),
    );
  }


  // ---- habit switcher strip: move between habits without going back ----
  Widget _habitSwitcher(BuildContext context) {
    final habits = _switcherHabits;
    if (habits.length < 2) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('عاداتي (${arNum(habits.length)}) — دوس للتنقل',
          style: TextStyle(
              color: subText(context),
              fontSize: 14,
              fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      SizedBox(
        height: 64,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: habits.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final habit = habits[i];
            final selected = habit == h;
            return GestureDetector(
              onTap: () => setState(() => _current = habit),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: selected
                      ? habit.color.withValues(alpha: 0.25)
                      : cardBg(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: selected
                        ? habit.color
                        : Theme.of(context).dividerColor,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(habit.emoji, style: const TextStyle(fontSize: 26)),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          '${habit.favorite ? '⭐ ' : ''}${habit.name}',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: selected
                                  ? FontWeight.w900
                                  : FontWeight.w600)),
                      Text('🔥 ${arNum(habit.streak)} يوم',
                          style: TextStyle(
                              color: subText(context), fontSize: 13)),
                    ],
                  ),
                  if (habit.doneToday) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.check_circle, color: habit.color, size: 22),
                  ],
                ]),
              ),
            );
          },
        ),
      ),
    ]);
  }

  // ---- more details: streaks, rate, totals, best weekday, notes ----
  Widget _statsCard(BuildContext context) {
    final noteEntries = h.notes.entries
        .where((e) => e.value.trim().isNotEmpty)
        .toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    Widget stat(String emoji, String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: isDark(context)
                  ? const Color(0xFF14181D)
                  : const Color(0xFFE8ECE8),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$emoji $label',
                      style:
                          TextStyle(color: subText(context), fontSize: 13)),
                  const SizedBox(height: 4),
                  Text(value,
                      style: const TextStyle(
                          fontSize: 19, fontWeight: FontWeight.w900)),
                ]),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('تفاصيل العادة',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        Row(children: [
          stat('🔥', 'السلسلة الحالية', '${arNum(h.streak)} يوم'),
          const SizedBox(width: 10),
          stat('🏆', 'أفضل سلسلة', '${arNum(h.bestStreak)} يوم'),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          stat('🎯', 'نسبة الإنجاز', '${arNum(_completionRate)}٪'),
          const SizedBox(width: 10),
          stat('✅', 'إجمالي الإنجاز', '${arNum(h.doneDays.length)} يوم'),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          stat('⭐', 'أفضل يوم', _bestWeekdayLabel),
          const SizedBox(width: 10),
          stat('📝', 'ملاحظات', arNum(noteEntries.length)),
        ]),
        if (noteEntries.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('آخر الملاحظات',
              style: TextStyle(
                  color: subText(context), fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          for (final e in noteEntries.take(3))
            GestureDetector(
              onTap: () => _noteFor(DateTime.parse(e.key)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Text('📝', style: const TextStyle(fontSize: 16)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(e.value,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  Text(
                      '${arNum(DateTime.parse(e.key).day)} ${kMonthNames[DateTime.parse(e.key).month - 1]}',
                      style: TextStyle(color: subText(context), fontSize: 13)),
                ]),
              ),
            ),
        ],
      ]),
    );
  }

  // ---- «السجل» contribution grid, spaced cells like the screenshot ----
  Widget _recordCard(BuildContext context) {
    final today = dateOnly(DateTime.now());
    const weeks = 26;
    const cell = 22.0, gap = 8.0;
    final thisMonday = today.subtract(Duration(days: today.weekday - 1));
    final start = thisMonday.subtract(const Duration(days: 7 * (weeks - 1)));

    Widget dayCell(DateTime day) {
      final done = h.doneDays.contains(dayKey(day));
      final partial = h.isPartial(day);
      final future = day.isAfter(today);
      final before = day.isBefore(h.createdDate);
      final rest = h.isRestDay(day) && !done;
      final missed = !future &&
          !before &&
          !done &&
          !partial &&
          !rest &&
          day.isBefore(today);
      final hasNote = (h.notes[dayKey(day)] ?? '').isNotEmpty;
      Color bg;
      if (done) {
        bg = h.color;
      } else if (partial) {
        bg = h.color.withValues(alpha: 0.45);
      } else if (future || before) {
        bg =
            isDark(context) ? const Color(0xFF1E242C) : const Color(0xFFE9EDE9);
      } else {
        bg =
            isDark(context) ? const Color(0xFF262C34) : const Color(0xFFDFE5DF);
      }
      return GestureDetector(
        onTap: future ? null : () => _toggleDay(day),
        onLongPress: future ? null : () => _noteFor(day),
        child: Container(
          width: cell,
          height: cell,
          margin: const EdgeInsets.only(bottom: gap),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: day == today && store.settings.highlightToday
                ? Border.all(color: h.color, width: 2.2)
                : null,
          ),
          child: Stack(children: [
            if (missed)
              const Positioned.fill(
                child: CustomPaint(painter: _SlashPainter()),
              ),
            if (rest)
              Center(
                  child: Container(
                      width: 10, height: 2.4, color: subText(context))),
            if (hasNote)
              Positioned(
                top: 2,
                left: 2,
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: const BoxDecoration(
                      color: Color(0xFF14240F), shape: BoxShape.circle),
                ),
              ),
          ]),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: cardBg(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('السجل',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Weekday letters on the left, like the screenshot
                Column(children: [
                  const SizedBox(height: 24),
                  for (var d = 0; d < 7; d++)
                    SizedBox(
                      height: cell + gap,
                      child: Text(kDayLetters[d],
                          style:
                              TextStyle(fontSize: 13, color: subText(context))),
                    ),
                ]),
                const SizedBox(width: 10),
                Expanded(
                  child: SingleChildScrollView(
                    controller: _gridScroll,
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 24,
                          width: weeks * (cell + gap),
                          child: Stack(children: [
                            for (var w = 0; w < weeks; w++)
                              if (w == 0 ||
                                  start.add(Duration(days: w * 7)).month !=
                                      start
                                          .add(Duration(days: (w - 1) * 7))
                                          .month)
                                Positioned(
                                  left: w * (cell + gap),
                                  child: Text(
                                      kMonthNames[start
                                              .add(Duration(days: w * 7))
                                              .month -
                                          1],
                                      style: TextStyle(
                                          fontSize: 13,
                                          color: subText(context))),
                                ),
                          ]),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var w = 0; w < weeks; w++)
                              Padding(
                                padding: const EdgeInsets.only(right: gap),
                                child: Column(children: [
                                  for (var d = 0; d < 7; d++)
                                    dayCell(
                                        start.add(Duration(days: w * 7 + d))),
                                ]),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          // Scroll indicator
          LayoutBuilder(builder: (context, constraints) {
            final trackW = constraints.maxWidth;
            const segW = 90.0;
            return Container(
              height: 4,
              decoration: BoxDecoration(
                color: isDark(context)
                    ? const Color(0xFF262C34)
                    : const Color(0xFFDFE5DF),
                borderRadius: BorderRadius.circular(2),
              ),
              child: Stack(children: [
                Positioned(
                  right: (trackW - segW) * (1 - _scrollFrac),
                  child: Container(
                    width: segW,
                    height: 4,
                    decoration: BoxDecoration(
                      color: h.color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ]),
            );
          }),
          const SizedBox(height: 14),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text('أقل', style: TextStyle(color: subText(context))),
                const SizedBox(width: 7),
                for (final a in [0.18, 0.38, 0.58, 0.8, 1.0])
                  Container(
                    width: 17,
                    height: 17,
                    margin: const EdgeInsets.only(left: 5),
                    decoration: BoxDecoration(
                      color: h.color.withValues(alpha: a),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                const SizedBox(width: 2),
                Text('المزيد', style: TextStyle(color: subText(context))),
              ]),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 17,
                  height: 17,
                  decoration: BoxDecoration(
                    color: isDark(context)
                        ? const Color(0xFF262C34)
                        : const Color(0xFFDFE5DF),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const CustomPaint(painter: _SlashPainter()),
                ),
                const SizedBox(width: 7),
                Text('فائت', style: TextStyle(color: subText(context))),
              ]),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 14, height: 2.6, color: subText(context)),
                const SizedBox(width: 7),
                Text('يوم راحة', style: TextStyle(color: subText(context))),
              ]),
            ],
          ),
          const SizedBox(height: 8),
          Text('دوس على أي يوم للتعليم أو الإلغاء، ودوس مطوّل لملاحظة اليوم.',
              style: TextStyle(color: subText(context), fontSize: 13)),
        ],
      ),
    );
  }

  // ---- Month calendar, Sunday-first like the screenshot ----
  Widget _calendarCard(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final year = _month.year, month = _month.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final first = DateTime(year, month, 1);
    // Sunday-first offset: Sun=0 .. Sat=6 (weekday Mon=1..Sun=7)
    final offset = first.weekday % 7;
    final canNext = !(year == today.year && month == today.month);
    const sunFirst = [
      'الأحد',
      'السبت',
      'الجمعة',
      'الخميس',
      'الأربعاء',
      'الثلاثاء',
      'الاثنين'
    ];

    Widget legendItem(Widget swatch, String label) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          swatch,
          const SizedBox(width: 7),
          Text(label, style: TextStyle(color: subText(context))),
        ]);
    Widget swatch(Color c,
            {bool slash = false, bool outline = false, bool dot = false}) =>
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(6),
            border: outline ? Border.all(color: h.color, width: 2.2) : null,
          ),
          child: Stack(children: [
            if (slash)
              const Positioned.fill(
                  child: CustomPaint(painter: _SlashPainter())),
            if (dot)
              Positioned(
                top: 2,
                left: 2,
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: const BoxDecoration(
                      color: Color(0xFF14240F), shape: BoxShape.circle),
                ),
              ),
          ]),
        );
    final emptyCell =
        isDark(context) ? const Color(0xFF262C34) : const Color(0xFFDFE5DF);

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: cardBg(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Text('${kMonthNames[month - 1]} ${arNum(year)}',
                style:
                    const TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
            const Spacer(),
            _iconBtn(const Icon(Icons.chevron_right, size: 26), () {
              setState(() => _month = DateTime(year, month - 1));
            }, size: 50),
            const SizedBox(width: 10),
            Opacity(
              opacity: canNext ? 1 : 0.35,
              child: _iconBtn(const Icon(Icons.chevron_left, size: 26), () {
                if (canNext) {
                  setState(() => _month = DateTime(year, month + 1));
                }
              }, size: 50),
            ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            for (final name in sunFirst)
              Expanded(
                child: Text(name,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: subText(context), fontSize: 14)),
              ),
          ]),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: offset + daysInMonth,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 9,
              crossAxisSpacing: 9,
              childAspectRatio: 0.92,
            ),
            itemBuilder: (context, i) {
              if (i < offset) return const SizedBox.shrink();
              final day = DateTime(year, month, i - offset + 1);
              final done = h.doneDays.contains(dayKey(day));
              final partial = h.isPartial(day);
              final future = day.isAfter(today);
              final before = day.isBefore(h.createdDate);
              final rest = h.isRestDay(day) && !done;
              final missed = !future &&
                  !before &&
                  !done &&
                  !partial &&
                  !rest &&
                  day.isBefore(today);
              final hasNote = (h.notes[dayKey(day)] ?? '').isNotEmpty;
              Color? bg;
              Color fg = subText(context);
              if (done) {
                bg = h.color;
                fg = const Color(0xFF14240F);
              } else if (partial) {
                bg = h.color.withValues(alpha: 0.45);
                fg = isDark(context) ? Colors.white : const Color(0xFF14240F);
              } else if (future) {
                bg = null;
              } else if (before) {
                bg = isDark(context)
                    ? const Color(0xFF1A1F26)
                    : const Color(0xFFEDEFED);
              } else {
                bg = emptyCell;
              }
              return GestureDetector(
                onTap: future ? null : () => _toggleDay(day),
                onLongPress: future ? null : () => _noteFor(day),
                child: Container(
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(14),
                    border: day == today && store.settings.highlightToday
                        ? Border.all(color: h.color, width: 2.6)
                        : null,
                  ),
                  child: Stack(children: [
                    Center(
                      child: Text(arNum(day.day),
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: fg)),
                    ),
                    if (missed)
                      const Positioned.fill(
                          child: CustomPaint(painter: _SlashPainter())),
                    if (rest && !future)
                      Positioned(
                        bottom: 7,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Container(
                              width: 13, height: 2.6, color: subText(context)),
                        ),
                      ),
                    if (hasNote)
                      Positioned(
                        top: 5,
                        left: 5,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: done ? const Color(0xFF14240F) : h.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ]),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 18, runSpacing: 10, children: [
            legendItem(swatch(h.color), 'تم'),
            legendItem(swatch(h.color.withValues(alpha: 0.45)), 'جزئي'),
            legendItem(swatch(emptyCell, slash: true), 'فائت'),
            legendItem(
                SizedBox(
                  width: 18,
                  height: 18,
                  child: Center(
                      child: Container(
                          width: 14, height: 2.6, color: subText(context))),
                ),
                'يوم راحة'),
            legendItem(
                swatch(isDark(context)
                    ? const Color(0xFF1A1F26)
                    : const Color(0xFFEDEFED)),
                'قبل بدء التتبّع'),
            legendItem(swatch(h.color, dot: true), 'يحتوي على ملاحظة'),
            legendItem(swatch(emptyCell, outline: true), 'اليوم'),
          ]),
        ],
      ),
    );
  }
}

class _SlashPainter extends CustomPainter {
  const _SlashPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF7A8494)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.22, size.height * 0.78),
      Offset(size.width * 0.78, size.height * 0.22),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      runUpdateCheck(context);
      maybeAutoWallpaper(context, widget.store);
    });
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
          builder: (_) =>
              AddHabitScreen(store: widget.store, existing: existing)),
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
        ..timesPerDay = result.timesPerDay
        ..freqType = result.freqType
        ..freqDays = result.freqDays
        ..freqCount = result.freqCount
        ..reminderTimes = result.reminderTimes
        ..reminderDays = result.reminderDays
        ..streakSaver = result.streakSaver;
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
    var habits = widget.store.activeHabits
        .where((h) => h.name.contains(_query))
        .toList();
    if (_sort == 0) {
      final order = {for (var i = 0; i < habits.length; i++) habits[i]: i};
      habits.sort((a, b) {
        if (a.favorite != b.favorite) return a.favorite ? -1 : 1;
        final c = a.category.compareTo(b.category);
        if (c != 0) return c;
        return order[a]!.compareTo(order[b]!);
      });
    }
    if (_sort == 1) habits.sort((a, b) => b.streak.compareTo(a.streak));
    if (_sort == 2) habits.sort((a, b) => a.name.compareTo(b.name));

    Widget iconBtn(IconData icon, VoidCallback onTap, {bool filled = false}) =>
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 48,
            height: 48,
            margin: const EdgeInsets.only(left: 8),
            decoration: BoxDecoration(
              color: filled ? accent : cardBg(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Icon(icon, color: filled ? const Color(0xFF14240F) : null),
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
                content: Text([
              'الترتيب: اليدوي',
              'الترتيب: الأطول سلسلة',
              'الترتيب: الاسم'
            ][_sort])));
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
        if (widget.store.archivedHabits.isNotEmpty)
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => ArchivedScreen(store: widget.store)),
            ),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardBg(context),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Row(children: [
                const Text('📦', style: TextStyle(fontSize: 22)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                      'العادات المؤرشفة (${widget.store.archivedHabits.length})',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600)),
                ),
                Icon(Icons.chevron_left, color: subText(context)),
              ]),
            ),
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
  late int _color =
      widget.existing?.colorValue ?? kHabitColors.first.toARGB32();
  late String _emoji = widget.existing?.emoji ?? '⭐';
  late String _category = widget.existing?.category ?? '';
  late int _times = widget.existing?.timesPerDay ?? 1;
  late String _freqType = widget.existing?.freqType ?? 'daily';
  late List<int> _freqDays = List.of(widget.existing?.freqDays ?? []);
  late int _freqCount = widget.existing?.freqCount ?? 1;
  late List<String> _reminderTimes =
      List.of(widget.existing?.reminderTimes ?? []);
  late List<int> _reminderDays = List.of(widget.existing?.reminderDays ?? []);
  late bool _streakSaver = widget.existing?.streakSaver ?? false;

  String get _freqLabel => Habit(
        name: 'x',
        timesPerDay: _times,
        freqType: _freqType,
        freqDays: _freqDays,
        freqCount: _freqCount,
      ).freqLabel;

  Habit get _preview => Habit(
        name: _name.text.trim().isEmpty ? 'سقاية النباتات' : _name.text.trim(),
        description: _desc.text.trim(),
        emoji: _emoji,
        colorValue: _color,
        category: _category,
        timesPerDay: _times,
        freqType: _freqType,
        freqDays: List.of(_freqDays),
        freqCount: _freqCount,
        reminderTimes: List.of(_reminderTimes),
        reminderDays: List.of(_reminderDays),
        streakSaver: _streakSaver,
      );

  InputDecoration _field(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: cardBg(context),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Theme.of(context).dividerColor)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Theme.of(context).dividerColor)),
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
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () async {
                final t = await Navigator.push<HabitTemplate>(
                  context,
                  MaterialPageRoute(builder: (_) => const TemplatesScreen()),
                );
                if (t == null) return;
                setState(() {
                  _name.text = t.name;
                  _desc.text = t.description;
                  _emoji = t.emoji;
                  _color = t.colorValue;
                  _category = t.category;
                  _freqType = t.freqType;
                  _freqDays = List.of(t.freqDays);
                  _freqCount = t.freqCount;
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: Text('ابدأ من قالب',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: accent)),
              ),
            ),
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
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final c in kHabitColors)
                  GestureDetector(
                    onTap: () => setState(() => _color = c.toARGB32()),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: _color == c.toARGB32()
                            ? Border.all(color: c, width: 3)
                            : null,
                      ),
                      child: _color == c.toARGB32()
                          ? const Icon(Icons.check, color: Color(0xFF14240F))
                          : null,
                    ),
                  ),
                GestureDetector(
                  onTap: () async {
                    final picked =
                        await showCustomColorPicker(context, Color(_color));
                    if (picked != null) {
                      setState(() => _color = picked.toARGB32());
                    }
                  },
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: SweepGradient(colors: [
                        Colors.red,
                        Colors.yellow,
                        Colors.green,
                        Colors.cyan,
                        Colors.blue,
                        Colors.purple,
                        Colors.red,
                      ]),
                    ),
                    child: const Icon(Icons.add, color: Colors.white),
                  ),
                ),
              ],
            ),
            Row(children: [
              Expanded(child: sectionTitle(context, 'أيقونة')),
              TextButton(
                onPressed: () async {
                  final picked = await Navigator.push<String>(
                    context,
                    MaterialPageRoute(builder: (_) => const MoreIconsScreen()),
                  );
                  if (picked != null && picked.isNotEmpty) {
                    setState(() => _emoji = picked);
                  }
                },
                child: Text('الكل ‹',
                    style:
                        TextStyle(color: accent, fontWeight: FontWeight.bold)),
              ),
            ]),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final e in kEmojis)
                  GestureDetector(
                    onTap: () => setState(() => _emoji = e),
                    child: Container(
                      width: 56,
                      height: 56,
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
            Row(children: [
              Expanded(child: sectionTitle(context, 'الفئات')),
              TextButton(
                onPressed: () async {
                  final created = await showCreateCategory(context);
                  if (created != null) {
                    widget.store.settings.categories.add(created);
                    await widget.store.saveSettings();
                    setState(() => _category = created);
                  }
                },
                child: Text('إنشاء جديد ‹',
                    style:
                        TextStyle(color: accent, fontWeight: FontWeight.bold)),
              ),
            ]),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cat in widget.store.settings.categories)
                  GestureDetector(
                    onTap: () =>
                        setState(() => _category = _category == cat ? '' : cat),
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
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            EditCategoriesScreen(store: widget.store)),
                  );
                  setState(() {});
                },
                child: Text('تعديل الفئات ‹',
                    style:
                        TextStyle(color: accent, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 8),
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
                  subtitle: Text(_freqLabel),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () async {
                    final r = await showFrequencySheet(
                        context, _freqType, _freqDays, _freqCount, accent);
                    if (r != null) {
                      setState(() {
                        _freqType = r.$1;
                        _freqDays = r.$2;
                        _freqCount = r.$3;
                      });
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Text('🎯', style: TextStyle(fontSize: 22)),
                  title: const Text('مرات في اليوم'),
                  subtitle: Text(
                      _times == 1 ? 'مرة واحدة يوميًا' : '$_times مرات يوميًا'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                        icon: const Icon(Icons.remove),
                        onPressed: () => setState(
                            () => _times = _times > 1 ? _times - 1 : 1)),
                    Text('$_times',
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold)),
                    IconButton(
                        icon: const Icon(Icons.add),
                        onPressed: () => setState(() => _times++)),
                  ]),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Text('🔔', style: TextStyle(fontSize: 22)),
                  title: const Text('التذكيرات'),
                  subtitle: Text(_reminderTimes.isEmpty
                      ? 'لا شيء'
                      : '${_reminderTimes.length} وقت: ${_reminderTimes.join('، ')}'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () async {
                    final r =
                        await Navigator.push<(List<String>, List<int>, bool)>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => HabitRemindersScreen(
                          times: _reminderTimes,
                          days: _reminderDays,
                          streakSaver: _streakSaver,
                          accent: accent,
                        ),
                      ),
                    );
                    if (r != null) {
                      setState(() {
                        _reminderTimes = r.$1;
                        _reminderDays = r.$2;
                        _streakSaver = r.$3;
                      });
                    }
                  },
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
      ('🧵', '${store.activeHabits.length}', 'العادات النشطة'),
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
                    border: Border.all(color: Theme.of(context).dividerColor),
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
        for (final h in store.activeHabits)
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
                width: 52,
                height: 52,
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
                width: 56,
                height: 56,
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


// ---------- Growing plant (Journey) ----------
// 10 stages tied to the existing level system: stage = min(level, 10),
// level = xp ~/ 100 + 1, so stage N starts at (N-1)*100 XP and the
// plant is fully grown at 900 XP. Growth inside a stage interpolates
// continuously with XP, so the plant visibly grows between stages too.
const kPlantStages = [
  'بذرة عادية',
  'برعم طالع من البذرة',
  'شتلة صغيرة بورقتين',
  'نبتة صغيرة بساق أطول',
  'نبتة بفروع وورق أكتر',
  'شجيرة خضرا',
  'شجرة صغيرة بجذع واضح',
  'شجرة متوسطة بفروع كتير',
  'شجرة كبيرة',
  'شجرة مكتملة النمو بثمار وورد',
];

String plantStageSentence(int stage, String name) {
  final n = name.trim().isEmpty ? 'نبتتك' : 'نبتتك ($name)';
  return switch (stage) {
    2 => '🌱 مبروك! $n طلّعت برعم صغير من البذرة وبدأت رحلتها.',
    3 => '🌿 مبروك! $n بقت شتلة صغيرة وفتحت أول ورقتين.',
    4 => '🪴 مبروك! ساق $n طالت وبقت نبتة صغيرة واقفة بثقة.',
    5 => '🍃 مبروك! $n طلّعت فروع وورق أكتر وبقت أخضر وأقوى.',
    6 => '🌳 مبروك! $n كبرت وبقت شجيرة خضرا مليانة حياة.',
    7 => '🌲 مبروك! $n بقت شجرة صغيرة بجذع واضح وفروع طالعة لفوق.',
    8 => '🌳 مبروك! $n بقت شجرة متوسطة بفروع كتير وظل جميل.',
    9 => '🌲 مبروك! $n كبرت وبقت شجرة كبيرة تفتخر بيها.',
    10 => '🌸🍎 مبروك! $n اكتمل نموها وبقت شجرة كبيرة بثمار وورد. رحلة عظيمة!',
    _ => '🌱 $n بتكبر مع كل عادة بتنجزها.',
  };
}

int plantStageForXp(int xp) => math.min(xp ~/ 100 + 1, 10);

class PlantPainter extends CustomPainter {
  const PlantPainter({required this.growth, required this.accent});
  final double growth; // 0..1 continuous
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final g = growth.clamp(0.0, 1.0);
    final cx = size.width / 2;
    final groundY = size.height - 26;
    final trunkColor = Color.lerp(
        const Color(0xFF7CB342), const Color(0xFF6D4C41), (g * 1.6).clamp(0, 1))!;
    final leafDark = Color.lerp(accent, const Color(0xFF2E7D32), 0.55)!;
    final leafLight = Color.lerp(accent, const Color(0xFFAED581), 0.35)!;

    // Ground + soil mound
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(cx, groundY + 8),
            width: size.width * 0.72,
            height: 26),
        Paint()..color = const Color(0xFF3E2723).withValues(alpha: 0.55));
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(cx, groundY + 2), width: 120, height: 30),
        Paint()..color = const Color(0xFF5D4037));
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(cx, groundY - 2), width: 92, height: 20),
        Paint()..color = const Color(0xFF795548));

    // Seed: always at the base early on, fades as the trunk takes over.
    final seedAlpha = (1 - (g - 0.18) / 0.22).clamp(0.0, 1.0);
    if (seedAlpha > 0) {
      final seedPaint = Paint()
        ..color = const Color(0xFFD7A86E).withValues(alpha: seedAlpha);
      canvas.save();
      canvas.translate(cx, groundY - 6);
      canvas.rotate(-0.5);
      canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 22, height: 30),
          seedPaint);
      canvas.drawOval(
          Rect.fromCenter(
              center: const Offset(-3, -5), width: 8, height: 14),
          Paint()
            ..color = const Color(0xFFF0D3A0).withValues(alpha: seedAlpha));
      // Crack opening as the sprout is about to emerge (end of stage 1).
      final crack = ((g - 0.05) / 0.08).clamp(0.0, 1.0);
      if (crack > 0) {
        canvas.drawLine(
            Offset(0, -13),
            Offset(3 * crack, -13 + 16 * crack),
            Paint()
              ..color = const Color(0xFF8D6E63).withValues(alpha: seedAlpha)
              ..strokeWidth = 2
              ..strokeCap = StrokeCap.round);
      }
      canvas.restore();
    }

    if (g <= 0.02) return;

    // Stem / trunk: height and thickness grow continuously.
    final stemH = ui.lerpDouble(6, size.height - 78, math.pow(g, 0.8).toDouble())!;
    final topY = groundY - 8 - stemH;
    final trunkW = ui.lerpDouble(3, 17, g)!;
    final sway = math.sin(g * 5) * 4 * g;
    final trunkPath = Path()
      ..moveTo(cx - trunkW / 2, groundY)
      ..quadraticBezierTo(cx - trunkW / 3, groundY - stemH * 0.55,
          cx + sway - trunkW * 0.22, topY)
      ..lineTo(cx + sway + trunkW * 0.22, topY)
      ..quadraticBezierTo(
          cx + trunkW / 3, groundY - stemH * 0.55, cx + trunkW / 2, groundY)
      ..close();
    canvas.drawPath(trunkPath, Paint()..color = trunkColor);
    if (g > 0.45) {
      // Bark lines
      final bark = Paint()
        ..color = const Color(0xFF4E342E).withValues(alpha: 0.5)
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke;
      for (final f in [-0.22, 0.05, 0.28]) {
        canvas.drawLine(Offset(cx + trunkW * f, groundY - 4),
            Offset(cx + sway + trunkW * f * 0.5, topY + stemH * 0.25), bark);
      }
    }

    void leaf(Offset at, double len, double angle, Color color) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(angle);
      final p = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(len * 0.45, -len * 0.42, len, 0)
        ..quadraticBezierTo(len * 0.45, len * 0.42, 0, 0)
        ..close();
      canvas.drawPath(p, Paint()..color = color);
      canvas.drawLine(
          Offset.zero,
          Offset(len * 0.92, 0),
          Paint()
            ..color = leafDark.withValues(alpha: 0.6)
            ..strokeWidth = 1.2);
      canvas.restore();
    }

    void branch(Offset from, double len, double angle, double width) {
      final end = from + Offset(math.cos(angle) * len, math.sin(angle) * len);
      canvas.drawLine(
          from,
          end,
          Paint()
            ..color = trunkColor
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round);
    }

    final top = Offset(cx + sway, topY);

    // Young plant leaves (stages 2-5): pairs along the stem, growing in.
    if (g < 0.62) {
      final pairs = 1 + (g * 7).floor();
      for (var i = 0; i < pairs; i++) {
        final t = pairs == 1 ? 1.0 : 0.35 + 0.65 * i / (pairs - 1);
        final at = Offset(cx + sway * t, groundY - 8 - stemH * t);
        final len = ui.lerpDouble(13, 44, g)! * (0.65 + 0.35 * t);
        leaf(at, len, -2.55 + 0.25 * math.sin(i * 1.7),
            i.isEven ? leafLight : leafDark);
        leaf(at, len, -0.6 - 0.25 * math.cos(i * 1.3),
            i.isEven ? leafDark : leafLight);
      }
      // Sprout tip
      leaf(top, ui.lerpDouble(10, 30, g)!, -1.85, leafLight);
      leaf(top, ui.lerpDouble(10, 30, g)!, -1.3, leafDark);
    }

    // Branches (stage 5+)
    if (g > 0.38) {
      final n = 2 + ((g - 0.38) * 10).floor();
      for (var i = 0; i < n; i++) {
        final t = 0.45 + 0.5 * (n == 1 ? 1 : i / (n - 1));
        final from = Offset(cx + sway * t, groundY - 8 - stemH * t);
        final side = i.isEven ? 1 : -1;
        final len = ui.lerpDouble(18, 74, g)! * (1.05 - 0.45 * t);
        branch(from, len, side > 0 ? -0.65 : math.pi + 0.65,
            ui.lerpDouble(2.5, 6, g)!);
      }
    }

    // Canopy (stage 6+): overlapping circles that swell with growth.
    if (g > 0.5) {
      final cg = ((g - 0.5) / 0.5).clamp(0.0, 1.0);
      final canopyC = Offset(cx + sway, topY - 6 - 26 * cg);
      final R = ui.lerpDouble(26, 82, cg)!;
      final blobs = <(double, double, double, Color)>[
        (0, -0.35, 0.78, leafDark),
        (-0.62, 0.05, 0.62, leafDark),
        (0.62, 0.05, 0.62, leafDark),
        (-0.35, -0.55, 0.55, leafLight),
        (0.38, -0.5, 0.55, leafLight),
        (0, 0.12, 0.7, Color.lerp(leafDark, leafLight, 0.45)!),
        (-0.75, -0.3, 0.42, leafLight),
        (0.75, -0.3, 0.42, leafLight),
      ];
      for (final (dx, dy, r, color) in blobs) {
        canvas.drawCircle(
            canopyC + Offset(dx * R, dy * R), r * R, Paint()..color = color);
      }
      // Leaf speckles
      final rnd = math.Random(7);
      for (var i = 0; i < 46; i++) {
        final a = rnd.nextDouble() * math.pi * 2;
        final d = math.sqrt(rnd.nextDouble()) * R * 0.95;
        final at = canopyC + Offset(math.cos(a) * d, math.sin(a) * d * 0.82 - R * 0.12);
        canvas.drawCircle(
            at,
            2.2 + rnd.nextDouble() * 2.6,
            Paint()
              ..color = (i.isEven ? leafLight : leafDark)
                  .withValues(alpha: 0.55));
      }
      // Fruits + flowers (stages 9-10, full at 10)
      final fruit = ((g - 0.82) / 0.18).clamp(0.0, 1.0);
      if (fruit > 0) {
        final rnd2 = math.Random(21);
        final count = (fruit * 14).round();
        for (var i = 0; i < count; i++) {
          final a = rnd2.nextDouble() * math.pi * 2;
          final d = (0.35 + rnd2.nextDouble() * 0.6) * R;
          final at =
              canopyC + Offset(math.cos(a) * d, math.sin(a) * d * 0.8 - R * 0.1);
          if (i.isEven) {
            canvas.drawCircle(at, 5.5 * fruit + 1.5,
                Paint()..color = const Color(0xFFE53935));
            canvas.drawCircle(at + const Offset(-1.6, -1.6), 1.8,
                Paint()..color = Colors.white.withValues(alpha: 0.7));
          } else {
            for (var k = 0; k < 5; k++) {
              final pa = k * math.pi * 2 / 5;
              canvas.drawCircle(
                  at + Offset(math.cos(pa) * 4, math.sin(pa) * 4),
                  3.4 * fruit + 1,
                  Paint()..color = const Color(0xFFF8BBD0));
            }
            canvas.drawCircle(
                at, 2.4, Paint()..color = const Color(0xFFFFD54F));
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant PlantPainter old) =>
      old.growth != growth || old.accent != accent;
}

class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key, required this.store});
  final Store store;
  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  int _tab = 0;
  bool _celebrating = false;

  int get _xp {
    final unlocked =
        computeAchievements(widget.store).where((a) => a.done).length;
    return widget.store.totalCompletions * 10 + unlocked * 25;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPlantStage());
  }

  Future<void> _checkPlantStage() async {
    if (!mounted || _celebrating) return;
    final store = widget.store;
    final stage = plantStageForXp(_xp);
    final last = store.settings.plantLastStage;
    if (last == 0) {
      // First time the plant exists: baseline silently, no fake celebration
      // even if existing XP already puts him above stage 1.
      store.settings.plantLastStage = stage;
      await store.saveSettings();
      return;
    }
    if (stage > last) {
      _celebrating = true;
      store.settings.plantLastStage = stage;
      await store.saveSettings();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('نبتتك كبرت! 🎉'),
          content: Text(
              '${plantStageSentence(stage, store.settings.plantName)}\n\nالمرحلة ${arNum(stage)} من ${arNum(10)}: ${kPlantStages[stage - 1]}'),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('عااش 🌳')),
          ],
        ),
      );
      _celebrating = false;
    } else if (stage < last) {
      store.settings.plantLastStage = stage;
      await store.saveSettings();
    }
  }

  Future<void> _editPlantName() async {
    final store = widget.store;
    final controller = TextEditingController(text: store.settings.plantName);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('سمّي نبتتك 🌱'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 24,
          decoration: const InputDecoration(
              hintText: 'اكتب اسمها هنا', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('حفظ')),
        ],
      ),
    );
    if (name != null) {
      store.settings.plantName = name;
      await store.saveSettings();
      if (mounted) setState(() {});
    }
  }

  Widget _plantCard(BuildContext context, int xp) {
    final store = widget.store;
    final accent = store.settings.accent;
    final stage = plantStageForXp(xp);
    final growth = (xp / 900).clamp(0.0, 1.0);
    final name = store.settings.plantName.trim();
    final remaining = stage >= 10 ? 0 : stage * 100 - xp;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
      decoration: BoxDecoration(
        color: cardBg(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: growth),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, value, __) => CustomPaint(
              size: const Size(double.infinity, 250),
              painter: PlantPainter(growth: value, accent: accent),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(name.isEmpty ? 'سمّي نبتتك 🌱' : '🌱 $name',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w900)),
              ),
              IconButton(
                onPressed: _editPlantName,
                icon: Icon(Icons.edit_outlined, color: accent, size: 20),
                tooltip: 'تسمية النبتة',
              ),
            ],
          ),
          Text(
              'المرحلة ${arNum(stage)} من ${arNum(10)} · ${kPlantStages[stage - 1]}',
              textAlign: TextAlign.center,
              style: TextStyle(color: accent, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: stage >= 10 ? 1 : (xp % 100) / 100,
              minHeight: 10,
              backgroundColor: Theme.of(context).dividerColor,
              color: accent,
            ),
          ),
          const SizedBox(height: 8),
          Text(
              stage >= 10
                  ? 'اكتمل نموها 🌳 كل عادة جديدة بتخليها أجمل.'
                  : 'فاضل ${arNum(remaining)} XP على المرحلة الجاية: ${kPlantStages[stage]}',
              textAlign: TextAlign.center,
              style: TextStyle(color: subText(context))),
        ],
      ),
    );
  }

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
          _plantCard(context, xp),
          const SizedBox(height: 16),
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
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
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
                      child:
                          Text(a.emoji, style: const TextStyle(fontSize: 24)),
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
    for (final h in store.activeHabits) {
      weekDone += h.weekDone;
    }
    final weekTarget = store.activeHabits.length * 7;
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
              Expanded(
                  child:
                      _miniStat(context, '✅', '$weekDone', 'الأيام المنجزة')),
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
                      '${store.activeHabits.map((h) => '${h.emoji} ${h.name}: ${h.weekDone}/7').join('\n')}'),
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
            subtitle:
                const Text('احصل على تنبيه مساء الأحد لمراجعة كيف سار أسبوعك.'),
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

  Widget _miniStat(
      BuildContext context, String emoji, String value, String label) {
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
          _tile(
              context,
              '🎨',
              'الثيم',
              s.themeMode == 'dark'
                  ? 'داكن'
                  : s.themeMode == 'light'
                      ? 'فاتح'
                      : 'النظام', () {
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => ThemeScreen(store: store)));
          }),
          _tile(context, '🖼️', 'خلفية شاشة القفل',
              'عاداتك على شاشة القفل، فوق خلفية تختارها.', () {
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => WallpaperScreen(store: store)));
          }),
          _tile(context, '🔔', 'التذكيرات', 'إدارة الإشعارات لكل عاداتك', () {
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => RemindersScreen(store: store)));
          }),
          _tile(
              context,
              '🧩',
              'ويدجت عادة واحدة',
              s.smallWidgetHabit.isEmpty
                  ? 'بتعرض أول عادة عندك، دوس عشان تختار عادة معينة'
                  : 'بتعرض: ${s.smallWidgetHabit}', () {
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => SmallWidgetHabitScreen(store: store)));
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
              const Text(
                  'التصدير بينسخ بياناتك للحافظة. الاستيراد: الصق JSON تحت ودوس استيراد.'),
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
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم الاستيراد بنجاح ✅')));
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

class SmallWidgetHabitScreen extends StatelessWidget {
  const SmallWidgetHabitScreen({super.key, required this.store});
  final Store store;

  Future<void> _choose(BuildContext context, String name) async {
    store.settings.smallWidgetHabit = name;
    await store.saveSettings();
    await store.syncWidget();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(name.isEmpty
              ? 'الويدجت هتعرض أول عادة تلقائيًا ✅'
              : 'الويدجت الصغيرة هتعرض «$name» ✅')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = store.settings.accent;
    final chosen = store.settings.smallWidgetHabit;
    Widget row(String emoji, String title, String subtitle, String value) {
      final selected = chosen == value;
      return ListTile(
        leading: Text(emoji, style: const TextStyle(fontSize: 24)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle),
        trailing: selected
            ? Icon(Icons.check_circle, color: accent)
            : const Icon(Icons.circle_outlined),
        onTap: () => _choose(context, value),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('ويدجت عادة واحدة')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const Text(
              'اختار العادة اللي تظهر في الويدجت الصغيرة على الشاشة الرئيسية. التغيير بيظهر على الويدجت على طول.'),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: cardBg(context),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Column(children: [
              row('🔁', 'أول عادة تلقائيًا', 'الويدجت تعرض أول عادة في قائمتك',
                  ''),
              for (final h in store.activeHabits) ...[
                const Divider(height: 1, indent: 16, endIndent: 16),
                row(
                    h.emoji,
                    h.name,
                    '🔥 سلسلة ${h.streak} · ${h.doneToday ? 'اتعملت النهاردة ✅' : 'لسه النهاردة ⭕'}',
                    h.name),
              ],
            ]),
          ),
          if (store.activeHabits.isEmpty) ...[
            const SizedBox(height: 16),
            const Text('لسه مفيش عادات، ضيف عادة الأول من شاشة اليوم.'),
          ],
        ],
      ),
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
                  spacing: 8,
                  runSpacing: 8,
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
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final c in kHabitColors.take(12))
                GestureDetector(
                  onTap: () async {
                    s.accentValue = c.toARGB32();
                    await store.saveSettings();
                  },
                  child: Container(
                    width: 52,
                    height: 52,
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
          Text(
              'اللون المميّز يصبغ الأزرار والحلقات وكل عادة بقيت على لون التطبيق.',
              style: TextStyle(color: subText(context))),
          sectionTitle(context, 'حجم النص'),
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: cardBg(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Row(
              children: [
                for (var i = 0; i < 5; i++)
                  Expanded(
                    child: GestureDetector(
                      onTap: () async {
                        s.fontScaleIdx = i;
                        await store.saveSettings();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: s.fontScaleIdx == i
                              ? cardBg(context)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          border: s.fontScaleIdx == i
                              ? Border.all(color: s.accent)
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: Text('A',
                            style: TextStyle(
                                fontSize: 13.0 + i * 4,
                                fontWeight: FontWeight.bold,
                                color: s.fontScaleIdx == i
                                    ? null
                                    : subText(context))),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
              'النص الأصغر يُظهر جزءًا أكبر من اسم العادة على بطاقتها. والنص الأكبر أسهل في القراءة.',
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
                    initialTime: TimeOfDay(
                        hour: s.reminderHour, minute: s.reminderMinute),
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
        builder: (_, v, __) =>
            Column(mainAxisSize: MainAxisSize.min, children: [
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

// ---------- v2.1: templates, frequency, reminders, color, icons, categories ----------
const _systemChannel = MethodChannel('com.ahmed.habit_tracker/system');

class HabitTemplate {
  const HabitTemplate(this.name, this.emoji, this.subtitle, this.description,
      this.category, this.colorValue,
      {this.freqType = 'daily', this.freqDays = const [], this.freqCount = 1});
  final String name, emoji, subtitle, description, category, freqType;
  final int colorValue, freqCount;
  final List<int> freqDays;
}

const kTemplateGroups = <String, List<HabitTemplate>>{
  'الصحة': [
    HabitTemplate('شرب الماء', '💧', 'يومي · حافظ على ترطيب جسمك طوال اليوم',
        'حافظ على ترطيب جسمك طوال اليوم', 'الصحة ❤️', 0xFF76C7C0),
    HabitTemplate(
        'تناول الفيتامينات',
        '💊',
        'يومي · جرعة واحدة في الوقت نفسه كل يوم',
        'جرعة واحدة في الوقت نفسه كل يوم',
        'الصحة ❤️',
        0xFFFF6B6B),
    HabitTemplate('استخدام خيط الأسنان', '🦷', 'يومي · دقيقتان قبل النوم',
        'دقيقتان قبل النوم', 'الصحة ❤️', 0xFF85A8E8),
    HabitTemplate(
        'الخروج للجري',
        '🏃',
        '٣ مرات في الأسبوع · ثلاث جريات في الأسبوع بأي وتيرة',
        'ثلاث جريات في الأسبوع بأي وتيرة',
        'اللياقة 🔁',
        0xFFFB8500,
        freqType: 'weekly',
        freqCount: 3),
    HabitTemplate(
        'النوم قبل الحادية عشرة',
        '😴',
        'يومي · أطفئ الأنوار قبل الحادية عشرة',
        'أطفئ الأنوار قبل الحادية عشرة',
        'مساء 🌙',
        0xFFBB9AF7),
    HabitTemplate(
        'ممارسة الرياضة',
        '🚴',
        'الاثنين · الأربعاء · الجمعة · تمرين حقيقي في الأيام التي اخترتها',
        'تمرين حقيقي في الأيام التي اخترتها',
        'اللياقة 🔁',
        0xFF7ED957,
        freqType: 'weekdays',
        freqDays: [1, 3, 5]),
    HabitTemplate('تمارين الإطالة', '🤸', 'يومي · بضع دقائق من الإطالة',
        'بضع دقائق من الإطالة', 'اللياقة 🔁', 0xFF2DD4BF),
    HabitTemplate('أكل الفاكهة', '🍎', 'يومي · ثمرة فاكهة واحدة يوميًا',
        'ثمرة فاكهة واحدة يوميًا', 'التغذية 🍽️', 0xFFFF6B6B),
    HabitTemplate('بدون سكر', '🧁', 'يومي · يوم كامل بلا سكر مضاف',
        'يوم كامل بلا سكر مضاف', 'التغذية 🍽️', 0xFFF472B6),
  ],
  'العقل': [
    HabitTemplate('التأمل', '🧘', 'يومي · اجلس بهدوء لبضع دقائق',
        'اجلس بهدوء لبضع دقائق', 'الصحة ❤️', 0xFF82C99B),
    HabitTemplate('قراءة ٢٠ صفحة', '📖', 'يومي · عشرون صفحة قبل نهاية اليوم',
        'عشرون صفحة قبل نهاية اليوم', 'دراسة 📚', 0xFFF5B041),
    HabitTemplate('كتابة المذكرات', '✍️', 'يومي · دوّن كيف مرّ يومك',
        'دوّن كيف مرّ يومك', 'مساء 🌙', 0xFFA78BFA),
    HabitTemplate('الدراسة', '📚', 'يومي · جلسة دراسة مركّزة كل يوم',
        'جلسة دراسة مركّزة كل يوم', 'دراسة 📚', 0xFF4DA3FF),
    HabitTemplate(
        'التدرب على الموسيقى',
        '🎼',
        'يومي · وقت مع آلتك الموسيقية كل يوم',
        'وقت مع آلتك الموسيقية كل يوم',
        'فن 🎨',
        0xFFE879F9),
    HabitTemplate('الاتصال بالعائلة', '📞', 'يومي · ابقَ على تواصل مع من تحب',
        'ابقَ على تواصل مع من تحب', 'اجتماعي 👥', 0xFF34D399),
  ],
  'المنزل': [
    HabitTemplate('الترتيب', '🧹', 'يومي · عشر دقائق لإعادة الأشياء إلى مكانها',
        'عشر دقائق لإعادة الأشياء إلى مكانها', 'أخرى 🔷', 0xFFF5B041),
    HabitTemplate(
        'سقاية النباتات',
        '🪴',
        'كل ٣ أيام · افحص التربة كل بضعة أيام',
        'افحص التربة كل بضعة أيام',
        'أخرى 🔷',
        0xFF7ED957,
        freqType: 'interval',
        freqCount: 3),
    HabitTemplate('ترتيب السرير', '🛏️', 'يومي · ابدأ يومك بإنجاز صغير',
        'ابدأ يومك بإنجاز صغير', 'صباح 🌅', 0xFF85A8E8),
  ],
  'العمل': [
    HabitTemplate(
        'تخطيط اليوم',
        '📅',
        'الاثنين · الثلاثاء · الأربعاء · الخميس · الجمعة · رتّب يومك قبل أن يبدأ',
        'رتّب يومك قبل أن يبدأ',
        'عمل 💼',
        0xFFFF6B6B,
        freqType: 'weekdays',
        freqDays: [1, 2, 3, 4, 5]),
    HabitTemplate(
        'تفريغ البريد الوارد',
        '✉️',
        'يومي · أنهِ يومك وصندوق الوارد فارغ',
        'أنهِ يومك وصندوق الوارد فارغ',
        'عمل 💼',
        0xFFA8B8C8),
    HabitTemplate(
        'عمل عميق',
        '💼',
        '٥ مرات في الأسبوع · خمس جلسات تركيز في الأسبوع',
        'خمس جلسات تركيز في الأسبوع',
        'عمل 💼',
        0xFFFB8500,
        freqType: 'weekly',
        freqCount: 5),
  ],
  'المال': [
    HabitTemplate('تتبع المصروفات', '💰', 'يومي · سجّل ما أنفقته اليوم',
        'سجّل ما أنفقته اليوم', 'الشؤون المالية 📈', 0xFFF5B041),
    HabitTemplate(
        'مراجعة الميزانية',
        '🧾',
        'مرة واحدة في الشهر · راجع الأرقام مرة كل شهر',
        'راجع الأرقام مرة كل شهر',
        'الشؤون المالية 📈',
        0xFFA8B8C8,
        freqType: 'monthly',
        freqCount: 1),
    HabitTemplate('لا شراء اندفاعي', '🛒', 'يومي · نم على القرار قبل أن تشتري',
        'نم على القرار قبل أن تشتري', 'الشؤون المالية 📈', 0xFF22D3EE),
  ],
};

class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ابدأ من قالب')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          for (final group in kTemplateGroups.entries) ...[
            sectionTitle(context, group.key),
            Container(
              decoration: BoxDecoration(
                color: cardBg(context),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Column(children: [
                for (var i = 0; i < group.value.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  _row(context, group.value[i]),
                ],
              ]),
            ),
          ],
          const SizedBox(height: 20),
          Text('كل شيء يبقى قابلًا للتعديل.',
              style: TextStyle(color: subText(context))),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, HabitTemplate t) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: isDark(context) ? Colors.black : const Color(0xFFEFF3EF),
            borderRadius: BorderRadius.circular(16),
          ),
          alignment: Alignment.center,
          child: Text(t.emoji, style: const TextStyle(fontSize: 26)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.name,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold)),
              Text(t.subtitle, style: TextStyle(color: subText(context))),
            ],
          ),
        ),
        const SizedBox(width: 10),
        GestureDetector(
          onTap: () => Navigator.pop(context, t),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text('استخدام',
                style: TextStyle(
                    color: accent, fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ),
      ]),
    );
  }
}

// Frequency bottom sheet
Future<(String, List<int>, int)?> showFrequencySheet(BuildContext context,
    String type, List<int> days, int count, Color accent) {
  var selType = type;
  var selDays = List<int>.of(days.isEmpty ? [1, 3, 5] : days);
  var selCount = count < 1 ? 1 : count;
  const options = [
    ('daily', 'يومي', 'مطلوبة كل يوم'),
    ('weekdays', 'أيام محددة', 'مطلوبة في نفس أيام الأسبوع'),
    ('interval', 'كل بضعة أيام', 'مطلوبة وفق دورة ثابتة بغض النظر عن اليوم'),
    ('weekly', 'أسبوعي', 'حقّق العدد في أي أيام تختارها كل أسبوع'),
    ('monthly', 'شهري', 'حقّق العدد في أي أيام تختارها كل شهر'),
  ];
  return showModalBottomSheet<(String, List<int>, int)>(
    context: context,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('كم مرة',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              for (final o in options)
                GestureDetector(
                  onTap: () => setState(() => selType = o.$1),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: selType == o.$1
                          ? accent.withValues(alpha: 0.18)
                          : cardBg(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: selType == o.$1
                              ? accent
                              : Theme.of(context).dividerColor),
                    ),
                    child: Row(children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(o.$2,
                                style: const TextStyle(
                                    fontSize: 19, fontWeight: FontWeight.bold)),
                            Text(o.$3,
                                style: TextStyle(color: subText(context))),
                          ],
                        ),
                      ),
                      if (selType == o.$1) Icon(Icons.check, color: accent),
                    ]),
                  ),
                ),
              if (selType == 'weekdays') ...[
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (var d = 1; d <= 7; d++)
                    GestureDetector(
                      onTap: () => setState(() => selDays.contains(d)
                          ? selDays.remove(d)
                          : selDays.add(d)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color:
                              selDays.contains(d) ? accent : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          border:
                              Border.all(color: Theme.of(context).dividerColor),
                        ),
                        child: Text(kDayNames[d - 1],
                            style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: selDays.contains(d)
                                    ? const Color(0xFF14240F)
                                    : null)),
                      ),
                    ),
                ]),
              ],
              if (selType == 'interval' ||
                  selType == 'weekly' ||
                  selType == 'monthly') ...[
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () => setState(
                            () => selCount = selCount > 1 ? selCount - 1 : 1)),
                    Text(
                        selType == 'interval'
                            ? 'كل $selCount أيام'
                            : selType == 'weekly'
                                ? '$selCount مرات في الأسبوع'
                                : '$selCount مرات في الشهر',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () => setState(() => selCount++)),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Text(
                  'الجداول الثابتة تخفي الزر في الأيام الفارغة وتصغّرها إلى نقاط. تُحتسب السلاسل بالأيام.',
                  style: TextStyle(color: subText(context))),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: const Color(0xFF14240F),
                    minimumSize: const Size.fromHeight(56),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18))),
                onPressed: () => Navigator.pop(context, (
                  selType,
                  selType == 'weekdays' ? (selDays..sort()) : <int>[],
                  selCount
                )),
                child: const Text('تحديد الهدف',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// Per-habit reminders screen
class HabitRemindersScreen extends StatefulWidget {
  const HabitRemindersScreen(
      {super.key,
      required this.times,
      required this.days,
      required this.streakSaver,
      required this.accent});
  final List<String> times;
  final List<int> days;
  final bool streakSaver;
  final Color accent;
  @override
  State<HabitRemindersScreen> createState() => _HabitRemindersScreenState();
}

class _HabitRemindersScreenState extends State<HabitRemindersScreen> {
  late final List<String> _times = List.of(widget.times);
  late final Set<int> _days =
      widget.days.isEmpty ? {1, 2, 3, 4, 5, 6, 7} : widget.days.toSet();
  late bool _saver = widget.streakSaver;

  @override
  Widget build(BuildContext context) {
    final accent = widget.accent;
    return Scaffold(
      appBar: AppBar(
        title: const Text('التذكيرات'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, (
              _times,
              _days.length == 7 ? <int>[] : (_days.toList()..sort()),
              _saver
            )),
            child: Text('حفظ',
                style: TextStyle(color: accent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          sectionTitle(context, 'أيام'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var d = 1; d <= 7; d++)
              GestureDetector(
                onTap: () => setState(
                    () => _days.contains(d) ? _days.remove(d) : _days.add(d)),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: _days.contains(d)
                        ? accent.withValues(alpha: 0.25)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: _days.contains(d)
                            ? accent
                            : Theme.of(context).dividerColor),
                  ),
                  child: Text(kDayNames[d - 1],
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
          ]),
          Row(children: [
            TextButton(
                onPressed: () =>
                    setState(() => _days.addAll([1, 2, 3, 4, 5, 6, 7])),
                child: Text('تحديد الكل',
                    style:
                        TextStyle(color: accent, fontWeight: FontWeight.bold))),
            TextButton(
                onPressed: () => setState(_days.clear),
                child: Text('مسح',
                    style:
                        TextStyle(color: accent, fontWeight: FontWeight.bold))),
          ]),
          sectionTitle(context, 'الأوقات'),
          if (_times.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('لا توجد أوقات بعد. أضف وقتًا لتصلك تذكيرات.',
                  style: TextStyle(color: subText(context))),
            ),
          for (var i = 0; i < _times.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: cardBg(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: ListTile(
                leading: const Icon(Icons.access_time),
                title: Text(_times[i],
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                trailing: IconButton(
                  icon:
                      const Icon(Icons.delete_outline, color: Colors.redAccent),
                  onPressed: () => setState(() => _times.removeAt(i)),
                ),
                onTap: () async {
                  final parts = _times[i].split(':');
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(
                        hour: int.parse(parts[0]), minute: int.parse(parts[1])),
                  );
                  if (picked != null) {
                    setState(() => _times[i] =
                        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
                  }
                },
              ),
            ),
          GestureDetector(
            onTap: () async {
              final picked = await showTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 20, minute: 0));
              if (picked != null) {
                setState(() => _times.add(
                    '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}'));
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              alignment: Alignment.center,
              child: Text('+  إضافة وقت',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: accent)),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: cardBg(context),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: SwitchListTile(
              secondary: const Text('🔥', style: TextStyle(fontSize: 24)),
              title: const Text('منقذ السلسلة',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text(
                  'تنبيه إضافي في المساء إذا كانت سلسلة نشطة على وشك الانقطاع'),
              value: _saver,
              activeTrackColor: accent,
              onChanged: (v) => setState(() => _saver = v),
            ),
          ),
          sectionTitle(context, 'ANDROID فقط'),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: cardBg(context),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('🔋 قد تتأخر التذكيرات',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text('بعض الهواتف تُنيم عاداتي وتؤخر التذكيرات.',
                    style: TextStyle(color: subText(context))),
                const SizedBox(height: 14),
                FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: const Color(0xFF14240F),
                      minimumSize: const Size.fromHeight(54),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16))),
                  onPressed: () async {
                    try {
                      await _systemChannel
                          .invokeMethod('requestBatteryExemption');
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text(
                                'افتح إعدادات البطارية واسمح لعاداتي بالعمل في الخلفية')));
                      }
                    }
                  },
                  child: const Text('استثناء من تحسين البطارية',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Custom color picker
Future<Color?> showCustomColorPicker(BuildContext context, Color initial) {
  var hsv = HSVColor.fromColor(initial);
  return showModalBottomSheet<Color>(
    context: context,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final color = hsv.toColor();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('اختر لونًا',
                    style:
                        TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                Row(children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration:
                        BoxDecoration(color: color, shape: BoxShape.circle),
                    child: const Icon(Icons.check,
                        color: Color(0xFF14240F), size: 36),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Container(
                      height: 84,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      alignment: Alignment.center,
                      child: Text('⭐',
                          style: TextStyle(fontSize: 34, color: color)),
                    ),
                  ),
                ]),
                const SizedBox(height: 18),
                Text('اللون', style: TextStyle(color: subText(context))),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 26,
                    thumbColor: Colors.white,
                    activeTrackColor: Colors.transparent,
                    inactiveTrackColor: Colors.transparent,
                    overlayShape: SliderComponentShape.noOverlay,
                  ),
                  child: Stack(alignment: Alignment.center, children: [
                    Container(
                      height: 26,
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        gradient: const LinearGradient(colors: [
                          Colors.red,
                          Colors.yellow,
                          Colors.green,
                          Colors.cyan,
                          Colors.blue,
                          Colors.purple,
                          Colors.red,
                        ]),
                      ),
                    ),
                    Slider(
                      value: hsv.hue,
                      min: 0,
                      max: 360,
                      onChanged: (v) => setState(() => hsv = hsv.withHue(v)),
                    ),
                  ]),
                ),
                Text('الدرجة', style: TextStyle(color: subText(context))),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 26,
                    thumbColor: Colors.white,
                    activeTrackColor: Colors.transparent,
                    inactiveTrackColor: Colors.transparent,
                    overlayShape: SliderComponentShape.noOverlay,
                  ),
                  child: Stack(alignment: Alignment.center, children: [
                    Container(
                      height: 26,
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        gradient: LinearGradient(colors: [
                          HSVColor.fromAHSV(1, hsv.hue, 0.25, 1).toColor(),
                          HSVColor.fromAHSV(1, hsv.hue, 1, 0.55).toColor(),
                        ]),
                      ),
                    ),
                    Slider(
                      value: hsv.saturation,
                      min: 0.1,
                      max: 1,
                      onChanged: (v) =>
                          setState(() => hsv = hsv.withSaturation(v)),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: kGreen,
                      foregroundColor: const Color(0xFF14240F),
                      minimumSize: const Size.fromHeight(56),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18))),
                  onPressed: () => Navigator.pop(context, color),
                  child: const Text('استخدم اللون',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

// More icons
const kIconCategories = <String, List<String>>{
  'الجسد': [
    '⭐',
    '❤️',
    '🔥',
    '💪',
    '🏃',
    '🚴',
    '🏊',
    '🧘',
    '🛏️',
    '🍎',
    '💧',
    '🥛',
    '🦷',
    '💊',
    '🧁',
    '🍳',
    '🥗',
    '🏋️',
    '🤸',
    '🚶',
    '🧴',
    '👟',
    '⚽',
    '🎾'
  ],
  'العقل': [
    '🧠',
    '📚',
    '📖',
    '✍️',
    '📝',
    '🎯',
    '💡',
    '🧩',
    '🎨',
    '🎵',
    '🎼',
    '♟️',
    '🔭',
    '🧪',
    '💻',
    '📱',
    '🗣️',
    '🌍',
    '🎓',
    '⏰',
    '📅',
    '🔖',
    '🖊️',
    '📐'
  ],
  'المنزل': [
    '🏠',
    '🧹',
    '🪴',
    '🛋️',
    '🍽️',
    '🧺',
    '🔧',
    '🪟',
    '🚿',
    '🕯️',
    '🧸',
    '🐾',
    '🌸',
    '🌳',
    '☀️',
    '🌙',
    '🌅',
    '⭐',
    '🔑',
    '📦',
    '🧼',
    '🪥',
    '🍵',
    '☕'
  ],
  'العمل': [
    '💼',
    '📈',
    '💰',
    '🧾',
    '🛒',
    '✉️',
    '📞',
    '🗂️',
    '📌',
    '📊',
    '🤝',
    '🏢',
    '💳',
    '🏦',
    '📦',
    '🚗',
    '✈️',
    '🎒',
    '⌚',
    '🔔',
    '✅',
    '⚡',
    '🏆',
    '🎁'
  ],
  'المتعة': [
    '🎉',
    '🌈',
    '⚡',
    '🍀',
    '🌊',
    '🔒',
    '🔔',
    '🏅',
    '🎁',
    '🧊',
    '✈️',
    '👥',
    '🐷',
    '👜',
    '💎',
    '🏆',
    '💬',
    '🐦',
    '🌐',
    '☂️',
    '👨‍👩‍👧',
    '⬇️',
    '❌',
    '➕',
    '🔁',
    '🔷',
    '🚣',
    '📤',
    '📥',
    '🎮',
    '🎬',
    '🍿',
    '🎸',
    '⚽'
  ],
};

class MoreIconsScreen extends StatefulWidget {
  const MoreIconsScreen({super.key});
  @override
  State<MoreIconsScreen> createState() => _MoreIconsScreenState();
}

class _MoreIconsScreenState extends State<MoreIconsScreen> {
  String _cat = 'الكل';
  final _custom = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final icons = _cat == 'الكل'
        ? kIconCategories.values.expand((e) => e).toSet().toList()
        : kIconCategories[_cat]!;
    return Scaffold(
      appBar: AppBar(title: const Text('المزيد من الأيقونات')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Row(children: [
            Expanded(
              child: TextField(
                controller: _custom,
                decoration: InputDecoration(
                  hintText: 'أو اختر أي رمز تعبيري من لوحة المفاتيح',
                  filled: true,
                  fillColor: cardBg(context),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: const Color(0xFF14240F)),
              onPressed: () {
                final t = _custom.text.trim();
                if (t.isEmpty) return;
                Navigator.pop(context, t.characters.first);
              },
              child: const Text('استخدام'),
            ),
          ]),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final c in ['الكل', ...kIconCategories.keys])
                GestureDetector(
                  onTap: () => setState(() => _cat = c),
                  child: Container(
                    margin: const EdgeInsets.only(left: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 11),
                    decoration: BoxDecoration(
                      color: _cat == c ? accent : cardBg(context),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Text(c,
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: _cat == c ? const Color(0xFF14240F) : null)),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 16),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: icons.length,
            itemBuilder: (context, i) => GestureDetector(
              onTap: () => Navigator.pop(context, icons[i]),
              child: Container(
                decoration: BoxDecoration(
                  color: cardBg(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                alignment: Alignment.center,
                child: Text(icons[i], style: const TextStyle(fontSize: 30)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Categories create/edit
Future<String?> showCreateCategory(BuildContext context) {
  final name = TextEditingController();
  final emoji = TextEditingController(text: '🔷');
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('إنشاء فئة جديدة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
            controller: name,
            decoration: const InputDecoration(hintText: 'اسم الفئة')),
        const SizedBox(height: 10),
        TextField(
            controller: emoji,
            decoration: const InputDecoration(hintText: 'أيقونة (رمز تعبيري)')),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            final n = name.text.trim();
            if (n.isEmpty) return;
            final e = emoji.text.trim();
            Navigator.pop(context, e.isEmpty ? n : '$n ${e.characters.first}');
          },
          child: const Text('إنشاء'),
        ),
      ],
    ),
  );
}

class EditCategoriesScreen extends StatefulWidget {
  const EditCategoriesScreen({super.key, required this.store});
  final Store store;
  @override
  State<EditCategoriesScreen> createState() => _EditCategoriesScreenState();
}

class _EditCategoriesScreenState extends State<EditCategoriesScreen> {
  @override
  Widget build(BuildContext context) {
    final cats = widget.store.settings.categories;
    return Scaffold(
      appBar: AppBar(title: const Text('تعديل الفئات')),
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
              for (var i = 0; i < cats.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  title: Text(cats[i]),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () async {
                        final controller = TextEditingController(text: cats[i]);
                        final renamed = await showDialog<String>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('تعديل الفئة'),
                            content: TextField(controller: controller),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('إلغاء')),
                              FilledButton(
                                  onPressed: () => Navigator.pop(
                                      context, controller.text.trim()),
                                  child: const Text('حفظ')),
                            ],
                          ),
                        );
                        if (renamed != null && renamed.isNotEmpty) {
                          cats[i] = renamed;
                          await widget.store.saveSettings();
                          setState(() {});
                        }
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline,
                          color: Colors.redAccent),
                      onPressed: () async {
                        cats.removeAt(i);
                        await widget.store.saveSettings();
                        setState(() {});
                      },
                    ),
                  ]),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              final created = await showCreateCategory(context);
              if (created != null) {
                cats.add(created);
                await widget.store.saveSettings();
                setState(() {});
              }
            },
            child: const Text('إنشاء جديد +'),
          ),
        ],
      ),
    );
  }
}

// ---------- Share habit card ----------
Future<Uint8List?> captureBoundary(GlobalKey key,
    {double pixelRatio = 3}) async {
  final boundary =
      key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) return null;
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data?.buffer.asUint8List();
}

void showShareCard(BuildContext context, Habit habit, Store store) {
  final key = GlobalKey();
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('مشاركة البطاقة'),
      content: RepaintBoundary(
        key: key,
        child: Container(
          width: 300,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: kBgDark,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: habit.color.withValues(alpha: 0.5)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: habit.color.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  alignment: Alignment.center,
                  child:
                      Text(habit.emoji, style: const TextStyle(fontSize: 32)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(habit.name,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold)),
                      Text(habit.freqLabel,
                          style: TextStyle(color: habit.color)),
                    ],
                  ),
                ),
              ]),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _shareStat('🔥', '${habit.streak}', 'السلسلة الحالية'),
                  _shareStat('🏆', '${habit.bestStreak}', 'أفضل سلسلة'),
                  _shareStat('✅', '${habit.doneDays.length}', 'يوم منجز'),
                ],
              ),
              const SizedBox(height: 18),
              _miniGrid(habit),
              const SizedBox(height: 16),
              const Text('عاداتي 🌱',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: kGreen,
                      fontSize: 17,
                      fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إغلاق')),
        FilledButton.icon(
          icon: const Icon(Icons.share),
          label: const Text('مشاركة'),
          onPressed: () async {
            final bytes = await captureBoundary(key);
            if (bytes == null) return;
            final file = File(
                '${Directory.systemTemp.path}/habit_card_${DateTime.now().millisecondsSinceEpoch}.png');
            await file.writeAsBytes(bytes);
            await Share.shareXFiles([XFile(file.path)],
                text: 'سلسلتي في «${habit.name}»: ${habit.streak} يوم 🔥');
          },
        ),
      ],
    ),
  );
}

Widget _shareStat(String emoji, String value, String label) =>
    Column(children: [
      Text(emoji, style: const TextStyle(fontSize: 24)),
      Text(value,
          style: const TextStyle(
              color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
      Text(label, style: const TextStyle(color: kSubDark, fontSize: 12)),
    ]);

Widget _miniGrid(Habit habit) {
  final today = dateOnly(DateTime.now());
  final thisMonday = today.subtract(Duration(days: today.weekday - 1));
  final start = thisMonday.subtract(const Duration(days: 7 * 13));
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var w = 0; w < 14; w++)
          Column(children: [
            for (var d = 0; d < 7; d++)
              Container(
                width: 12,
                height: 12,
                margin: const EdgeInsets.only(bottom: 2),
                decoration: BoxDecoration(
                  color: habit.doneDays.contains(
                          dayKey(start.add(Duration(days: w * 7 + d))))
                      ? habit.color
                      : const Color(0xFF262C34),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ]),
      ],
    ),
  );
}

// ---------- Lock-screen wallpaper ----------
const kWallBgs = <String, List<Color>>{
  'الغسق': [Color(0xFF2B2350), Color(0xFF7A4A6B), Color(0xFFE8A87C)],
  'منتصف الليل': [Color(0xFF05070F), Color(0xFF101A33), Color(0xFF1D2B4F)],
  'المحيط': [Color(0xFF062A3A), Color(0xFF0B5563), Color(0xFF2A9D8F)],
  'الغابة': [Color(0xFF0B2417), Color(0xFF1B4332), Color(0xFF40916C)],
};

class WallpaperCanvas extends StatelessWidget {
  const WallpaperCanvas({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final habits = store.activeHabits;
    final today = dateOnly(DateTime.now());
    final doneToday = habits.where((h) => h.doneToday).length;
    final cardAlpha = s.wallCards == 'شفافة'
        ? 0.35
        : s.wallCards == 'معتمة'
            ? 0.95
            : 0.65;
    BoxDecoration cardDeco() => BoxDecoration(
          color: Colors.black.withValues(alpha: cardAlpha),
          borderRadius: BorderRadius.circular(18),
        );
    final showYear =
        s.wallShowYear && (s.wallLayout == 'كامل' || s.wallLayout == 'إحصاءات');
    final showWeek =
        s.wallShowWeek && (s.wallLayout == 'كامل' || s.wallLayout == 'تركيز');
    final showToday = s.wallShowToday &&
        (s.wallLayout == 'كامل' ||
            s.wallLayout == 'بسيط' ||
            s.wallLayout == 'إحصاءات');

    final cards = <Widget>[
      if (showYear)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: cardDeco(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${today.year}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var m = 1; m <= 12; m++)
                    Container(
                      width: 16,
                      height: 22,
                      decoration: BoxDecoration(
                        color: m == today.month
                            ? kGreen
                            : Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                  '${DateTime(today.year + 1, 1, 1).difference(today).inDays} يومًا متبقيًا',
                  style: const TextStyle(color: Colors.white70, fontSize: 11)),
            ],
          ),
        ),
      if (showWeek)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: cardDeco(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                const Expanded(
                  child: Text('هذا الأسبوع',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('$doneToday/${habits.length}',
                      style: const TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                          fontSize: 12)),
                ),
              ]),
              const SizedBox(height: 8),
              for (final h in habits.take(4))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(children: [
                    Expanded(
                      child: Text('${h.emoji} ${h.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13)),
                    ),
                    for (var i = 6; i >= 0; i--)
                      Container(
                        width: 20,
                        height: 14,
                        margin: const EdgeInsets.only(left: 3),
                        decoration: BoxDecoration(
                          color: h.doneDays.contains(dayKey(today.subtract(
                                  Duration(days: today.weekday - 1 - i))))
                              ? h.color
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                              color: i == today.weekday - 1
                                  ? Colors.white
                                  : Colors.white38),
                        ),
                      ),
                  ]),
                ),
            ],
          ),
        ),
      if (showToday)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: cardDeco(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('لم يُنجز بعد · ${habits.length - doneToday}',
                        style: const TextStyle(
                            color: Color(0xFFFFD93D),
                            fontWeight: FontWeight.bold,
                            fontSize: 13)),
                    const SizedBox(height: 6),
                    for (final h in habits.where((h) => !h.doneToday).take(3))
                      Text('⭕ ${h.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13)),
                    if (doneToday == habits.length && habits.isNotEmpty)
                      const Text('كله اتعمل ✅',
                          style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: cardDeco(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('🔥 السلسلة الحالية',
                        style: TextStyle(
                            color: Color(0xFFFF9F7A),
                            fontWeight: FontWeight.bold,
                            fontSize: 13)),
                    const SizedBox(height: 6),
                    for (final h in habits.take(3))
                      Text('${h.streak}  ${h.emoji} ${h.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: h.color, fontSize: 13)),
                  ],
                ),
              ),
            ),
          ],
        ),
    ];

    final alignment = s.wallPos == 'أسفل'
        ? Alignment.bottomCenter
        : s.wallPos == 'وسط'
            ? Alignment.center
            : Alignment.topCenter;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: kWallBgs[s.wallBg] ?? kWallBgs['الغسق']!,
        ),
        image: s.wallBg == 'صورتك' && s.wallImagePath.isNotEmpty
            ? DecorationImage(
                image: FileImage(File(s.wallImagePath)), fit: BoxFit.cover)
            : null,
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 150, 18, 30),
          child: Align(
            alignment: alignment,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  cards[i],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool> setLockWallpaperFromBoundary(GlobalKey key) async {
  final bytes = await captureBoundary(key, pixelRatio: 3);
  if (bytes == null) return false;
  try {
    final ok = await _systemChannel
        .invokeMethod<bool>('setLockWallpaper', {'bytes': bytes});
    return ok ?? false;
  } catch (_) {
    return false;
  }
}

bool _wallAutoBusy = false;
Future<void> maybeAutoWallpaper(BuildContext context, Store store) async {
  if (!store.settings.wallAuto || _wallAutoBusy || !store.loaded) return;
  _wallAutoBusy = true;
  final key = GlobalKey();
  final overlay = Overlay.of(context, rootOverlay: true);
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -2000,
      top: 0,
      child: RepaintBoundary(
        key: key,
        child: SizedBox(
          width: 360,
          height: 780,
          child: Material(
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: WallpaperCanvas(store: store),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  try {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    await setLockWallpaperFromBoundary(key);
  } catch (_) {
    // Best effort only.
  } finally {
    entry.remove();
    _wallAutoBusy = false;
  }
}

class WallpaperScreen extends StatefulWidget {
  const WallpaperScreen({super.key, required this.store});
  final Store store;
  @override
  State<WallpaperScreen> createState() => _WallpaperScreenState();
}

class _WallpaperScreenState extends State<WallpaperScreen> {
  final _key = GlobalKey();

  Widget _chips(String title, List<String> options, String value,
      ValueChanged<String> onPick) {
    final accent = widget.store.settings.accent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sectionTitle(context, title),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in options)
            GestureDetector(
              onTap: () => onPick(o),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: value == o ? accent : cardBg(context),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Text(o,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: value == o ? const Color(0xFF14240F) : null)),
              ),
            ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store.settings;
    final accent = s.accent;
    return Scaffold(
      appBar: AppBar(title: const Text('خلفية شاشة القفل')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text('عاداتك على شاشة القفل، فوق خلفية تختارها.',
              style: TextStyle(color: subText(context), fontSize: 16)),
          const SizedBox(height: 16),
          Center(
            child: Container(
              width: 300,
              height: 610,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(44),
                border:
                    Border.all(color: Theme.of(context).dividerColor, width: 3),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    key: _key,
                    child: WallpaperCanvas(store: widget.store),
                  ),
                ),
                const Positioned(
                  top: 54,
                  left: 0,
                  right: 0,
                  child: Text('9:41',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Colors.white70,
                          fontSize: 64,
                          fontWeight: FontWeight.w300)),
                ),
              ]),
            ),
          ),
          _chips('التخطيط', const ['كامل', 'تركيز', 'بسيط', 'إحصاءات'],
              s.wallLayout, (v) async {
            s.wallLayout = v;
            await widget.store.saveSettings();
            setState(() {});
          }),
          _chips(
              'الخلفية',
              const ['الغسق', 'منتصف الليل', 'المحيط', 'الغابة', 'صورتك 🖼️'],
              s.wallBg == 'صورتك' ? 'صورتك 🖼️' : s.wallBg, (v) async {
            if (v.startsWith('صورتك')) {
              final picked =
                  await ImagePicker().pickImage(source: ImageSource.gallery);
              if (picked == null) return;
              s.wallImagePath = picked.path;
              s.wallBg = 'صورتك';
            } else {
              s.wallBg = v;
            }
            await widget.store.saveSettings();
            setState(() {});
          }),
          sectionTitle(context, 'المظهر · البطاقات'),
          Segmented(
            labels: const ['شفافة', 'زجاجية', 'معتمة'],
            index: ['شفافة', 'زجاجية', 'معتمة'].indexOf(s.wallCards),
            onChanged: (i) async {
              s.wallCards = ['شفافة', 'زجاجية', 'معتمة'][i];
              await widget.store.saveSettings();
              setState(() {});
            },
          ),
          sectionTitle(context, 'الموضع'),
          Segmented(
            labels: const ['أعلى', 'وسط', 'أسفل'],
            index: ['أعلى', 'وسط', 'أسفل'].indexOf(s.wallPos),
            onChanged: (i) async {
              s.wallPos = ['أعلى', 'وسط', 'أسفل'][i];
              await widget.store.saveSettings();
              setState(() {});
            },
          ),
          sectionTitle(context, 'إظهار'),
          Container(
            decoration: BoxDecoration(
              color: cardBg(context),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Column(children: [
              SwitchListTile(
                title: const Text('السنة',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('عادي'),
                value: s.wallShowYear,
                activeTrackColor: accent,
                onChanged: (v) async {
                  s.wallShowYear = v;
                  await widget.store.saveSettings();
                  setState(() {});
                },
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('هذا الأسبوع',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('عادي · 8 صفوف'),
                value: s.wallShowWeek,
                activeTrackColor: accent,
                onChanged: (v) async {
                  s.wallShowWeek = v;
                  await widget.store.saveSettings();
                  setState(() {});
                },
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('اليوم والسلاسل',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('عادي · الاثنان'),
                value: s.wallShowToday,
                activeTrackColor: accent,
                onChanged: (v) async {
                  s.wallShowToday = v;
                  await widget.store.saveSettings();
                  setState(() {});
                },
              ),
              const Divider(height: 1),
              ListTile(
                title: const Text('العادات',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('كل العادات'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('الخلفية بتعرض كل عاداتك الحالية'))),
              ),
            ]),
          ),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: const Color(0xFF14240F),
                minimumSize: const Size.fromHeight(60),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18))),
            onPressed: () async {
              final ok = await setLockWallpaperFromBoundary(_key);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok
                      ? 'اتعيّنت خلفية شاشة القفل ✅ اقفل الموبايل وشوفها'
                      : 'معرفناش نعيّن الخلفية. جرّب تاني أو عيّنها يدويًا من إعدادات الموبايل')));
            },
            child: const Text('تعيين كشاشة قفل',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: cardBg(context),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: SwitchListTile(
              secondary: const Text('🔁', style: TextStyle(fontSize: 24)),
              title: const Text('تحديث تلقائي',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text(
                  'تتحدّث بعد تسجيل عادة وكل صباح. وإذا استبدلتها هاتفك، تعود من جديد.'),
              value: s.wallAuto,
              activeTrackColor: accent,
              onChanged: (v) async {
                s.wallAuto = v;
                await widget.store.saveSettings();
                setState(() {});
                if (v && context.mounted) {
                  await maybeAutoWallpaper(context, widget.store);
                }
              },
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18))),
            onPressed: () async {
              var ok = false;
              try {
                ok = await _systemChannel
                        .invokeMethod<bool>('clearLockWallpaper') ??
                    false;
              } catch (_) {}
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok
                      ? 'اتشالت خلفية عاداتي من شاشة القفل'
                      : 'معرفناش نشيلها، غيّرها من إعدادات الموبايل')));
            },
            child: Text('إزالة من شاشة القفل',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.bold, color: accent)),
          ),
          const SizedBox(height: 12),
          Text(
              'حذف تطبيق عاداتي لا يزيلها، لأنها خلفية هاتفك. ستظهر خلفية الشاشة الرئيسية على شاشة القفل بدلًا منها.',
              style: TextStyle(color: subText(context))),
        ],
      ),
    );
  }
}
