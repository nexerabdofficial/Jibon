import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'dart:io';
import 'dart:convert';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
part 'v03_pages.dart';
part 'v04_modules.dart';
final appNavigatorKey = GlobalKey<NavigatorState>();
final alarmAudio = AudioPlayer();
int? pendingAlarmRoutineId;

late Database db;
final notifier = FlutterLocalNotificationsPlugin();
const green = Color(0xff116149);
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  final root = await getDatabasesPath();
  db = await openDatabase(p.join(root, 'jibon_v1.db'), version: 2,
      onCreate: (d, _) async {
    await d.execute(
        'CREATE TABLE routines(id INTEGER PRIMARY KEY AUTOINCREMENT,title TEXT NOT NULL,time TEXT NOT NULL,days TEXT NOT NULL,voice TEXT,enabled INTEGER NOT NULL DEFAULT 1)');
    await d.execute(
        'CREATE TABLE events(id INTEGER PRIMARY KEY AUTOINCREMENT,routine_id INTEGER NOT NULL,day TEXT NOT NULL,status TEXT NOT NULL,UNIQUE(routine_id,day))');
    await d.execute(
        'CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,amount INTEGER NOT NULL,category TEXT NOT NULL,note TEXT NOT NULL,created TEXT NOT NULL,source TEXT,source_id INTEGER)');
    await d.execute(
        'CREATE TABLE shopping(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,price INTEGER NOT NULL,done INTEGER NOT NULL DEFAULT 0,posted INTEGER NOT NULL DEFAULT 0)');
    await d.execute(
        'CREATE TABLE medicines(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,time TEXT NOT NULL,note TEXT NOT NULL,photo TEXT,enabled INTEGER NOT NULL DEFAULT 1)');
    await d.execute(
        'CREATE TABLE medicine_logs(id INTEGER PRIMARY KEY AUTOINCREMENT,medicine_id INTEGER NOT NULL,day TEXT NOT NULL,status TEXT NOT NULL,UNIQUE(medicine_id,day))');
  }, onUpgrade: (d, old, current) async {
    if (old < 2) {
      await d.execute(
          'CREATE TABLE profiles(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL UNIQUE)');
      await d.insert('profiles', {'id': 1, 'name': 'My Routine'});
      await d.execute(
          'ALTER TABLE routines ADD COLUMN profile_id INTEGER NOT NULL DEFAULT 1');
      await d.execute(
          'ALTER TABLE shopping ADD COLUMN quantity REAL NOT NULL DEFAULT 1');
      await d.execute(
          "ALTER TABLE shopping ADD COLUMN unit TEXT NOT NULL DEFAULT 'pcs'");
      await d.execute(
          'CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,kind TEXT NOT NULL,UNIQUE(name,kind))');
      for (final name in ['Salary', 'Business', 'Bonus']) {
        await d.insert('categories', {'name': name, 'kind': 'income'});
      }
      for (final name in [
        'Bazar',
        'Electricity Bill',
        'Rent',
        'Food',
        'Other'
      ]) {
        await d.insert('categories', {'name': name, 'kind': 'expense'});
      }
    }
  });
  // Fresh installs also need the v2 schema additions.
  await db.execute(
      'CREATE TABLE IF NOT EXISTS profiles(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL UNIQUE)');
  await db.insert('profiles', {'id': 1, 'name': 'My Routine'},
      conflictAlgorithm: ConflictAlgorithm.ignore);
  await db.execute(
      'CREATE TABLE IF NOT EXISTS categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,kind TEXT NOT NULL,UNIQUE(name,kind))');
  for (final name in ['Salary', 'Business', 'Bonus']) {
    await db.insert('categories', {'name': name, 'kind': 'income'},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }
  for (final name in ['Bazar', 'Electricity Bill', 'Rent', 'Food', 'Other']) {
    await db.insert('categories', {'name': name, 'kind': 'expense'},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }
  final routineColumns = await db.rawQuery('PRAGMA table_info(routines)');
  if (!routineColumns.any((c) => c['name'] == 'profile_id')) {
    await db.execute(
        'ALTER TABLE routines ADD COLUMN profile_id INTEGER NOT NULL DEFAULT 1');
  }
  final routineToneColumns = await db.rawQuery('PRAGMA table_info(routines)');
  if (!routineToneColumns.any((c) => c['name'] == 'alarm_tone')) {
    await db.execute("ALTER TABLE routines ADD COLUMN alarm_tone TEXT NOT NULL DEFAULT 'classic'");
  }
  final shoppingColumns = await db.rawQuery('PRAGMA table_info(shopping)');
  if (!shoppingColumns.any((c) => c['name'] == 'quantity')) {
    await db.execute(
        'ALTER TABLE shopping ADD COLUMN quantity REAL NOT NULL DEFAULT 1');
  }
  if (!shoppingColumns.any((c) => c['name'] == 'unit')) {
    await db.execute(
        "ALTER TABLE shopping ADD COLUMN unit TEXT NOT NULL DEFAULT 'pcs'");
  }
  await db.execute('''CREATE TABLE IF NOT EXISTS utility_bills(
    id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT NOT NULL,
    amount INTEGER NOT NULL, due_date TEXT NOT NULL,
    account TEXT NOT NULL DEFAULT '', photo TEXT,
    paid INTEGER NOT NULL DEFAULT 0, posted INTEGER NOT NULL DEFAULT 0
  )''');
  await db.execute('CREATE TABLE IF NOT EXISTS todos(id INTEGER PRIMARY KEY AUTOINCREMENT,title TEXT NOT NULL,due_date TEXT,done INTEGER NOT NULL DEFAULT 0,created TEXT NOT NULL)');
  await db.execute('CREATE TABLE IF NOT EXISTS loans(id INTEGER PRIMARY KEY AUTOINCREMENT,kind TEXT NOT NULL,name TEXT NOT NULL,amount INTEGER NOT NULL,remaining INTEGER NOT NULL,date TEXT NOT NULL)');
  final loanColumns = await db.rawQuery('PRAGMA table_info(loans)');
  if (!loanColumns.any((c) => c['name'] == 'due_date')) {
    await db.execute('ALTER TABLE loans ADD COLUMN due_date TEXT');
  }
  await db.execute('CREATE TABLE IF NOT EXISTS loan_payments(id INTEGER PRIMARY KEY AUTOINCREMENT,loan_id INTEGER NOT NULL,amount INTEGER NOT NULL,date TEXT NOT NULL)');
  // Migration-safe accounting: existing loans are not back-posted automatically.
  await db.execute('CREATE TABLE IF NOT EXISTS wallet_settings(key TEXT PRIMARY KEY, amount INTEGER NOT NULL)');
  await db.insert('wallet_settings', {'key': 'opening_balance', 'amount': 0}, conflictAlgorithm: ConflictAlgorithm.ignore);
  final toneCols = await db.rawQuery('PRAGMA table_info(routines)');
  if (!toneCols.any((c) => c['name'] == 'tone_volume')) {
    await db.execute('ALTER TABLE routines ADD COLUMN tone_volume REAL NOT NULL DEFAULT 0.85');
  }
  if (!toneCols.any((c) => c['name'] == 'duck_volume')) {
    await db.execute('ALTER TABLE routines ADD COLUMN duck_volume REAL NOT NULL DEFAULT 0.20');
  }
  if (!toneCols.any((c) => c['name'] == 'voice_volume')) {
    await db.execute('ALTER TABLE routines ADD COLUMN voice_volume REAL NOT NULL DEFAULT 1.0');
  }
  await db.execute('CREATE TABLE IF NOT EXISTS special_days(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT NOT NULL,title TEXT NOT NULL,event_date TEXT NOT NULL,remind_before INTEGER NOT NULL DEFAULT 1,alarm INTEGER NOT NULL DEFAULT 0)');
  await db.execute('CREATE TABLE IF NOT EXISTS news_sources(name TEXT PRIMARY KEY,enabled INTEGER NOT NULL DEFAULT 1)');
  tzdata.initializeTimeZones();
  try {
    final zone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(zone));
  } catch (_) {
    tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));
  }
  if (Platform.isAndroid) {
    await notifier.initialize(
      const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      onDidReceiveNotificationResponse: (response) async {
        if (response.payload?.startsWith('routine:') != true) return;
        final id = int.tryParse(response.payload!.substring(8));
        if (id == null) return;
        final rows = await db.query('routines', where: 'id=?', whereArgs: [id]);
        if (rows.isNotEmpty) {
          appNavigatorKey.currentState?.push(MaterialPageRoute(
            builder: (_) => VoiceAlarmScreen(routine: rows.first)));
        }
      },
    );
    final androidNotifications = notifier
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidNotifications?.requestNotificationsPermission();
    await androidNotifications?.requestExactAlarmsPermission();
    await androidNotifications?.requestFullScreenIntentPermission();
    final launch = await notifier.getNotificationAppLaunchDetails();
    final payload = launch?.notificationResponse?.payload;
    if (launch?.didNotificationLaunchApp == true && payload?.startsWith('routine:') == true) {
      pendingAlarmRoutineId = int.tryParse(payload!.substring(8));
    }
  }
  runApp(const Jibon());
}

