import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

const String developerName = 'ناوی خۆت لێرە بنووسە';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Baghdad'));
  } catch (_) {}
  runApp(const BangApp());
}

class BangApp extends StatelessWidget {
  const BangApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'کاتەکانی بانگ',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF14B8A6),
          brightness: Brightness.dark,
        ),
      ),
      home: const MainScaffold(),
    );
  }
}

class CityInfo {
  final String name;
  final double lat;
  final double lng;
  const CityInfo(this.name, this.lat, this.lng);
}

const List<CityInfo> kurdistanCities = [
  CityInfo('هەولێر', 36.1911, 44.0092),
  CityInfo('سلێمانی', 35.5650, 45.4329),
  CityInfo('دهۆک', 36.8669, 42.9503),
  CityInfo('هەڵەبجە', 35.1778, 45.9861),
  CityInfo('کەرکووک', 35.4681, 44.3922),
  CityInfo('زاخۆ', 37.1487, 42.6859),
  CityInfo('سۆران', 36.6528, 44.5441),
  CityInfo('ئاکرێ', 36.7414, 43.8933),
  CityInfo('ڕانیە', 36.2572, 44.8825),
  CityInfo('بەغدا', 33.3152, 44.3661),
];

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _pageIndex = 0;
  int _cityIndex = 0;
  bool _useKurdistanAwqaf = true;
  bool _notificationsEnabled = true;
  int _globalOffset = 0;
  late DateTime _now;
  Timer? _timer;

  int _tasbihCount = 0;
  int _tasbihGoal = 33;
  int _tasbihLoops = 0;
  int _tasbihPhraseIndex = 0;
  final List<String> _tasbihPhrases = [
    'سبحان الله',
    'الحمد لله',
    'الله أكبر',
    'لا إله إلا الله',
    'أستغفر الله',
    'سبحان الله وبحمده',
  ];

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  CityInfo get _selectedCity => kurdistanCities[_cityIndex];

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _initApp();
  }

  Future<void> _initApp() async {
    await _loadPrefs();
    await _initNotifications();
    if (_notificationsEnabled) {
      await _schedulePrayers();
    }
  }

  Future<void> _loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        final ci = prefs.getInt('cityIndex') ?? 0;
        _cityIndex = (ci >= 0 && ci < kurdistanCities.length) ? ci : 0;
        _useKurdistanAwqaf = prefs.getBool('useAwqaf') ?? true;
        _notificationsEnabled = prefs.getBool('notifEnabled') ?? true;
        _globalOffset = prefs.getInt('globalOffset') ?? 0;
        _tasbihCount = prefs.getInt('tasbihCount') ?? 0;
        _tasbihLoops = prefs.getInt('tasbihLoops') ?? 0;
        _tasbihPhraseIndex = prefs.getInt('tasbihPhrase') ?? 0;
      });
    } catch (_) {}
  }

  Future<void> _savePrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('cityIndex', _cityIndex);
      await prefs.setBool('useAwqaf', _useKurdistanAwqaf);
      await prefs.setBool('notifEnabled', _notificationsEnabled);
      await prefs.setInt('globalOffset', _globalOffset);
      await prefs.setInt('tasbihCount', _tasbihCount);
      await prefs.setInt('tasbihLoops', _tasbihLoops);
      await prefs.setInt('tasbihPhrase', _tasbihPhraseIndex);
    } catch (_) {}
  }

  Future<void> _initNotifications() async {
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const settings = InitializationSettings(android: androidInit);
      await _notifications.initialize(settings);
      final androidPlugin =
          _notifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.requestExactAlarmsPermission();
    } catch (_) {}
  }

  Future<void> _schedulePrayers() async {
    try {
      await _notifications.cancelAll();
      if (!_notificationsEnabled) return;

      int id = 1;
      for (int d = 0; d < 2; d++) {
        final day = DateTime.now().add(Duration(days: d));
        final list = PrayerCalculator.calculate(
          day,
          _selectedCity.lat,
          _selectedCity.lng,
          3.0,
          useAwqafKurdistan: _useKurdistanAwqaf,
          globalOffset: _globalOffset,
        );
        for (int i = 0; i < list.length; i++) {
          if (i == 1) continue; // Skip Sunrise alert
          final name = list[i]['name'] as String;
          final time = list[i]['time'] as DateTime;
          if (time.isAfter(DateTime.now())) {
            final tzTime = tz.TZDateTime.from(time, tz.local);
            await _notifications.zonedSchedule(
              id++,
              'کاتی $name',
              'کاتی $name لە شاری ${_selectedCity.name} هات',
              tzTime,
              const NotificationDetails(
                android: AndroidNotificationDetails(
                  'bang_channel',
                  'کاتەکانی بانگ',
                  channelDescription: 'ئاگادارکردنەوەی کاتەکانی بانگ',
                  importance: Importance.max,
                  priority: Priority.high,
                  playSound: true,
                ),
              ),
              androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
            );
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _sendTestNotification() async {
    try {
      await _initNotifications();
      await _notifications.show(
        999,
        'کاتەکانی بانگ',
        'ئاگادارکردنەوەکان بە سەرکەوتوویی کار دەکەن!',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'bang_channel',
            'کاتەکانی بانگ',
            importance: Importance.max,
            priority: Priority.high,
            playSound: true,
          ),
        ),
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Stack(
          children: [
            const Positioned.fill(child: MosqueSkyBackground()),
            SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: IndexedStack(
                      index: _pageIndex,
                      children: [
                        _buildHomeView(),
                        _buildQiblaView(),
                        const QuranAndNamesView(),
                        _buildAzkarTasbihView(),
                        _buildSettingsAndWeekView(),
                      ],
                    ),
                  ),
                  _buildBottomIconBar(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomIconBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0x44000000),
        border: Border(top: BorderSide(color: Color(0x22FFFFFF))),
      ),
      child: Row(
        children: [
          _navIcon(0, Icons.access_time_filled, 'کاتەکان'),
          _navIcon(1, Icons.explore, 'قیبلەنما'),
          _navIcon(2, Icons.menu_book, 'قورئان'),
          _navIcon(3, Icons.auto_awesome, 'تەسبیح'),
          _navIcon(4, Icons.tune, 'ڕێکخستن'),
        ],
      ),
    );
  }

  Widget _navIcon(int index, IconData icon, String label) {
    final active = _pageIndex == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _pageIndex = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: active ? const Color(0x36FFFFFF) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: active ? 25 : 22,
                color: active ? Colors.white : Colors.white70,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  color: active ? Colors.white : Colors.white70,
                  fontWeight: active ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHomeView() {
    final prayers = PrayerCalculator.calculate(
      _now,
      _selectedCity.lat,
      _selectedCity.lng,
      3.0,
      useAwqafKurdistan: _useKurdistanAwqaf,
      globalOffset: _globalOffset,
    );

    String nextName = prayers.first['name'] as String;
    DateTime nextTime = prayers.first['time'] as DateTime;
    bool found = false;

    for (final p in prayers) {
      final t = p['time'] as DateTime;
      if (_now.isBefore(t)) {
        nextName = p['name'] as String;
        nextTime = t;
        found = true;
        break;
      }
    }

    if (!found) {
      final tomorrow = _now.add(const Duration(days: 1));
      final tomorrowPrayers = PrayerCalculator.calculate(
        tomorrow,
        _selectedCity.lat,
        _selectedCity.lng,
        3.0,
        useAwqafKurdistan: _useKurdistanAwqaf,
        globalOffset: _globalOffset,
      );
      nextName = tomorrowPrayers.first['name'] as String;
      nextTime = tomorrowPrayers.first['time'] as DateTime;
    }

    final diff = nextTime.difference(_now);
    final h = diff.inHours.toString().padLeft(2, '0');
    final m = (diff.inMinutes % 60).toString().padLeft(2, '0');
    final s = (diff.inSeconds % 60).toString().padLeft(2, '0');

    final weekday = PrayerCalculator.getKurdishWeekday(_now);
    final hijri = PrayerCalculator.getHijriDate(_now);
    final mm = _now.month.toString().padLeft(2, '0');
    final dd = _now.day.toString().padLeft(2, '0');

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      child: Column(
        children: [
          DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: _cityIndex,
              dropdownColor: const Color(0xFF0E2A47),
              icon: const Icon(Icons.keyboard_arrow_down,
                  color: Colors.white70, size: 20),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
              items: List.generate(kurdistanCities.length, (i) {
                return DropdownMenuItem(
                  value: i,
                  child: Text(kurdistanCities[i].name),
                );
              }),
              onChanged: (idx) {
                if (idx != null) {
                  setState(() => _cityIndex = idx);
                  _savePrefs();
                  _schedulePrayers();
                }
              },
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$nextName دوای',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$h:$m:$s',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 44,
                  fontWeight: FontWeight.w400,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                icon: const Icon(Icons.sync, color: Colors.white70, size: 24),
                onPressed: () {
                  setState(() => _now = DateTime.now());
                  _schedulePrayers();
                },
              ),
            ],
          ),
          Text(
            '$weekday $hijri',
            style: const TextStyle(color: Colors.white, fontSize: 14),
          ),
          const SizedBox(height: 3),
          Text(
            '${_now.year} / $mm / $dd',
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 14),
          ...prayers.map((p) {
            final name = p['name'] as String;
            final time = p['time'] as DateTime;
            final isNext = (found && name == nextName) ||
                (!found && name == prayers.first['name']);

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: isNext
                    ? const Color(0x88111D2C)
                    : const Color(0x36FFFFFF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isNext
                      ? const Color(0x88FFFFFF)
                      : const Color(0x28FFFFFF),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: isNext ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                  Text(
                    _formatTime(time),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: isNext ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildQiblaView() {
    final qiblaAngle = PrayerCalculator.qiblaDirection(
      _selectedCity.lat,
      _selectedCity.lng,
    );

    return StreamBuilder<CompassEvent>(
      stream: FlutterCompass.events,
      builder: (context, snapshot) {
        final heading = snapshot.data?.heading;
        final deviceHeading = heading ?? 0.0;
        final hasSensor = heading != null;
        final diff = (qiblaAngle - deviceHeading) % 360;
        final aligned = hasSensor && (diff < 6 || diff > 354);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Text(
                'قیبلەنمای ${_selectedCity.name}',
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'گۆشەی قیبلە: ${qiblaAngle.toStringAsFixed(1)}°',
                style: const TextStyle(color: Colors.amberAccent, fontSize: 16),
              ),
              const SizedBox(height: 30),
              Container(
                width: 245,
                height: 245,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0x550B1D2C),
                  border: Border.all(
                    color: aligned ? Colors.greenAccent : Colors.white54,
                    width: 3.5,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Positioned(top: 10, child: Text('باکوور')),
                    const Positioned(bottom: 10, child: Text('باشوور')),
                    const Positioned(right: 12, child: Text('ڕۆژهەڵات')),
                    const Positioned(left: 12, child: Text('ڕۆژئاوا')),
                    Transform.rotate(
                      angle: (qiblaAngle - deviceHeading) * math.pi / 180,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.navigation,
                            size: 76,
                            color: aligned ? Colors.greenAccent : Colors.amber,
                          ),
                          const Text(
                            'کەعبە',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                !hasSensor
                    ? 'سێنسەری قیبلەنما بەردەست نییە یان چاوەڕێی وەرگرتنی ئاراستەیە'
                    : aligned
                        ? 'ڕێک بەرەو قیبلەیت!'
                        : 'مۆبایلەکەت بسوڕێنە تا تیرەکە بەرەو سەرەوە بێت (${deviceHeading.toStringAsFixed(0)}°)',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: aligned ? Colors.greenAccent : Colors.white,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAzkarTasbihView() {
    final progress = (_tasbihCount / _tasbihGoal).clamp(0.0, 1.0);
    final azkar = [
      {
        'title': 'زیکری بەیانی و ئێوارە',
        'body':
            'سبحان الله وبحمده (١٠٠ جار) • اللهم بك أصبحنا وبك أمسينا، وبك نحيا وبك نموت وإليك النشور.',
      },
      {
        'title': 'زیکری دوای نوێژ',
        'body':
            'أستغفر الله (٣ جار) • سبحان الله (٣٣) • الحمد لله (٣٣) • الله أكبر (٣٣).',
      },
      {
        'title': 'صەڵاوات',
        'body':
            'اللهم صل وسلم وبارك على نبينا محمد وعلى آله وصحبه أجمعين.',
      },
    ];

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Center(
          child: Text(
            'تەسبیحی ئەلیکترۆنی',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: List.generate(_tasbihPhrases.length, (i) {
            return ChoiceChip(
              label: Text(_tasbihPhrases[i]),
              selected: _tasbihPhraseIndex == i,
              onSelected: (_) {
                setState(() {
                  _tasbihPhraseIndex = i;
                  _tasbihCount = 0;
                });
                _savePrefs();
              },
            );
          }),
        ),
        const SizedBox(height: 12),
        LinearProgressIndicator(
          value: progress,
          minHeight: 7,
          borderRadius: BorderRadius.circular(8),
          color: Colors.amberAccent,
          backgroundColor: const Color(0x33FFFFFF),
        ),
        const SizedBox(height: 8),
        Center(child: Text('خولە تەواوبووەکان: $_tasbihLoops')),
        const SizedBox(height: 14),
        Center(
          child: GestureDetector(
            onTap: () {
              setState(() {
                _tasbihCount++;
                if (_tasbihCount >= _tasbihGoal) {
                  _tasbihCount = 0;
                  _tasbihLoops++;
                }
              });
              _savePrefs();
            },
            child: Container(
              width: 165,
              height: 165,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0x770F766E),
                border: Border.all(color: Colors.white54, width: 2),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$_tasbihCount / $_tasbihGoal',
                    style: const TextStyle(
                        fontSize: 30, fontWeight: FontWeight.bold),
                  ),
                  const Text('پەنجە بنێ',
                      style: TextStyle(color: Colors.white70)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: TextButton.icon(
            onPressed: () {
              setState(() {
                _tasbihCount = 0;
                _tasbihLoops = 0;
              });
              _savePrefs();
            },
            icon: const Icon(Icons.refresh, color: Colors.white),
            label:
                const Text('سفرکردنەوە', style: TextStyle(color: Colors.white)),
          ),
        ),
        const Divider(color: Colors.white24, height: 24),
        const Text(
          'زیکرە ڕۆژانەکان',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        ...azkar.map((item) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0x550B1D2C),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['title']!,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.amberAccent,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(item['body']!, style: const TextStyle(height: 1.6)),
                ],
              ),
            )),
      ],
    );
  }

  Widget _buildSettingsAndWeekView() {
    final weekDays = List.generate(7, (i) {
      final d = _now.add(Duration(days: i));
      final list = PrayerCalculator.calculate(
        d,
        _selectedCity.lat,
        _selectedCity.lng,
        3.0,
        useAwqafKurdistan: _useKurdistanAwqaf,
        globalOffset: _globalOffset,
      );
      return {'date': d, 'prayers': list};
    });

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text(
          'ڕێکخستنەکان',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0x550B1D2C),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white24),
          ),
          child: Column(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('پێوەری ئەوقافی هەرێمی کوردستان'),
                value: _useKurdistanAwqaf,
                onChanged: (v) {
                  setState(() => _useKurdistanAwqaf = v);
                  _savePrefs();
                  _schedulePrayers();
                },
              ),
              const Divider(color: Colors.white24),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('ئاگادارکردنەوەی کاتەکانی بانگ'),
                value: _notificationsEnabled,
                onChanged: (v) {
                  setState(() => _notificationsEnabled = v);
                  _savePrefs();
                  _schedulePrayers();
                },
              ),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _sendTestNotification,
                  icon: const Icon(Icons.notifications_active,
                      color: Colors.amberAccent),
                  label: const Text('تاقیکردنەوەی ئاگادارکردنەوە',
                      style: TextStyle(color: Colors.white)),
                ),
              ),
              const Divider(color: Colors.white24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('دەستکاریکردنی کات (خولەک):'),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () {
                          setState(() => _globalOffset--);
                          _savePrefs();
                          _schedulePrayers();
                        },
                      ),
                      Text(
                        _globalOffset >= 0
                            ? '+$_globalOffset'
                            : '$_globalOffset',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () {
                          setState(() => _globalOffset++);
                          _savePrefs();
                          _schedulePrayers();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0x550F766E),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white24),
          ),
          child: const Column(
            children: [
              Text(
                'ئەپی کاتەکانی بانگ - وەشانی ١.٠',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              SizedBox(height: 4),
              Text(
                'ئامادەکردن و دروستکردنی: $developerName',
                style: TextStyle(color: Colors.amberAccent, fontSize: 15),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'خشتەی ٧ ڕۆژی داهاتوو (${_selectedCity.name})',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        ...weekDays.map((day) {
          final d = day['date'] as DateTime;
          final list = day['prayers'] as List<Map<String, dynamic>>;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0x440B1D2C),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${d.year}/${d.month}/${d.day}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, color: Colors.amberAccent),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text('بەیانی: ${_formatTime(list[0]['time'] as DateTime)}'),
                    Text('نیوەڕۆ: ${_formatTime(list[2]['time'] as DateTime)}'),
                    Text('عەسر: ${_formatTime(list[3]['time'] as DateTime)}'),
                    Text('ئێوارە: ${_formatTime(list[4]['time'] as DateTime)}'),
                    Text('خەوتنان: ${_formatTime(list[5]['time'] as DateTime)}'),
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  String _formatTime(DateTime t) {
    final hour12 = t.hour == 0 ? 12 : (t.hour > 12 ? t.hour - 12 : t.hour);
    final min = t.minute.toString().padLeft(2, '0');
    return '${hour12.toString().padLeft(2, '0')}:$min';
  }
}

class QuranAndNamesView extends StatefulWidget {
  const QuranAndNamesView({super.key});

  @override
  State<QuranAndNamesView> createState() => _QuranAndNamesViewState();
}

class _QuranAndNamesViewState extends State<QuranAndNamesView> {
  int _subTab = 0; // 0 = Quran, 1 = 99 Names
  List<dynamic> _surahs = [];
  List<dynamic> _names = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final surahRes =
          await http.get(Uri.parse('https://api.alquran.cloud/v1/surah'));
      final namesRes =
          await http.get(Uri.parse('https://api.aladhan.com/v1/asmaAlHusna'));
      if (surahRes.statusCode == 200) {
        _surahs = jsonDecode(surahRes.body)['data'] as List<dynamic>;
      }
      if (namesRes.statusCode == 200) {
        _names = jsonDecode(namesRes.body)['data'] as List<dynamic>;
      }
    } catch (_) {
      _error = 'پێویستت بە هێڵی ئینتەرنێتە بۆ کردنەوەی قورئان و ٩٩ ناوەکە.';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _subTab == 0
                        ? const Color(0xFF0F766E)
                        : const Color(0x440B1D2C),
                  ),
                  onPressed: () => setState(() => _subTab = 0),
                  child: const Text('قورئانی پیرۆز',
                      style: TextStyle(color: Colors.white)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _subTab == 1
                        ? const Color(0xFF0F766E)
                        : const Color(0x440B1D2C),
                  ),
                  onPressed: () => setState(() => _subTab = 1),
                  child: const Text('٩٩ ناوەکەی خوا',
                      style: TextStyle(color: Colors.white)),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: _loadData,
                            child: const Text('هەوڵبدەرەوە'),
                          ),
                        ],
                      ),
                    )
                  : _subTab == 0
                      ? ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          itemCount: _surahs.length,
                          itemBuilder: (context, i) {
                            final s = _surahs[i];
                            return Card(
                              color: const Color(0x440B1D2C),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFF0F766E),
                                  child: Text('${s['number']}'),
                                ),
                                title: Text(
                                  '${s['name']}',
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text(
                                  'ژمارەی ئایەت: ${s['numberOfAyahs']}',
                                  style: const TextStyle(color: Colors.white70),
                                ),
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => SurahDetailPage(
                                        number: s['number'] as int,
                                        title: s['name'] as String,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            );
                          },
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.all(12),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            childAspectRatio: 1.5,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                          itemCount: _names.length,
                          itemBuilder: (context, i) {
                            final n = _names[i];
                            return Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0x550B1D2C),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '${n['name']}',
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.amberAccent,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${n['en']?['meaning'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 12, color: Colors.white70),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }
}

class SurahDetailPage extends StatefulWidget {
  final int number;
  final String title;
  const SurahDetailPage({super.key, required this.number, required this.title});

  @override
  State<SurahDetailPage> createState() => _SurahDetailPageState();
}

class _SurahDetailPageState extends State<SurahDetailPage> {
  List<dynamic> _ayahs = [];
  bool _loading = true;
  double _fontSize = 22;

  @override
  void initState() {
    super.initState();
    _fetchSurah();
  }

  Future<void> _fetchSurah() async {
    try {
      final res = await http.get(
        Uri.parse('https://api.alquran.cloud/v1/surah/${widget.number}'),
      );
      if (res.statusCode == 200) {
        _ayahs = jsonDecode(res.body)['data']['ayahs'] as List<dynamic>;
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A2444),
        appBar: AppBar(
          title: Text(widget.title),
          backgroundColor: const Color(0xFF0F766E),
          actions: [
            IconButton(
              icon: const Icon(Icons.text_decrease),
              onPressed: () =>
                  setState(() => _fontSize = math.max(16, _fontSize - 2)),
            ),
            IconButton(
              icon: const Icon(Icons.text_increase),
              onPressed: () =>
                  setState(() => _fontSize = math.min(34, _fontSize + 2)),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _ayahs.length,
                itemBuilder: (context, i) {
                  final a = _ayahs[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      '${a['text']} ﴿${a['numberInSurah']}﴾',
                      style: TextStyle(fontSize: _fontSize, height: 1.9),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class MosqueSkyBackground extends StatelessWidget {
  const MosqueSkyBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _MosquePainter(),
      child: Container(),
    );
  }
}

class _MosquePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFF0A2444),
          Color(0xFF144E7A),
          Color(0xFF6B7B8C),
          Color(0xFFD69F5C),
        ],
        stops: [0.0, 0.45, 0.78, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, skyPaint);

    final mosquePaint = Paint()..color = const Color(0x88161F2C);
    final h = size.height;
    final w = size.width;
    final base = h * 0.90;

    final path = Path()
      ..moveTo(0, h)
      ..lineTo(0, base)
      ..lineTo(w * 0.10, base)
      ..lineTo(w * 0.11, h * 0.50)
      ..lineTo(w * 0.13, h * 0.43)
      ..lineTo(w * 0.15, h * 0.50)
      ..lineTo(w * 0.16, base)
      ..lineTo(w * 0.24, base)
      ..quadraticBezierTo(w * 0.30, h * 0.76, w * 0.36, base)
      ..lineTo(w * 0.38, base)
      ..quadraticBezierTo(w * 0.50, h * 0.68, w * 0.62, base)
      ..lineTo(w * 0.64, base)
      ..quadraticBezierTo(w * 0.70, h * 0.76, w * 0.76, base)
      ..lineTo(w * 0.84, base)
      ..lineTo(w * 0.85, h * 0.54)
      ..lineTo(w * 0.87, h * 0.47)
      ..lineTo(w * 0.89, h * 0.54)
      ..lineTo(w * 0.90, base)
      ..lineTo(w, base)
      ..lineTo(w, h)
      ..close();

    canvas.drawPath(path, mosquePaint);
    canvas.drawRect(rect, Paint()..color = const Color(0x33000000));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class PrayerCalculator {
  static double _dtr(double d) => (d * math.pi) / 180.0;
  static double _rtd(double r) => (r * 180.0) / math.pi;
  static double _dsin(double d) => math.sin(_dtr(d));
  static double _dcos(double d) => math.cos(_dtr(d));
  static double _dtan(double d) => math.tan(_dtr(d));
  static double _darcsin(double x) => _rtd(math.asin(x.clamp(-1.0, 1.0)));
  static double _darccos(double x) => _rtd(math.acos(x.clamp(-1.0, 1.0)));
  static double _darctan2(double y, double x) => _rtd(math.atan2(y, x));
  static double _darccot(double x) => _rtd(math.atan(1.0 / x));

  static double _fix(double a, double b) {
    a = a - b * (a / b).floor();
    return a < 0 ? a + b : a;
  }

  static double qiblaDirection(double lat, double lng) {
    const kaabaLat = 21.4225;
    const kaabaLng = 39.8262;
    final phiK = _dtr(kaabaLat);
    final phi = _dtr(lat);
    final deltaL = _dtr(kaabaLng - lng);
    final y = math.sin(deltaL);
    final x = math.cos(phi) * math.tan(phiK) - math.sin(phi) * math.cos(deltaL);
    return _fix(_rtd(math.atan2(y, x)), 360.0);
  }

  static double _julianDate(int year, int month, int day) {
    if (month <= 2) {
      year -= 1;
      month += 12;
    }
    int a = (year / 100).floor();
    int b = 2 - a + (a / 4).floor();
    return (365.25 * (year + 4716)).floor() +
        (30.6001 * (month + 1)).floor() +
        day +
        b -
        1524.5;
  }

  static List<double> _sunPosition(double jd) {
    double d = jd - 2451545.0;
    double g = _fix(357.529 + 0.98560028 * d, 360.0);
    double q = _fix(280.459 + 0.98564736 * d, 360.0);
    double l = _fix(q + 1.915 * _dsin(g) + 0.020 * _dsin(2 * g), 360.0);
    double e = 23.439 - 0.00000036 * d;
    double ra = _fix(_darctan2(_dcos(e) * _dsin(l), _dcos(l)) / 15.0, 24.0);
    double decl = _darcsin(_dsin(e) * _dsin(l));
    double eqt = q / 15.0 - ra;
    return [decl, eqt];
  }

  static double _sunAngleTime(
      double jd, double lat, double angle, double t, bool ccw) {
    final pos = _sunPosition(jd + t);
    double decl = pos[0];
    double eqt = pos[1];
    double noon = _fix(12.0 - eqt, 24.0);
    double cosH = (-_dsin(angle) - _dsin(decl) * _dsin(lat)) /
        (_dcos(decl) * _dcos(lat));
    double h = _darccos(cosH) / 15.0;
    return noon + (ccw ? -h : h);
  }

  static double _asrTime(double jd, double lat, double t) {
    final pos = _sunPosition(jd + t);
    double decl = pos[0];
    double angle = -_darccot(1.0 + _dtan((lat - decl).abs()));
    return _sunAngleTime(jd, lat, angle, t, false);
  }

  static List<Map<String, dynamic>> calculate(
    DateTime date,
    double lat,
    double lng,
    double tz, {
    bool useAwqafKurdistan = true,
    int globalOffset = 0,
  }) {
    double jd = _julianDate(date.year, date.month, date.day) - lng / 360.0;

    final fajrAngle = useAwqafKurdistan ? 14.5 : 18.0;
    final ishaAngle = useAwqafKurdistan ? 15.5 : 17.5;

    double fajr = _sunAngleTime(jd, lat, fajrAngle, 5 / 24, true);
    double sunrise = _sunAngleTime(jd, lat, 0.833, 6 / 24, true);
    double dhuhr = _fix(12.0 - _sunPosition(jd + 12 / 24)[1], 24.0);
    double asr = _asrTime(jd, lat, 14 / 24);
    double maghrib = _sunAngleTime(jd, lat, 0.833, 18 / 24, false);
    double isha = _sunAngleTime(jd, lat, ishaAngle, 19 / 24, false);

    final fAdj = useAwqafKurdistan ? 2 : 0;
    final sAdj = useAwqafKurdistan ? 5 : 0;
    final dAdj = useAwqafKurdistan ? 11 : 0;
    final aAdj = useAwqafKurdistan ? 4 : 0;
    final mAdj = useAwqafKurdistan ? 6 : 0;
    final iAdj = useAwqafKurdistan ? 2 : 0;

    DateTime toTime(double h, int adj) {
      h = _fix(h + tz - lng / 15.0, 24.0);
      int totalMin = (h * 60).round() + adj + globalOffset;
      return DateTime(date.year, date.month, date.day)
          .add(Duration(minutes: totalMin));
    }

    return [
      {'name': 'بانگی بەیانی', 'time': toTime(fajr, fAdj)},
      {'name': 'خۆرهەڵاتن', 'time': toTime(sunrise, sAdj)},
      {'name': 'بانگی نیوەڕۆ', 'time': toTime(dhuhr, dAdj)},
      {'name': 'بانگی عەسر', 'time': toTime(asr, aAdj)},
      {'name': 'بانگی ئێوارە', 'time': toTime(maghrib, mAdj)},
      {'name': 'بانگی خەوتنان', 'time': toTime(isha, iAdj)},
    ];
  }

  static String getKurdishWeekday(DateTime date) {
    const days = [
      '',
      'دوو شەممە',
      'سێ شەممە',
      'چوار شەممە',
      'پێنج شەممە',
      'هەینی',
      'شەممە',
      'یەک شەممە',
    ];
    return days[date.weekday];
  }

  static String getHijriDate(DateTime date) {
    int jd = (_julianDate(date.year, date.month, date.day) + 0.5).floor();
    int l = jd - 1948440 + 10633;
    int n = ((l - 1) / 10631).floor();
    l = l - 10631 * n + 354;
    int j = ((10985 - l) / 5316).floor() * ((50 * l) / 17719).floor() +
        (l / 5670).floor() * ((43 * l) / 15238).floor();
    l = l -
        ((30 - j) / 15).floor() * ((17719 * j) / 50).floor() -
        (j / 16).floor() * ((15238 * j) / 43).floor() +
        29;
    int month = ((24 * l) / 709).floor();
    int day = l - ((709 * month) / 24).floor();
    int year = 30 * n + j - 30;

    const months = [
      '',
      'مُحَرَّم',
      'صَفَر',
      'رَبِيع الأَوَّل',
      'رَبِيع الثَّانِي',
      'جُمَادَى الأُولَى',
      'جُمَادَى الآخِرَة',
      'رَجَب',
      'شَعْبَان',
      'رَمَضَان',
      'شَوَّال',
      'ذُو القَعْدَة',
      'ذُو الحِجَّة',
    ];
    return '$day ${months[month]} $year';
  }
}