const _alarmChannel = MethodChannel('jibon/alarm');

Future<void> scheduleDaily(
  int id,
  String time,
  String title, {
  bool medicine = false,
  String alarmTone = 'classic',
}) async {
  if (!Platform.isAndroid) return;
  final bits = time.split(':').map(int.parse).toList();
  final rows = medicine ? <Map<String,Object?>>[] : await db.query('routines', where: 'id=?', whereArgs: [id]);
  final voice = rows.isNotEmpty ? (rows.first['voice'] as String?) : null;
  await _alarmChannel.invokeMethod('scheduleDaily', {
    'id': medicine ? 100000 + id : id,
    'hour': bits[0],
    'minute': bits[1],
    'title': title,
    'voice': voice ?? '',
    'tone': alarmTone,
    'toneVolume': rows.isNotEmpty ? (rows.first['tone_volume'] as num? ?? 0.85).toDouble() : 0.85,
    'duckVolume': rows.isNotEmpty ? (rows.first['duck_volume'] as num? ?? 0.20).toDouble() : 0.20,
    'voiceVolume': rows.isNotEmpty ? (rows.first['voice_volume'] as num? ?? 1.0).toDouble() : 1.0,
    'routineId': medicine ? -1 : id,
  });
}


// Wallet is cash on hand, distinct from income/expense performance.
Future<int> walletBalance([DatabaseExecutor? executor]) async {
  final q = executor ?? db;
  final opening = await q.query('wallet_settings', columns: ['amount'], where: 'key=?', whereArgs: ['opening_balance']);
  final amounts = await q.rawQuery('SELECT COALESCE(SUM(amount),0) AS total FROM transactions');
  return (opening.isEmpty ? 0 : (opening.first['amount'] as num).toInt()) + (amounts.first['total'] as num).toInt();
}

Future<void> postLoanWalletEntry(DatabaseExecutor tx, int amount, int loanId, String action, String name) async {
  // Idempotent source reference prevents accidental duplicate postings.
  final exists = await tx.query('transactions', columns: ['id'], where: 'source=? AND source_id=?', whereArgs: [action, loanId], limit: 1);
  if (exists.isNotEmpty) throw StateError('এই লেনদেন আগেই হিসাবভুক্ত হয়েছে');
  if (amount < 0 && await walletBalance(tx) < -amount) {
    throw StateError('পয়সার থলিতে পর্যাপ্ত টাকা নেই। আগে Opening Balance দিন।');
  }
  await tx.insert('transactions', {
    'amount': amount, 'category': action, 'note': name,
    'created': DateTime.now().toIso8601String(), 'source': action, 'source_id': loanId,
  });
}

class Jibon extends StatelessWidget {
  const Jibon({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'JIBON • জীবন',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff11634d)),
          visualDensity: VisualDensity.standard,
          splashFactory: InkRipple.splashFactory,
          appBarTheme: const AppBarTheme(backgroundColor: Color(0xfff6f8f7), foregroundColor: Color(0xff163e34), elevation: 0, centerTitle: false),
          cardTheme: CardThemeData(color: Colors.white, elevation: 0, clipBehavior: Clip.antiAlias, margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 10), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Color(0xffe5eee9)))),
          inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xffdfebe5))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xff11634d), width: 1.6)), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16))),
          filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
          outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
          dialogTheme: DialogThemeData(backgroundColor: const Color(0xfff8faf9), insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
          listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 5), iconColor: Color(0xff11634d)),
          chipTheme: ChipThemeData(backgroundColor: const Color(0xffeaf5ef), selectedColor: const Color(0xffccead9), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(44, 44))),
          iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(44, 44))),
          dividerTheme: const DividerThemeData(color: Color(0xffe4ede8), thickness: 1),
          useMaterial3: true,
          scaffoldBackgroundColor: const Color(0xfff6f8f7)),
      home: const Shell());
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  int refresh = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final id = pendingAlarmRoutineId;
      pendingAlarmRoutineId = null;
      if (id == null || !mounted) return;
      final rows = await db.query('routines', where: 'id=?', whereArgs: [id]);
      if (rows.isNotEmpty && mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => VoiceAlarmScreen(routine: rows.first)));
      }
    });
  }
  void reload() {
    setState(() => refresh++);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(key: ValueKey('h$refresh'), go: (n) => setState(() => tab = n)),
      V3RoutinePage(key: ValueKey('r$refresh'), changed: reload),
      V3BazarPage(key: ValueKey('b$refresh'), changed: reload),
      V3MoneyPage(key: ValueKey('m$refresh'), changed: reload),
      V3MedicinePage(key: ValueKey('c$refresh'), changed: reload),
      UtilityBillsPage(key: ValueKey('u$refresh'), changed: reload),
      TodoPage(key: ValueKey('t$refresh'), changed: reload),
      LoanPage(key: ValueKey('l$refresh'), changed: reload),
      SpecialDaysPage(key: ValueKey('s$refresh'), changed: reload),
    ];
    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && tab != 0 && mounted) setState(() => tab = 0);
      },
      child: Scaffold(
        appBar: AppBar(
            leading: tab == 0
                ? null
                : IconButton(
                    icon: const Icon(Icons.arrow_back),
                    tooltip: 'আমার জীবন-এ ফিরুন',
                    onPressed: () => setState(() => tab = 0),
                  ),
            title: Text(
                const [
                  'JIBON  •  আমার জীবন',
                  'নিত্যকর্ম',
                  'সওদা',
                  'পয়সার থলি',
                  'ওষুধ',
                  'বিলের খাতা',
                  'করণীয়',
                  'ধার-দেনা',
                  'বিশেষ দিন',
                ][tab],
                style: const TextStyle(fontWeight: FontWeight.bold)),
            backgroundColor: const Color(0xffe6f3ed)),
        body: SafeArea(top: false, bottom: false, child: MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: MediaQuery.textScalerOf(context).clamp(minScaleFactor: 1.0, maxScaleFactor: 1.35)),
          child: pages[tab],
        )),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _HotButton(
                  icon: Icons.add_card_rounded,
                  label: 'আয় / ব্যয়',
                  onTap: () => setState(() => tab = 3),
                ),
                _HotButton(
                  icon: Icons.add_task_rounded,
                  label: 'করণীয়',
                  emphasized: true,
                  onTap: () => setState(() => tab = 6),
                ),
                _HotButton(
                  icon: Icons.shopping_basket_rounded,
                  label: 'বাজার',
                  onTap: () => setState(() => tab = 2),
                ),
              ],
            ),
          ),
        )));
  }
}

class _HotButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool emphasized;
  const _HotButton({required this.icon, required this.label, required this.onTap, this.emphasized = false});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: emphasized ? green : const Color(0xffe6f3ed),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: emphasized ? Colors.white : green),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: emphasized ? Colors.white : const Color(0xff173c31))),
          ]),
        ),
      ),
    );
  }
}

String today() => DateFormat('yyyy-MM-dd').format(DateTime.now());
String taka(int n) => '৳${(n / 100).toStringAsFixed(2)}';
int money(String s) => ((double.tryParse(s) ?? 0) * 100).round();
Widget heading(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
    child: Row(children: [
      Container(width: 5, height: 28, decoration: BoxDecoration(color: green, borderRadius: BorderRadius.circular(8))),
      const SizedBox(width: 10),
      Expanded(child: Text(t, maxLines: 2, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Color(0xff173c31)))),
    ]));
Future<void> ask(BuildContext c, String title, List<Widget> fields,
    Future<void> Function() save) async {
  await showDialog<void>(
      context: c,
      builder: (ctx) => AlertDialog(
              title: Text(title),
              content: SingleChildScrollView(
                  child:
                      Column(mainAxisSize: MainAxisSize.min, children: fields)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () async {
                      try {
                        await save();
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('Could not save: $e')),
                          );
                        }
                      }
                    },
                    child: const Text('Save'))
              ]));
}

Widget entry(TextEditingController c, String label, {TextInputType? type}) =>
    Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: TextField(
            controller: c,
            keyboardType: type,
            decoration: InputDecoration(
                labelText: label, border: const OutlineInputBorder())));

class HomePage extends StatelessWidget {
  final void Function(int) go;

  const HomePage({super.key, required this.go});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<List<Map<String, Object?>>>>(
      future: Future.wait([
        db.rawQuery('SELECT COUNT(*) AS n FROM routines WHERE enabled=1'),
        db.rawQuery(
          'SELECT COALESCE(SUM(amount),0) AS n FROM transactions WHERE created LIKE ?',
          ['${today()}%'],
        ),
        db.rawQuery('SELECT COUNT(*) AS n FROM shopping WHERE done=0'),
        db.rawQuery('SELECT COUNT(*) AS n FROM medicines WHERE enabled=1'),
      ]),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
              child: Text('Dashboard loading failed: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final rows = snapshot.data!;
        final values = [
          '${rows[0].first['n']}',
          taka((rows[1].first['n'] as num).toInt()),
          '${rows[2].first['n']}',
          '${rows[3].first['n']}',
        ];
        const titles = [
          'Active routines',
          'আজকের net change',
          'বাজার বাকি',
          'Medicines',
        ];
        const icons = [
          Icons.alarm_outlined,
          Icons.account_balance_wallet_outlined,
          Icons.shopping_basket_outlined,
          Icons.medication_outlined,
        ];
        const moduleTitles = [
          'নিত্যকর্ম',
          'সওদা',
          'পয়সার থলি',
          'ওষুধ',
          'বিলের খাতা',
          'করণীয়',
          'ধার-দেনা',
          'বিশেষ দিন',
        ];
        const moduleIcons = [
          Icons.record_voice_over_outlined,
          Icons.shopping_cart_outlined,
          Icons.payments_outlined,
          Icons.medication_liquid_outlined,
          Icons.receipt_long_outlined,
          Icons.checklist_outlined,
          Icons.swap_horiz_outlined,
          Icons.celebration_outlined,
        ];

        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final desktop = width >= 760;
            final columns = 2;
            final moduleColumns = 2;
            final horizontal = width < 400 ? 12.0 : 18.0;

            return ListView(
              padding:
                  EdgeInsets.symmetric(horizontal: horizontal, vertical: 14),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 18,
                          ),
                          decoration: BoxDecoration(
                            color: green,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'শুভ দিন! 👋',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 23,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'আপনার জীবন, আপনার নিয়মে।',
                                style: TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'আজকের সারাংশ',
                          style: TextStyle(
                              fontSize: 19, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 10),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: 4,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: columns,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            mainAxisExtent: 116,
                          ),
                          itemBuilder: (context, index) => InkWell(
                            onTap: () => go(const [1, 3, 2, 4][index]),
                            borderRadius: BorderRadius.circular(14),
                            child: Card(
                            margin: EdgeInsets.zero,
                            elevation: 0,
                            color: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(icons[index], color: green, size: 20),
                                  const SizedBox(height: 5),
                                  Text(
                                    values[index],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    titles[index],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        const Text(
                          'আমার জীবন',
                          style: TextStyle(
                              fontSize: 19, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 10),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: 8,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: moduleColumns,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            mainAxisExtent: 100,
                          ),
                          itemBuilder: (context, index) => Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => go(index + 1),
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(moduleIcons[index],
                                        color: green, size: 27),
                                    const SizedBox(height: 8),
                                    Text(
                                      moduleTitles[index],
                                      maxLines: 2,
                                      textAlign: TextAlign.center,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const NewsFeedPanel(),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

String displayTime(String value) {
  try {
    final parsed = DateFormat('HH:mm').parseStrict(value);
    return DateFormat('hh:mm a').format(parsed);
  } catch (_) {
    return value;
  }
}

class RoutinePage extends StatefulWidget {
  final VoidCallback changed;

  const RoutinePage({super.key, required this.changed});

  @override
  State<RoutinePage> createState() => _RoutinePageState();
}

class _RoutinePageState extends State<RoutinePage> {
  final AudioRecorder recorder = AudioRecorder();
  final AudioPlayer player = AudioPlayer();

  String? recorded;
  bool recording = false;

  @override
  void dispose() {
    recorder.dispose();
    player.dispose();
    super.dispose();
  }

  Future<void> add() async {
    final name = TextEditingController();
    final nowTime = TimeOfDay.now();
    final time = TextEditingController(text: '${nowTime.hour.toString().padLeft(2, '0')}:${nowTime.minute.toString().padLeft(2, '0')}');
    recorded = null;

    await ask(
      context,
      'New routine',
      [
        entry(name, 'Routine title'),
        StatefulBuilder(
          builder: (context, refresh) => ListTile(
            leading: const Icon(Icons.access_time),
            title: const Text('Reminder time'),
            subtitle: Text(displayTime(time.text)),
            trailing: const Icon(Icons.edit),
            onTap: () async {
              final parts = time.text.split(':');

              final selected = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(
                  hour: int.parse(parts[0]),
                  minute: int.parse(parts[1]),
                ),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    alwaysUse24HourFormat: false,
                  ),
                  child: child!,
                ),
              );

              if (selected != null) {
                time.text =
                    "${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}";
                refresh(() {});
              }
            },
          ),
        ),
        StatefulBuilder(
          builder: (context, refresh) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Personalized voice (optional)'),
                TextButton.icon(
                  icon: Icon(recording ? Icons.stop : Icons.mic),
                  label: Text(
                    recording ? 'Stop recording' : 'Record voice',
                  ),
                  onPressed: () async {
                    if (recording) {
                      recorded = await recorder.stop();
                      recording = false;
                    } else {
                      if (await recorder.hasPermission()) {
                        final dir = await getApplicationDocumentsDirectory();

                        final path = p.join(
                          dir.path,
                          'voice_${DateTime.now().microsecondsSinceEpoch}.m4a',
                        );

                        await recorder.start(
                          const RecordConfig(
                            encoder: AudioEncoder.aacLc,
                          ),
                          path: path,
                        );
                        recording = true;
                      }
                    }
                    if (context.mounted) refresh(() {});
                  },
                ),
                if (recorded != null)
                  IconButton(
                    icon: const Icon(Icons.play_arrow),
                    onPressed: () async {
                      await player.play(DeviceFileSource(recorded!));
                    },
                  ),
              ],
            );
          },
        ),
      ],
      () async {
        if (recording) {
          recorded = await recorder.stop();
          recording = false;
        }

        if (name.text.trim().isEmpty) {
          throw const FormatException('Routine title is required');
        }

        final valid = RegExp(
          r'^([01]\d|2[0-3]):[0-5]\d$',
        ).hasMatch(time.text);

        if (!valid) {
          throw const FormatException('Use 24-hour time, e.g. 07:45');
        }

        final id = await db.insert('routines', {
          'title': name.text.trim(),
          'time': time.text,
          'days': 'daily',
          'voice': recorded,
          'enabled': 1,
        });

        await scheduleDaily(id, time.text, name.text);
      },
    );

    if (recording) {
      await recorder.stop();
      recording = false;
    }

    // Wait until the dialog route has finished its reverse transition.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    name.dispose();
    time.dispose();
    widget.changed();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: db.query('routines', orderBy: 'time'),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final rows = snapshot.data!;

        return Column(
          children: [
            heading('Routine & Voice'),
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Daily reminders. Recorded voice preview works '
                'inside the app. Background voice playback '
                'is not implemented yet.',
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final r = rows[index];
                  final voice = r['voice'] as String?;

                  return Card(
                    child: ListTile(
                      title: Text(
                        "${displayTime(r['time'] as String)}  ${r['title']}",
                      ),
                      subtitle: Text(
                        voice == null
                            ? 'Default notification'
                            : 'Voice attached',
                      ),
                      leading: const Icon(Icons.alarm),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (voice != null)
                            IconButton(
                              icon: const Icon(Icons.play_arrow),
                              onPressed: () async {
                                await player.play(
                                  DeviceFileSource(voice),
                                );
                              },
                            ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              final id = r['id'] as int;
                              await notifier.cancel(id);
                              await db.delete(
                                'routines',
                                where: 'id=?',
                                whereArgs: [id],
                              );
                              widget.changed();
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: add,
                icon: const Icon(Icons.add),
                label: const Text('Add routine'),
              ),
            ),
          ],
        );
      },
    );
  }
}

class BazarPage extends StatefulWidget {
  final VoidCallback changed;
  const BazarPage({super.key, required this.changed});
  @override
  State<BazarPage> createState() => _BazarPageState();
}

class _CartLine {
  final name = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final unitPrice = TextEditingController();
  String unit = 'pcs';

  int get total {
    final qty = double.tryParse(quantity.text) ?? 0;
    final price = double.tryParse(unitPrice.text) ?? 0;
    return qty > 0 && price > 0 ? (qty * price * 100).round() : 0;
  }

  void dispose() {
    name.dispose();
    quantity.dispose();
    unitPrice.dispose();
  }
}

class _BazarPageState extends State<BazarPage> {
  Future<void> openCart() async {
    final lines = <_CartLine>[_CartLine()];
    String? error;
    bool saving = false;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) {
          Widget field(TextEditingController controller, String hint,
              {double width = 100, bool number = false}) {
            return SizedBox(
              width: width,
              child: TextField(
                controller: controller,
                keyboardType: number
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : TextInputType.text,
                onChanged: (_) => update(() {
                  error = null;
                }),
                decoration: InputDecoration(
                  hintText: hint,
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  border: const OutlineInputBorder(),
                ),
              ),
            );
          }

          final total = lines.fold<int>(0, (sum, line) => sum + line.total);
          return Dialog(
            insetPadding: const EdgeInsets.all(12),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 850, maxHeight: MediaQuery.sizeOf(dialogContext).height * .84),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('সওদার ঝুড়ি',
                        style: TextStyle(
                            fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    const Text('পণ্য, পরিমাণ ও আনুমানিক একক দাম লিখুন'),
                    const SizedBox(height: 14),
                    Expanded(
                      child: LayoutBuilder(builder: (context, bounds) {
                        if (bounds.maxWidth >= 650) {
                          return SingleChildScrollView(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            columnSpacing: 14,
                            horizontalMargin: 8,
                            columns: const [
                              DataColumn(label: Text('পণ্য')),
                              DataColumn(label: Text('পরিমাণ')),
                              DataColumn(label: Text('একক')),
                              DataColumn(label: Text('দর (৳)')),
                              DataColumn(label: Text('মোট')),
                              DataColumn(label: Text('বাদ')),
                            ],
                            rows: [
                              for (var i = 0; i < lines.length; i++)
                                DataRow(cells: [
                                  DataCell(field(lines[i].name, 'যেমন: চাল',
                                      width: 175)),
                                  DataCell(field(lines[i].quantity, '1',
                                      width: 80, number: true)),
                                  DataCell(DropdownButton<String>(
                                    value: lines[i].unit,
                                    items: const [
                                      'pcs',
                                      'kg',
                                      'g',
                                      'ltr',
                                      'pkt',
                                      'dozen'
                                    ]
                                        .map((u) => DropdownMenuItem(
                                            value: u, child: Text(u)))
                                        .toList(),
                                    onChanged: (v) => update(() {
                                      lines[i].unit = v ?? 'pcs';
                                    }),
                                  )),
                                  DataCell(field(lines[i].unitPrice, '0',
                                      width: 95, number: true)),
                                  DataCell(Text(taka(lines[i].total))),
                                  DataCell(IconButton(
                                    tooltip: 'Remove item',
                                    icon: const Icon(Icons.delete_outline,
                                        color: Colors.red),
                                    onPressed: saving
                                        ? null
                                        : () => update(() {
                                              final removed = lines.removeAt(i);
                                              // Keep controllers alive until the dialog closes.
                                              discarded.add(removed);
                                              if (lines.isEmpty)
                                                lines.add(_CartLine());
                                            }),
                                  )),
                                ]),
                            ],
                          ),
                        ),
                      );
                        }
                        return ListView.separated(
                          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                          itemCount: lines.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final line = lines[i];
                            return Card(
                              margin: EdgeInsets.zero,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    CircleAvatar(radius: 15, backgroundColor: const Color(0xffe6f3ed), child: Text('${i + 1}', style: const TextStyle(color: green))),
                                    const SizedBox(width: 10),
                                    Expanded(child: Text('পণ্য ${i + 1}', style: const TextStyle(fontWeight: FontWeight.w700))),
                                    IconButton(tooltip: 'পণ্য বাদ দিন', onPressed: saving ? null : () => update(() {
                                      discarded.add(lines.removeAt(i));
                                      if (lines.isEmpty) lines.add(_CartLine());
                                    }), icon: const Icon(Icons.delete_outline, color: Colors.red)),
                                  ]),
                                  TextField(controller: line.name, onChanged: (_) => update(() => error = null), decoration: const InputDecoration(labelText: 'পণ্যের নাম', hintText: 'যেমন: চাল')),
                                  const SizedBox(height: 10),
                                  Row(children: [
                                    Expanded(child: TextField(controller: line.quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => update(() => error = null), decoration: const InputDecoration(labelText: 'পরিমাণ'))),
                                    const SizedBox(width: 8),
                                    Expanded(child: DropdownButtonFormField<String>(value: line.unit, isExpanded: true, decoration: const InputDecoration(labelText: 'একক'), items: ['pcs','kg','g','ltr','pkt','dozen'].map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(), onChanged: (v) => update(() => line.unit = v ?? 'pcs'))),
                                  ]),
                                  const SizedBox(height: 10),
                                  Row(children: [
                                    Expanded(child: TextField(controller: line.unitPrice, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => update(() => error = null), decoration: const InputDecoration(labelText: 'একক দর (৳)'))),
                                    const SizedBox(width: 10),
                                    Expanded(child: Text('মোট ${taka(line.total)}', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700, color: green))),
                                  ]),
                                ]),
                              ),
                            );
                          },
                        );
                      }),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: saving
                            ? null
                            : () => update(() => lines.add(_CartLine())),
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text('আরও পণ্য যোগ করুন'),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xffe6f3ed),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('মোট ${lines.length}টি পণ্য',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          Text('আনুমানিক ${taka(total)}',
                              style: const TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(error!,
                            style: const TextStyle(color: Colors.red)),
                      ),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                          child: OutlinedButton(
                        onPressed: saving
                            ? null
                            : () => Navigator.pop(dialogContext, false),
                        child: const Text('Cancel'),
                      )),
                      const SizedBox(width: 10),
                      Expanded(
                          child: FilledButton.icon(
                        icon: const Icon(Icons.check_circle_outline),
                        label: Text(saving ? 'Saving...' : 'Final OK'),
                        onPressed: saving
                            ? null
                            : () async {
                                final valid = lines.every((l) {
                                  final qty = double.tryParse(l.quantity.text);
                                  final rate =
                                      double.tryParse(l.unitPrice.text);
                                  return l.name.text.trim().isNotEmpty &&
                                      qty != null &&
                                      qty > 0 &&
                                      rate != null &&
                                      rate > 0 &&
                                      l.total > 0;
                                });
                                if (!valid) {
                                  update(() => error =
                                      'প্রতিটি পণ্যের নাম, পরিমাণ ও দাম ঠিকভাবে দিন।');
                                  return;
                                }
                                update(() {
                                  saving = true;
                                  error = null;
                                });
                                try {
                                  await db.transaction((txn) async {
                                    for (final l in lines) {
                                      await txn.insert('shopping', {
                                        'name': l.name.text.trim(),
                                        'quantity':
                                            double.parse(l.quantity.text),
                                        'unit': l.unit,
                                        'price': l.total,
                                        'done': 0,
                                        'posted': 0,
                                      });
                                    }
                                  });
                                  if (dialogContext.mounted)
                                    Navigator.pop(dialogContext, true);
                                } catch (e) {
                                  update(() {
                                    saving = false;
                                    error = 'Save failed: $e';
                                  });
                                }
                              },
                      )),
                    ]),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 400));
    for (final l in [...lines, ...discarded]) {
      l.dispose();
    }
    discarded.clear();
    if (saved == true && mounted) widget.changed();
  }

  final List<_CartLine> discarded = [];
  bool posting = false;

  Future<void> postChecked() async {
    if (posting) return;
    setState(() => posting = true);
    try {
      int count = 0;
      int sum = 0;
      await db.transaction((txn) async {
        final rows = await txn.query('shopping',
            where: 'done=1 AND posted=0', orderBy: 'id ASC');
        count = rows.length;
        sum = rows.fold<int>(0, (v, r) => v + (r['price'] as int));
        if (count == 0) return;
        await txn.insert('transactions', {
          'amount': -sum,
          'category': 'Bazar',
          'note':
              'সওদা ($count items): ${rows.map((r) => r['name']).join(', ')}',
          'created': DateTime.now().toIso8601String(),
          'source': 'shopping_batch',
        });
        for (final r in rows) {
          await txn.update('shopping', {'posted': 1},
              where: 'id=? AND posted=0', whereArgs: [r['id']]);
        }
      });
      if (mounted) {
        widget.changed();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(count == 0
              ? 'Post করার মতো নতুন checked পণ্য নেই।'
              : '$countটি পণ্যের ${taka(sum)} পয়সার থলিতে Bazar expense হিসেবে যোগ হয়েছে।'),
        ));
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Posting failed: $e')));
    } finally {
      if (mounted) setState(() => posting = false);
    }
  }

  Future<void> editShoppingItem(Map<String, Object?> item) async {
    if (item['posted'] == 1) return;
    final name = TextEditingController(text: '${item['name']}');
    final qty = TextEditingController(text: '${item['quantity'] ?? 1}');
    final oldQuantity = (item['quantity'] as num?)?.toDouble() ?? 1;
    final unitPrice = TextEditingController(
      text: oldQuantity > 0 ? ((item['price'] as int) / 100 / oldQuantity).toStringAsFixed(2) : '0',
    );
    var unit = '${item['unit'] ?? 'pcs'}';
    String? error;
    final saved = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) => AlertDialog(
        title: const Text('পণ্য ও আনুমানিক দাম পরিবর্তন'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'পণ্যের নাম')),
          const SizedBox(height: 12),
          TextField(controller: qty, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'পরিমাণ')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(initialValue: ['pcs','kg','g','ltr','pkt','dozen'].contains(unit) ? unit : 'pcs',
            decoration: const InputDecoration(labelText: 'একক'),
            items: ['pcs','kg','g','ltr','pkt','dozen'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) { if (v != null) unit = v; }),
          const SizedBox(height: 12),
          TextField(controller: unitPrice, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'আনুমানিক একক দর (৳)')),
          if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('বাতিল')),
          FilledButton(onPressed: () async {
            final q = double.tryParse(qty.text);
            final price = double.tryParse(unitPrice.text);
            if (name.text.trim().isEmpty || q == null || q <= 0 || price == null || price < 0) {
              update(() => error = 'সঠিক নাম, পরিমাণ ও দাম লিখুন'); return;
            }
            try {
              await db.update('shopping', {'name': name.text.trim(), 'quantity': q,
                'unit': unit, 'price': (q * price * 100).round()},
                where: 'id=? AND posted=0', whereArgs: [item['id']]);
              if (ctx.mounted) Navigator.pop(ctx, true);
            } catch (e) { update(() => error = 'Save failed: $e'); }
          }, child: const Text('সেভ')),
        ],
      ),
    ));
    await Future<void>.delayed(const Duration(milliseconds: 400));
    name.dispose(); qty.dispose(); unitPrice.dispose();
    if (saved == true && mounted) widget.changed();
  }

  String shoppingFilter = 'pending';

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, Object?>>>(
    future: db.query('shopping', orderBy: 'posted ASC, id DESC'),
    builder: (context, snapshot) {
      final rows = snapshot.data ?? <Map<String, Object?>>[];
      final planned = rows.where((r) => r['posted'] != 1).toList();
      final posted = rows.where((r) => r['posted'] == 1).toList();
      final budget = planned.fold<int>(0, (a, r) => a + (r['price'] as int));
      final checked = planned.where((r) => r['done'] == 1)
          .fold<int>(0, (a, r) => a + (r['price'] as int));
      final boughtCount = planned.where((r) => r['done'] == 1).length;
      final visible = shoppingFilter == 'posted' ? posted
          : shoppingFilter == 'all' ? [...planned, ...posted] : planned;
      const emerald = Color(0xff0e684f);
      Widget stat(String title, String value, IconData icon) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .13), borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: Colors.white70, size: 18),
            const SizedBox(height: 7),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white))),
            const SizedBox(height: 3),
            Text(title, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
        ),
      );
      return Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(children: [
          Expanded(child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              const Text('সওদার ঝুড়ি', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              const Text('বাজারের পরিকল্পনা, কেনাকাটা ও খরচ এক জায়গায়', style: TextStyle(color: Colors.black54, fontSize: 12)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xff0e684f), Color(0xff168769)]),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [Icon(Icons.shopping_basket_outlined, color: Colors.white), SizedBox(width: 8),
                    Text('আজকের বাজার পরিকল্পনা', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16))]),
                  const SizedBox(height: 14),
                  Row(children: [
                    stat('পরিকল্পিত', taka(budget), Icons.receipt_long_outlined),
                    const SizedBox(width: 8),
                    stat('কেনা হয়েছে', taka(checked), Icons.check_circle_outline),
                    const SizedBox(width: 8),
                    stat('বাকি', taka(budget - checked), Icons.pending_actions_outlined),
                  ]),
                  const SizedBox(height: 14),
                  ClipRRect(borderRadius: BorderRadius.circular(12), child: LinearProgressIndicator(
                    value: planned.isEmpty ? 0 : boughtCount / planned.length,
                    minHeight: 7, backgroundColor: Colors.white24, color: const Color(0xffb6f0cf))),
                  const SizedBox(height: 7),
                  Text('$boughtCount / ${planned.length}টি পণ্য কেনা হয়েছে', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ]),
              ),
              const SizedBox(height: 17),
              Row(children: [
                const Expanded(child: Text('বাজারের তালিকা', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                Text('${visible.length}টি পণ্য', style: const TextStyle(color: Colors.black54, fontSize: 12)),
              ]),
              const SizedBox(height: 10),
              SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
                for (final f in [('pending','চলতি তালিকা'), ('posted','হিসাবভুক্ত'), ('all','সব পণ্য')])
                  Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
                    label: Text(f.$2), selected: shoppingFilter == f.$1,
                    onSelected: (_) => setState(() => shoppingFilter = f.$1),
                    selectedColor: const Color(0xffd8f1e4),
                    labelStyle: TextStyle(color: shoppingFilter == f.$1 ? emerald : Colors.black87,
                      fontWeight: shoppingFilter == f.$1 ? FontWeight.w700 : FontWeight.normal),
                  )),
              ])),
              const SizedBox(height: 10),
              if (!snapshot.hasData)
                const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()))
              else if (visible.isEmpty)
                Padding(padding: const EdgeInsets.symmetric(vertical: 40), child: Column(children: [
                  const Icon(Icons.shopping_cart_outlined, color: emerald, size: 50),
                  const SizedBox(height: 10),
                  Text(shoppingFilter == 'posted' ? 'এখনো কোনো হিসাবভুক্ত পণ্য নেই' : 'ঝুড়ি খালি, নতুন পণ্য যোগ করুন', textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  if (shoppingFilter != 'posted') FilledButton.tonalIcon(onPressed: openCart,
                    icon: const Icon(Icons.add), label: const Text('পণ্য যোগ করুন')),
                ]))
              else for (final r in visible)
                Card(
                  margin: const EdgeInsets.only(bottom: 9),
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
                  child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7), child: Row(children: [
                    Checkbox(
                      value: r['done'] == 1,
                      activeColor: emerald,
                      onChanged: r['posted'] == 1 ? null : (v) async {
                        await db.update('shopping', {'done': v == true ? 1 : 0},
                          where: 'id=? AND posted=0', whereArgs: [r['id']]);
                        widget.changed();
                      },
                    ),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${r['name']}', maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700,
                          decoration: r['done'] == 1 ? TextDecoration.lineThrough : null)),
                      const SizedBox(height: 4),
                      Text('${r['quantity'] ?? 1} ${r['unit'] ?? 'pcs'}${r['posted'] == 1 ? '  •  হিসাবভুক্ত' : ''}',
                        style: const TextStyle(fontSize: 12, color: Colors.black54)),
                    ])),
                    const SizedBox(width: 5),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(taka(r['price'] as int), style: const TextStyle(color: emerald, fontWeight: FontWeight.w800, fontSize: 15)),
                      if (r['posted'] == 1) const Icon(Icons.verified_rounded, color: emerald, size: 18),
                    ]),
                    if (r['posted'] != 1) PopupMenuButton<String>(
                      tooltip: 'পণ্যের অপশন', icon: const Icon(Icons.more_vert, size: 21),
                      onSelected: (action) async {
                        if (action == 'edit') {
                          await editShoppingItem(r);
                        } else if (action == 'delete') {
                          await db.delete('shopping', where: 'id=? AND posted=0', whereArgs: [r['id']]);
                          widget.changed();
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('পণ্য ও দাম পরিবর্তন')),
                        PopupMenuItem(value: 'delete', child: Text('পণ্য মুছে ফেলুন')),
                      ],
                    ),
                  ])),
                ),
              const SizedBox(height: 6),
            ],
          )),
          SafeArea(top: false, child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: Row(children: [
              Expanded(child: OutlinedButton.icon(onPressed: openCart,
                icon: const Icon(Icons.add_shopping_cart_outlined), label: const Text('পণ্য যোগ'))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton.icon(
                onPressed: posting || boughtCount == 0 ? null : postChecked,
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: FittedBox(fit: BoxFit.scaleDown, child: Text(posting ? 'হিসাব হচ্ছে...' : 'খরচ হিসাবভুক্ত')),
              )),
            ]),
          )),
        ]),
      ));
    },
  );

}

class MoneyPage extends StatefulWidget {
  final VoidCallback changed;
  const MoneyPage({super.key, required this.changed});
  @override
  State<MoneyPage> createState() => _MoneyPageState();
}

class _MoneyPageState extends State<MoneyPage> {
  Future<void> add(bool income) async {
    final amount = TextEditingController(),
        cat = TextEditingController(text: income ? 'Income' : 'Other'),
        note = TextEditingController();
    await ask(context, income ? 'Add income' : 'Add expense', [
      entry(amount, 'Amount ৳', type: TextInputType.number),
      entry(cat, 'Category'),
      entry(note, 'Note')
    ], () async {
      final n = money(amount.text);
      if (n > 0)
        await db.insert('transactions', {
          'amount': income ? n : -n,
          'category': cat.text,
          'note': note.text,
          'created': DateTime.now().toIso8601String()
        });
    });
    widget.changed();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: db.query('transactions', orderBy: 'id DESC'),
      builder: (c, s) {
        final rows = s.data ?? [];
        final sum = rows.fold<int>(0, (a, r) => a + (r['amount'] as int));
        return Column(children: [
          heading('PocketBD • Money'),
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Recorded net balance change: ${taka(sum)}',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)))),
          Expanded(
              child: !s.hasData
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      children: rows
                          .map((r) => ListTile(
                              title: Text(r['category'] as String),
                              subtitle: Text(r['note'] as String),
                              trailing: Text(taka(r['amount'] as int),
                                  style: TextStyle(
                                      color: (r['amount'] as int) < 0
                                          ? Colors.red
                                          : green))))
                          .toList())),
          Row(children: [
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: FilledButton(
                        onPressed: () => add(false),
                        child: const Text('Expense')))),
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: OutlinedButton(
                        onPressed: () => add(true),
                        child: const Text('Income'))))
          ])
        ]);
      });
}

class MedicinePage extends StatefulWidget {
  final VoidCallback changed;
  const MedicinePage({super.key, required this.changed});
  @override
  State<MedicinePage> createState() => _MedicinePageState();
}

class _MedicinePageState extends State<MedicinePage> {
  Future<void> add() async {
    final name = TextEditingController(),
        time = TextEditingController(text: '08:00'),
        note = TextEditingController();
    await ask(context, 'Medicine reminder', [
      entry(name, 'Medicine name'),
      entry(time, 'Time HH:mm'),
      entry(note, 'Prescription instructions (optional)')
    ], () async {
      if (name.text.trim().isEmpty ||
          !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(time.text)) return;
      final id = await db.insert('medicines', {
        'name': name.text.trim(),
        'time': time.text,
        'note': note.text,
        'enabled': 1
      });
      await scheduleDaily(id, time.text, 'ওষুধের সময় হয়েছে', medicine: true);
    });
    widget.changed();
  }

  Future<void> mark(int id, String status) async {
    await db.insert(
        'medicine_logs', {'medicine_id': id, 'day': today(), 'status': status},
        conflictAlgorithm: ConflictAlgorithm.replace);
    widget.changed();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: db.query('medicines', orderBy: 'time'),
      builder: (c, s) => Column(children: [
            heading('Medicine Care'),
            const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                    'Reminder only. Follow the prescription. Never double a missed dose based on this app.')),
            Expanded(
                child: !s.hasData
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        children: s.data!
                            .map((r) => Card(
                                child: ListTile(
                                    title: Text('${r['time']}  ${r['name']}'),
                                    subtitle: Text(r['note'] as String),
                                    trailing: PopupMenuButton<String>(
                                        onSelected: (v) async {
                                          if (v == 'delete') {
                                            await notifier.cancel(
                                                100000 + (r['id'] as int));
                                            await db.delete('medicines',
                                                where: 'id=?',
                                                whereArgs: [r['id']]);
                                            widget.changed();
                                          } else {
                                            await mark(r['id'] as int, v);
                                          }
                                        },
                                        itemBuilder: (c) => const [
                                              PopupMenuItem(
                                                  value: 'taken',
                                                  child: Text('Taken today')),
                                              PopupMenuItem(
                                                  value: 'skipped',
                                                  child: Text('Skipped today')),
                                              PopupMenuItem(
                                                  value: 'delete',
                                                  child: Text('Delete'))
                                            ]))))
                            .toList())),
            Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                    onPressed: add,
                    icon: const Icon(Icons.add),
                    label: const Text('Add medicine')))
          ]));
}
