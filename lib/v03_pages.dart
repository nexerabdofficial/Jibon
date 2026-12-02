part of 'main.dart';

// JIBON v0.3: local profiles, shopping estimates, category reporting and photos.
// All amounts are stored in integer paisa; all reminders store 24-hour HH:mm.
Future<void> v3Message(BuildContext context, String message) async {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

String v3CurrentTime() {
  final now = TimeOfDay.now();
  return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
}

const Map<String, String> v3AlarmTones = {
  'classic': 'Classic Alarm',
  'digital': 'Digital',
  'bell': 'Bell',
  'gentle': 'Gentle',
};

Future<String?> chooseCustomAlarmTone() async {
  final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['mp3', 'm4a', 'wav', 'ogg']);
  if (result == null || result.files.single.path == null) return null;
  final source = File(result.files.single.path!);
  final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'custom_alarm_tones'));
  await dir.create(recursive: true);
  final ext = p.extension(source.path).toLowerCase();
  final saved = p.join(dir.path, 'alarm_${DateTime.now().microsecondsSinceEpoch}$ext');
  await source.copy(saved);
  return saved;
}

Widget routineAudioControls(StateSetter refresh, double toneVolume, double duckVolume, double voiceVolume,
    void Function(double) onTone, void Function(double) onDuck, void Function(double) onVoice) {
  Widget control(String title, double value, void Function(double) update) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('$title: ${(value * 100).round()}%'),
      Slider(value: value.clamp(0.0, 1.0), onChanged: (v) => refresh(() => update(v))),
    ]);
  return Column(children: [
    control('অ্যালার্ম টোন', toneVolume, onTone),
    control('ভয়েস চলার সময় টোন', duckVolume, onDuck),
    control('রেকর্ড করা ভয়েস', voiceVolume, onVoice),
  ]);
}

Future<bool> v3Form(
    BuildContext context,
    String title,
    List<Widget> Function(StateSetter refresh) content,
    Future<void> Function() save) async {
  bool saving = false;
  return await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, refresh) => AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 390,
                child: Column(
                    mainAxisSize: MainAxisSize.min, children: content(refresh)),
              ),
            ),
            actions: [
              TextButton(
                  onPressed:
                      saving ? null : () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel')),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        refresh(() => saving = true);
                        try {
                          await save();
                          if (dialogContext.mounted)
                            Navigator.pop(dialogContext, true);
                        } catch (error) {
                          if (dialogContext.mounted) {
                            ScaffoldMessenger.of(dialogContext).showSnackBar(
                                SnackBar(content: Text('$error')));
                            refresh(() => saving = false);
                          }
                        }
                      },
                child: Text(saving ? 'Saving...' : 'Save'),
              ),
            ],
          ),
        ),
      ) ??
      false;
}

Widget v3TimePicker(
        BuildContext context, String value, ValueChanged<String> onChanged) =>
    ListTile(
      leading: const Icon(Icons.access_time),
      title: const Text('Reminder time'),
      subtitle: Text(displayTime(value)),
      onTap: () async {
        final bits = value.split(':');
        final chosen = await showTimePicker(
          context: context,
          initialTime:
              TimeOfDay(hour: int.parse(bits[0]), minute: int.parse(bits[1])),
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: false),
            child: child!,
          ),
        );
        if (chosen != null) {
          onChanged(
              '${chosen.hour.toString().padLeft(2, '0')}:${chosen.minute.toString().padLeft(2, '0')}');
        }
      },
    );

class V3RoutinePage extends StatefulWidget {
  final VoidCallback changed;
  const V3RoutinePage({super.key, required this.changed});
  @override
  State<V3RoutinePage> createState() => _V3RoutinePageState();
}

class _V3RoutinePageState extends State<V3RoutinePage> {
  final AudioRecorder recorder = AudioRecorder();
  final AudioPlayer player = AudioPlayer();
  int selectedProfile = 1;
  bool recording = false;
  String? recorded;

  @override
  void dispose() {
    recorder.dispose();
    player.dispose();
    super.dispose();
  }

  Future<void> addProfile() async {
    final name = TextEditingController();
    final ok = await v3Form(context, 'New routine profile',
        (_) => [entry(name, 'Profile name (e.g. Nayfa)')], () async {
      if (name.text.trim().isEmpty)
        throw const FormatException('Enter a profile name');
      final id = await db.insert('profiles', {'name': name.text.trim()});
      selectedProfile = id;
    });
    name.dispose();
    if (ok) widget.changed();
  }

  Future<void> addRoutine() async {
    final name = TextEditingController();
    String time = v3CurrentTime();
    String alarmTone = 'classic';
    double toneVolume = 0.85, duckVolume = 0.20, voiceVolume = 1.0;
    recorded = null;
    final ok = await v3Form(
        context,
        'New routine',
        (refresh) => [
              entry(name, 'Routine title'),
              v3TimePicker(
                  context, time, (value) => refresh(() => time = value)),
              DropdownButtonFormField<String>(
                value: alarmTone,
                decoration: const InputDecoration(labelText: 'Alarm tone', border: OutlineInputBorder()),
                items: [...v3AlarmTones.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))), if (!v3AlarmTones.containsKey(alarmTone)) DropdownMenuItem(value: alarmTone, child: const Text('Custom tone'))],
                onChanged: (v) => refresh(() => alarmTone = v ?? 'classic'),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.library_music_outlined),
                label: const Text('ফোন থেকে নিজের টোন বাছুন'),
                onPressed: () async {
                  try { final file = await chooseCustomAlarmTone(); if (file != null) refresh(() => alarmTone = file); }
                  catch (e) { if (mounted) v3Message(context, 'Tone: $e'); }
                },
              ),
              routineAudioControls(refresh, toneVolume, duckVolume, voiceVolume,
                (v) => toneVolume = v, (v) => duckVolume = v, (v) => voiceVolume = v),
              TextButton.icon(
                icon: const Icon(Icons.volume_up),
                label: const Text('Preview alarm tone'),
                onPressed: () async { await player.stop(); await player.play(v3AlarmTones.containsKey(alarmTone) ? AssetSource('alarm_$alarmTone.wav') : DeviceFileSource(alarmTone)); },
              ),
              TextButton.icon(
                icon: Icon(recording ? Icons.stop : Icons.mic),
                label: Text(recording
                    ? 'Stop voice recording'
                    : 'Record personalized voice'),
                onPressed: () async {
                  try {
                    if (recording) {
                      recorded = await recorder.stop();
                      recording = false;
                    } else {
                      if (!await recorder.hasPermission())
                        throw StateError('Microphone permission unavailable');
                      final dir = await getApplicationDocumentsDirectory();
                      final file = p.join(dir.path,
                          'jibon_voice_${DateTime.now().microsecondsSinceEpoch}.m4a');
                      await recorder.start(
                          const RecordConfig(encoder: AudioEncoder.aacLc),
                          path: file);
                      recording = true;
                    }
                    refresh(() {});
                  } catch (e) {
                    if (mounted) v3Message(context, 'Voice: $e');
                  }
                },
              ),
              if (recorded != null)
                TextButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Preview recording'),
                  onPressed: () => player.play(DeviceFileSource(recorded!)),
                ),
            ], () async {
      if (name.text.trim().isEmpty)
        throw const FormatException('Routine title required');
      if (recording) {
        recorded = await recorder.stop();
        recording = false;
      }
      final id = await db.insert('routines', {
        'title': name.text.trim(),
        'time': time,
        'days': 'daily',
        'voice': recorded,
        'enabled': 1,
        'profile_id': selectedProfile,
        'alarm_tone': alarmTone,
        'tone_volume': toneVolume,
        'duck_volume': duckVolume,
        'voice_volume': voiceVolume,
      });
      try {
        await scheduleDaily(id, time, name.text.trim(), alarmTone: alarmTone);
      } catch (e) {
        if (mounted)
          v3Message(
              context, 'Routine saved, notification scheduling failed: $e');
      }
    });
    if (recording) {
      await recorder.stop();
      recording = false;
    }
    name.dispose();
    if (ok) widget.changed();
  }

  Future<void> editRoutine(Map<String, Object?> item) async {
    final name = TextEditingController(text: item['title'] as String? ?? '');
    String time = item['time'] as String? ?? v3CurrentTime();
    String alarmTone = item['alarm_tone'] as String? ?? 'classic';
    double toneVolume = (item['tone_volume'] as num? ?? 0.85).toDouble();
    double duckVolume = (item['duck_volume'] as num? ?? 0.20).toDouble();
    double voiceVolume = (item['voice_volume'] as num? ?? 1.0).toDouble();
    String? voicePath = item['voice'] as String?;
    recorded = voicePath;
    final ok = await v3Form(
      context,
      'Edit routine',
      (refresh) => [
        entry(name, 'Routine title'),
        v3TimePicker(context, time, (value) => refresh(() => time = value)),
        DropdownButtonFormField<String>(
          value: alarmTone,
          decoration: const InputDecoration(labelText: 'Alarm tone', border: OutlineInputBorder()),
          items: [...v3AlarmTones.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))), if (!v3AlarmTones.containsKey(alarmTone)) DropdownMenuItem(value: alarmTone, child: const Text('Custom tone'))],
          onChanged: (v) => refresh(() => alarmTone = v ?? 'classic'),
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.library_music_outlined),
          label: const Text('ফোন থেকে নিজের টোন বাছুন'),
          onPressed: () async {
            try { final file = await chooseCustomAlarmTone(); if (file != null) refresh(() => alarmTone = file); }
            catch (e) { if (mounted) v3Message(context, 'Tone: $e'); }
          },
        ),
        routineAudioControls(refresh, toneVolume, duckVolume, voiceVolume,
          (v) => toneVolume = v, (v) => duckVolume = v, (v) => voiceVolume = v),
        TextButton.icon(
          icon: const Icon(Icons.volume_up), label: const Text('Preview alarm tone'),
          onPressed: () async { await player.stop(); await player.play(v3AlarmTones.containsKey(alarmTone) ? AssetSource('alarm_$alarmTone.wav') : DeviceFileSource(alarmTone)); },
        ),
        TextButton.icon(
          icon: Icon(recording ? Icons.stop : Icons.mic),
          label: Text(recording ? 'Stop voice recording' : (recorded == null ? 'Record personalized voice' : 'Re-record voice')),
          onPressed: () async {
            try {
              if (recording) {
                recorded = await recorder.stop(); recording = false;
              } else {
                if (!await recorder.hasPermission()) throw StateError('Microphone permission denied');
                final dir = await getApplicationDocumentsDirectory();
                final file = p.join(dir.path, 'jibon_voice_${DateTime.now().microsecondsSinceEpoch}.m4a');
                await recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: file);
                recording = true;
              }
              refresh(() {});
            } catch (e) { if (mounted) v3Message(context, 'Voice recording failed: $e'); }
          },
        ),
        if (recorded != null && File(recorded!).existsSync()) Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          TextButton.icon(icon: const Icon(Icons.play_arrow), label: const Text('Preview voice'), onPressed: () => player.play(DeviceFileSource(recorded!))),
          TextButton.icon(icon: const Icon(Icons.delete_outline), label: const Text('Remove voice'), onPressed: () => refresh(() => recorded = null)),
        ]),
      ],
      () async {
        if (name.text.trim().isEmpty) throw const FormatException('Routine title required');
        final id = item['id'] as int;
        await db.update('routines', {
          'title': name.text.trim(),
          'time': time,
          'voice': recorded,
          'alarm_tone': alarmTone,
        'tone_volume': toneVolume,
        'duck_volume': duckVolume,
        'voice_volume': voiceVolume,
        }, where: 'id=?', whereArgs: [id]);
        if (Platform.isAndroid) {
          await notifier.cancel(id);
          await scheduleDaily(id, time, name.text.trim(), alarmTone: alarmTone);
        }
      },
    );
    name.dispose();
    if (ok) widget.changed();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<List<Map<String, Object?>>>>(
    future: Future.wait([
      db.query('profiles', orderBy: 'id'),
      db.query('routines', where: 'profile_id=?', whereArgs: [selectedProfile], orderBy: 'time'),
    ]),
    builder: (context, snapshot) {
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final profiles = snapshot.data![0];
      final routines = snapshot.data![1];
      return Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('আমার নিত্যকর্ম', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 5),
            const Text('সময়মতো কাজ, ভয়েস ও অ্যালার্ম', style: TextStyle(color: Colors.black54)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: const Color(0xff0e684f), borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                const Icon(Icons.alarm_on_rounded, color: Colors.white, size: 32),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${routines.length}টি নিত্যকর্ম', style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.bold)),
                  Text('${routines.where((r) => r['voice'] != null).length}টিতে নিজস্ব ভয়েস আছে', style: const TextStyle(color: Colors.white70)),
                ])),
              ]),
            ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: DropdownButtonFormField<int>(
                key: ValueKey(selectedProfile),
                initialValue: profiles.any((x) => x['id'] == selectedProfile) ? selectedProfile : 1,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'ব্যক্তি / ফোল্ডার', prefixIcon: Icon(Icons.folder_shared_outlined)),
                items: profiles.map((x) => DropdownMenuItem<int>(value: x['id'] as int, child: Text('${x['name']}', overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (id) { if (id != null) setState(() => selectedProfile = id); },
              )),
              const SizedBox(width: 8),
              IconButton.filledTonal(tooltip: 'নতুন ফোল্ডার', onPressed: addProfile, icon: const Icon(Icons.person_add_alt_1)),
            ]),
          ]),
        ),
        Expanded(child: routines.isEmpty
          ? const Center(child: Text('এখনো কোনো নিত্যকর্ম নেই\nনিচের বাটনে চাপ দিয়ে যোগ করুন', textAlign: TextAlign.center))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              itemCount: routines.length,
              itemBuilder: (context, i) {
                final item = routines[i];
                final voice = item['voice'] as String?;
                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    leading: const CircleAvatar(backgroundColor: Color(0xffe1f2e9), child: Icon(Icons.notifications_active_outlined, color: Color(0xff0e684f))),
                    title: Text('${item['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${displayTime(item['time'] as String)}  •  ${voice == null ? 'ডিফল্ট অ্যালার্ম' : 'নিজস্ব ভয়েস'}'),
                    onTap: () => editRoutine(item),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'নিত্যকর্মের অপশন',
                      onSelected: (action) async {
                        if (action == 'play' && voice != null) {
                          await player.play(DeviceFileSource(voice));
                        } else if (action == 'edit') {
                          await editRoutine(item);
                        } else if (action == 'delete') {
                          final id = item['id'] as int;
                          if (Platform.isAndroid) await notifier.cancel(id);
                          await db.delete('routines', where: 'id=?', whereArgs: [id]);
                          widget.changed();
                        }
                      },
                      itemBuilder: (_) => [
                        if (voice != null) const PopupMenuItem(value: 'play', child: Text('ভয়েস শুনুন')),
                        const PopupMenuItem(value: 'edit', child: Text('সম্পাদনা')),
                        const PopupMenuItem(value: 'delete', child: Text('মুছে ফেলুন')),
                      ],
                    ),
                  ),
                );
              },
            )),
        SafeArea(top: false, child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: addRoutine, icon: const Icon(Icons.add_alarm_rounded),
            label: const Text('নতুন নিত্যকর্ম যোগ করুন'),
          )),
        )),
      ]);
    },
  );

}

// Use the fully implemented multi-item cart from main.dart.
// BazarPage saves all cart rows in one transaction and posts checked rows
// as a single expense, while preserving the existing shopping table.
class V3BazarPage extends StatelessWidget {
  final VoidCallback changed;
  const V3BazarPage({super.key, required this.changed});

  @override
  Widget build(BuildContext context) => BazarPage(changed: changed);
}

class V3MoneyPage extends StatefulWidget {
  final VoidCallback changed;
  const V3MoneyPage({super.key, required this.changed});
  @override
  State<V3MoneyPage> createState() => _V3MoneyPageState();
}

class _V3MoneyPageState extends State<V3MoneyPage> {
  String _transactionPeriod = 'today';
  String _transactionType = 'all';
  DateTimeRange? _customTransactionRange;

  DateTime? _transactionDate(Map<String, Object?> row) {
    final raw = row['created']?.toString() ?? '';
    return DateTime.tryParse(raw);
  }

  bool _withinTransactionPeriod(Map<String, Object?> row) {
    final date = _transactionDate(row);
    if (date == null) return false;
    final day = DateTime(date.year, date.month, date.day);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (_transactionPeriod == 'today') return day == today;
    if (_transactionPeriod == 'week') {
      final monday = today.subtract(Duration(days: today.weekday - 1));
      return !day.isBefore(monday) && !day.isAfter(today);
    }
    if (_transactionPeriod == 'custom') {
      final range = _customTransactionRange;
      if (range == null) return true;
      final start = DateTime(range.start.year, range.start.month, range.start.day);
      final end = DateTime(range.end.year, range.end.month, range.end.day);
      return !day.isBefore(start) && !day.isAfter(end);
    }
    return day.year == now.year && day.month == now.month;
  }

  Future<void> _chooseTransactionRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: _customTransactionRange ?? DateTimeRange(start: now, end: now),
    );
    if (picked != null && mounted) {
      setState(() { _customTransactionRange = picked; _transactionPeriod = 'custom'; });
    }
  }

  Future<void> addCategory(String kind) async {
    final name = TextEditingController();
    final ok = await v3Form(
        context, 'New $kind category', (_) => [entry(name, 'Category name')],
        () async {
      if (name.text.trim().isEmpty)
        throw const FormatException('Category name required');
      await db.insert('categories', {'name': name.text.trim(), 'kind': kind},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    });
    name.dispose();
    if (ok) widget.changed();
  }

  Future<void> add(bool income) async {
    final amount = TextEditingController(), note = TextEditingController();
    final kind = income ? 'income' : 'expense';
    final cats = await db.query('categories',
        where: 'kind=?', whereArgs: [kind], orderBy: 'name');
    String? category = cats.isNotEmpty ? cats.first['name'] as String : null;
    if (!mounted) return;
    final ok = await v3Form(
        context,
        income ? 'Add income' : 'Add expense',
        (refresh) => [
              entry(amount, 'Amount (৳)',
                  type: const TextInputType.numberWithOptions(decimal: true)),
              DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: cats
                      .map((x) => DropdownMenuItem(
                          value: x['name'] as String,
                          child: Text(x['name'] as String)))
                      .toList(),
                  onChanged: (v) => refresh(() => category = v)),
              entry(note, 'Note'),
            ], () async {
      final value = money(amount.text);
      if (value <= 0 || category == null)
        throw const FormatException('Amount and category required');
      await db.insert('transactions', {
        'amount': income ? value : -value,
        'category': category!,
        'note': note.text.trim(),
        'created': DateTime.now().toIso8601String(),
      });
    });
    amount.dispose();
    note.dispose();
    if (ok) widget.changed();
  }

  Future<void> _setOpeningBalance() async {
    final current = await db.query('wallet_settings', where: 'key=?', whereArgs: ['opening_balance']);
    final amount = TextEditingController(text: ((current.first['amount'] as num) / 100).toStringAsFixed(2));
    if (!mounted) return;
    final ok = await v3Form(context, 'শুরুর টাকা', (_) => [
      const Text('শুধু একবার হাতে থাকা প্রাথমিক টাকা দিন। পরে পরিবর্তন করলে Wallet Balance-ও পরিবর্তিত হবে।'),
      entry(amount, 'Opening Balance (৳)', type: const TextInputType.numberWithOptions(decimal: true)),
    ], () async {
      final value = money(amount.text);
      if (value < 0) throw const FormatException('শুরুর টাকা ঋণাত্মক হতে পারে না');
      await db.update('wallet_settings', {'amount': value}, where: 'key=?', whereArgs: ['opening_balance']);
    });
    amount.dispose();
    if (ok) widget.changed();
  }

  Future<void> report() async {
    final year = DateTime.now().year;
    final rows = await db.rawQuery(
      'SELECT category, SUM(CASE WHEN amount > 0 THEN amount ELSE 0 END) AS income, '
      'SUM(CASE WHEN amount < 0 THEN -amount ELSE 0 END) AS expense '
      "FROM transactions WHERE (source IS NULL OR source NOT LIKE 'loan_%') AND category != 'Opening Balance' AND created >= ? AND created < ? "
      'GROUP BY category ORDER BY category',
      ['$year-01-01', '${year + 1}-01-01'],
    );
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _ModernMoneyReport(rows: rows, year: year),
    ));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, Object?>>>(
    future: db.query('transactions', orderBy: 'id DESC'),
    builder: (context, snap) {
      if (!snap.hasData) return const Center(child: CircularProgressIndicator());
      final rows = snap.data!;
      final performanceRows = rows.where((x) => !(x['source']?.toString().startsWith('loan_') ?? false) && x['category'] != 'Opening Balance').toList();
      final income = performanceRows.fold<int>(0, (a, x) => a + ((x['amount'] as int) > 0 ? x['amount'] as int : 0));
      final expense = performanceRows.fold<int>(0, (a, x) => a + ((x['amount'] as int) < 0 ? -(x['amount'] as int) : 0));
      return ListView(padding: const EdgeInsets.all(16), children: [
        const Text('আমার টাকার হিসাব', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(color: const Color(0xff115846), borderRadius: BorderRadius.circular(24)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('আমার হাতে টাকা (Wallet Balance)', style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 10),
            FutureBuilder<int>(future: walletBalance(), builder: (context, balance) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(taka(balance.data ?? 0), style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)))),
            TextButton.icon(onPressed: _setOpeningBalance, icon: const Icon(Icons.edit_outlined, color: Colors.white), label: const Text('শুরুর টাকা সেট করুন', style: TextStyle(color: Colors.white))),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: _MoneyMetric('মোট আয়', taka(income), Icons.south_west)),
              Expanded(child: _MoneyMetric('মোট ব্যয়', taka(expense), Icons.north_east)),
            ]),
          ]),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _MoneyQuickAction(Icons.add_circle_outline, 'আয় যোগ', () => add(true))),
          const SizedBox(width: 8),
          Expanded(child: _MoneyQuickAction(Icons.remove_circle_outline, 'ব্যয় যোগ', () => add(false))),
          const SizedBox(width: 8),
          Expanded(child: _MoneyQuickAction(Icons.bar_chart, 'রিপোর্ট', report)),
        ]),
        const SizedBox(height: 22),
        const Text('সাম্প্রতিক লেনদেন', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        FutureBuilder<List<Map<String, Object?>>>(
          future: db.query('wallet_settings', where: 'key=?', whereArgs: ['opening_balance']),
          builder: (context, openingSnapshot) {
            if (openingSnapshot.hasError) return Text('ব্যালেন্স পাওয়া যায়নি: ${openingSnapshot.error}');
            if (!openingSnapshot.hasData) return const Center(child: CircularProgressIndicator());
            final openingRows = openingSnapshot.data!;
            final opening = openingRows.isEmpty ? 0 : (openingRows.first['amount'] as num).toInt();
            return _buildTransactionTable(rows, opening);
          },
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: () => addCategory('income'), icon: const Icon(Icons.add), label: const Text('আয়ের ক্যাটাগরি')),
        OutlinedButton.icon(onPressed: () => addCategory('expense'), icon: const Icon(Icons.add), label: const Text('ব্যয়ের ক্যাটাগরি')),
      ]);
    },
  );
  Widget _buildTransactionTable(List<Map<String, Object?>> rows, int openingBalance) {
    // Calculate across ALL transactions, not only the visible date/type filter.
    // Database ID is the posting sequence; do not calculate balances from a
    // date-filtered subtotal (which would reset the balance each day).
    final chronological = [...rows]..sort((a, b) =>
      ((a['id'] as num).toInt()).compareTo((b['id'] as num).toInt()));
    var running = openingBalance;
    final balancesById = <int, int>{};
    for (final row in chronological) {
      running += (row['amount'] as num).toInt();
      balancesById[(row['id'] as num).toInt()] = running;
    }
    final visible = rows.where((row) {
      if (!_withinTransactionPeriod(row)) return false;
      final amount = (row['amount'] as num).toInt();
      return _transactionType == 'all' ||
        (_transactionType == 'income' && amount > 0) ||
        (_transactionType == 'expense' && amount < 0);
    }).toList();
    visible.sort((a, b) => (b['id'] as num).compareTo(a['id'] as num));
    final grouped = <String, List<Map<String, Object?>>>{};
    for (final row in visible) {
      final date = _transactionDate(row);
      final key = date == null ? 'অজানা তারিখ' :
        '${date.day.toString().padLeft(2, '0')}-${date.month.toString().padLeft(2, '0')}-${date.year}';
      grouped.putIfAbsent(key, () => []).add(row);
    }
    final performanceVisible = visible.where((r) => !(r['source']?.toString().startsWith('loan_') ?? false)).toList();
    final totalIncome = performanceVisible.fold<int>(0, (sum, row) {
      final amount = (row['amount'] as num).toInt();
      return sum + (amount > 0 ? amount : 0);
    });
    final totalExpense = performanceVisible.fold<int>(0, (sum, row) {
      final amount = (row['amount'] as num).toInt();
      return sum + (amount < 0 ? -amount : 0);
    });
    const green = Color(0xff137955);
    const red = Color(0xffc3544c);
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final item in const [
            ('today', 'আজ'), ('week', 'এই সপ্তাহ'), ('month', 'এই মাস'), ('custom', 'তারিখ')
          ])
            ChoiceChip(
              label: Text(item.$2, style: const TextStyle(fontSize: 12)),
              selected: _transactionPeriod == item.$1,
              onSelected: (_) {
                if (item.$1 == 'custom') {
                  _chooseTransactionRange();
                } else {
                  setState(() => _transactionPeriod = item.$1);
                }
              },
            ),
        ]),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerRight, child: DropdownButton<String>(
          value: _transactionType,
          underline: const SizedBox.shrink(),
          isDense: true,
          items: const [
            DropdownMenuItem(value: 'all', child: Text('সব লেনদেন')),
            DropdownMenuItem(value: 'income', child: Text('শুধু আয়')),
            DropdownMenuItem(value: 'expense', child: Text('শুধু ব্যয়')),
          ],
          onChanged: (value) { if (value != null) setState(() => _transactionType = value); },
        )),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _tableSummary('আয়', taka(totalIncome), green)),
          const SizedBox(width: 8),
          Expanded(child: _tableSummary('ব্যয়', taka(totalExpense), red)),
          const SizedBox(width: 8),
          Expanded(child: _tableSummary('নিট', taka(totalIncome - totalExpense), const Color(0xff24483d))),
        ]),
        const SizedBox(height: 14),
        Row(children: const [
          Expanded(flex: 5, child: Text('লেনদেন', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
          Expanded(flex: 3, child: Text('আয়', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
          Expanded(flex: 3, child: Text('ব্যয়', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
          Expanded(flex: 4, child: Text('ব্যালেন্স', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
        ]),
        const Divider(),
        if (visible.isEmpty) const Padding(
          padding: EdgeInsets.symmetric(vertical: 22),
          child: Center(child: Text('এই সময়ে কোনো লেনদেন নেই')),
        ),
        for (final entry in grouped.entries) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            color: const Color(0xffeef5f1),
            child: Text(entry.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ),
          for (final row in entry.value) ...[
            InkWell(
              onTap: () => showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
                title: Text('${row['category'] ?? 'লেনদেন'}'),
                content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('পরিমাণ: ${taka(((row['amount'] as num).toInt()).abs())}'),
                  Text('ধরন: ${(row['amount'] as num) >= 0 ? 'আয়' : 'ব্যয়'}'),
                  Text('তারিখ: ${row['created'] ?? ''}'),
                  Text('বিবরণ: ${row['note'] ?? ''}'),
                ]),
                actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('বন্ধ করুন'))],
              )),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 3),
                child: Row(children: [
                  Expanded(flex: 5, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${row['category'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    if ('${row['note'] ?? ''}'.isNotEmpty)
                      Text('${row['note']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: Colors.black54)),
                  ])),
                  Expanded(flex: 3, child: Text((row['amount'] as num) > 0 ? taka((row['amount'] as num).toInt()) : '—',
                    textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, color: green, fontWeight: FontWeight.w700))),
                  Expanded(flex: 3, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text((row['amount'] as num) < 0 ? taka(-(row['amount'] as num).toInt()) : '—',
                    style: const TextStyle(fontSize: 12, color: red, fontWeight: FontWeight.w700)))),
                  Expanded(flex: 4, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(taka(balancesById[(row['id'] as num).toInt()] ?? 0),
                    style: const TextStyle(fontSize: 12, color: Color(0xff24483d), fontWeight: FontWeight.w800)))),
                ]),
              ),
            ),
            const Divider(height: 1),
          ],
          Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3), child: Row(children: [
            const Expanded(flex: 5, child: Text('দিনের মোট', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
            Expanded(flex: 3, child: Text(taka(entry.value.fold<int>(0, (sum, row) {
              final amount = (row['amount'] as num).toInt();
              return sum + (amount > 0 ? amount : 0);
            })), textAlign: TextAlign.right, style: const TextStyle(fontSize: 11, color: green, fontWeight: FontWeight.w700))),
            Expanded(flex: 3, child: Text(taka(entry.value.fold<int>(0, (sum, row) {
              final amount = (row['amount'] as num).toInt();
              return sum + (amount < 0 ? -amount : 0);
            })), textAlign: TextAlign.right, style: const TextStyle(fontSize: 11, color: red, fontWeight: FontWeight.w700))),
            Expanded(flex: 4, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
              child: Text(taka(balancesById[(entry.value.first['id'] as num).toInt()] ?? 0),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)))),
          ])),
        ],
      ]),
    );
  }

  Widget _tableSummary(String label, String value, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
    decoration: BoxDecoration(color: const Color(0xfff2f6f4), borderRadius: BorderRadius.circular(12)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
      const SizedBox(height: 4),
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
        child: Text(value, style: TextStyle(fontSize: 14, color: color, fontWeight: FontWeight.w800))),
    ]),
  );

}

class _MoneyMetric extends StatelessWidget {
  final String label, value;
  final IconData icon;
  const _MoneyMetric(this.label, this.value, this.icon);
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [Icon(icon, color: const Color(0xffa6e9c6), size: 16),
      const SizedBox(width: 5), Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12))]),
    const SizedBox(height: 7),
    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18))),
  ]);
}

class _MoneyQuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback action;
  const _MoneyQuickAction(this.icon, this.label, this.action);
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white, borderRadius: BorderRadius.circular(18),
    child: InkWell(onTap: action, borderRadius: BorderRadius.circular(18),
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 3),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(backgroundColor: const Color(0xffe6f3ed),
            child: Icon(icon, color: const Color(0xff11634d))),
          const SizedBox(height: 7),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ]))),
  );
}

class _ModernMoneyReport extends StatefulWidget {
  final List<Map<String, Object?>> rows;
  final int year;
  const _ModernMoneyReport({required this.rows, required this.year});
  @override
  State<_ModernMoneyReport> createState() => _ModernMoneyReportState();
}

class _ModernMoneyReportState extends State<_ModernMoneyReport> {
  bool income = false;
  @override
  Widget build(BuildContext context) {
    final key = income ? 'income' : 'expense';
    final rows = [...widget.rows]..sort((a,b) => ((b[key] as num?) ?? 0).compareTo((a[key] as num?) ?? 0));
    final total = rows.fold<int>(0, (a,x) => a + ((x[key] as num?)?.toInt() ?? 0));
    return Scaffold(
      appBar: AppBar(title: Text('ক্যাটাগরি রিপোর্ট • ${widget.year}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('বার্ষিক বিশ্লেষণ', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: false, label: Text('ব্যয়')),
            ButtonSegment(value: true, label: Text('আয়'))],
          selected: {income}, onSelectionChanged: (v) => setState(() => income = v.first)),
        const SizedBox(height: 16),
        Container(padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(color: const Color(0xff115846), borderRadius: BorderRadius.circular(22)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(income ? 'এই বছরের মোট আয়' : 'এই বছরের মোট ব্যয়',
              style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 8),
            Text(taka(total), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
          ])),
        const SizedBox(height: 20),
        const Text('ক্যাটাগরি অনুযায়ী', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        if (total == 0) const Padding(padding: EdgeInsets.all(24), child: Text('এই বছরে কোনো হিসাব নেই')),
        ...rows.where((x) => ((x[key] as num?) ?? 0) > 0).map((x) {
          final amount = (x[key] as num).toInt();
          return Card(elevation: 0, color: Colors.white,
            child: Padding(padding: const EdgeInsets.all(16),
              child: Column(children: [
                Row(children: [Expanded(child: Text('${x['category']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                  Text(taka(amount), style: const TextStyle(fontWeight: FontWeight.w700))]),
                const SizedBox(height: 12),
                ClipRRect(borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(value: total == 0 ? 0 : amount / total,
                    minHeight: 9, backgroundColor: const Color(0xffe5f1ec),
                    color: const Color(0xff168469))),
              ])));
        }),
      ]),
    );
  }
}

class V3MedicinePage extends StatefulWidget {
  final VoidCallback changed;
  const V3MedicinePage({super.key, required this.changed});
  @override
  State<V3MedicinePage> createState() => _V3MedicinePageState();
}

class _V3MedicinePageState extends State<V3MedicinePage> {
  Future<void> add() async {
    final name = TextEditingController(), note = TextEditingController();
    String time = '08:00';
    String? photo;
    final picker = ImagePicker();
    final ok = await v3Form(
        context,
        'Add medicine',
        (refresh) => [
              entry(name, 'Medicine name'),
              entry(note, 'Dosage / prescription instructions'),
              v3TimePicker(context, time, (v) => refresh(() => time = v)),
              if (photo != null)
                Padding(
                    padding: const EdgeInsets.all(8),
                    child: Image.file(File(photo!),
                        height: 100,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.broken_image))),
              Wrap(spacing: 8, children: [
                TextButton.icon(
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                    onPressed: () async {
                      try {
                        final file = await picker.pickImage(
                            source: ImageSource.camera,
                            imageQuality: 75,
                            maxWidth: 1200);
                        if (file != null) {
                          final dir = await getApplicationDocumentsDirectory();
                          final dest = p.join(dir.path,
                              'medicine_${DateTime.now().microsecondsSinceEpoch}.jpg');
                          await File(file.path).copy(dest);
                          refresh(() => photo = dest);
                        }
                      } catch (e) {
                        if (mounted) v3Message(context, 'Camera: $e');
                      }
                    }),
                TextButton.icon(
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                    onPressed: () async {
                      try {
                        final file = await picker.pickImage(
                            source: ImageSource.gallery,
                            imageQuality: 75,
                            maxWidth: 1200);
                        if (file != null) {
                          final dir = await getApplicationDocumentsDirectory();
                          final dest = p.join(dir.path,
                              'medicine_${DateTime.now().microsecondsSinceEpoch}.jpg');
                          await File(file.path).copy(dest);
                          refresh(() => photo = dest);
                        }
                      } catch (e) {
                        if (mounted) v3Message(context, 'Gallery: $e');
                      }
                    }),
              ]),
            ], () async {
      if (name.text.trim().isEmpty)
        throw const FormatException('Medicine name required');
      final id = await db.insert('medicines', {
        'name': name.text.trim(),
        'time': time,
        'note': note.text.trim(),
        'photo': photo,
        'enabled': 1,
      });
      try {
        await scheduleDaily(id, time, 'ওষুধের সময় হয়েছে: ${name.text.trim()}',
            medicine: true);
      } catch (e) {
        if (mounted)
          v3Message(
              context, 'Medicine saved; notification scheduling failed: $e');
      }
    });
    name.dispose();
    note.dispose();
    if (ok) widget.changed();
  }

  Future<void> mark(int id, String status) async {
    await db.insert(
        'medicine_logs', {'medicine_id': id, 'day': today(), 'status': status},
        conflictAlgorithm: ConflictAlgorithm.replace);
    widget.changed();
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<List<Map<String, Object?>>>>(
        future: Future.wait([
          db.query('medicines', orderBy: 'time'),
          db.query('medicine_logs', where: 'day=?', whereArgs: [today()])
        ]),
        builder: (context, snap) {
          if (!snap.hasData)
            return const Center(child: CircularProgressIndicator());
          final rows = snap.data![0];
          final logs = snap.data![1];
          return Column(children: [
            heading('Medicine Care'),
            const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                    'Reminder aid only. Follow your prescription; do not double a missed dose.')),
            Expanded(
                child: ListView(
                    children: rows.map((x) {
              final id = x['id'] as int;
              final status = logs
                  .where((log) => log['medicine_id'] == id)
                  .map((log) => log['status'] as String)
                  .firstOrNull;
              final photo = x['photo'] as String?;
              return Card(
                  child: ListTile(
                leading: photo != null && File(photo).existsSync()
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.file(File(photo),
                            width: 52, height: 52, fit: BoxFit.cover))
                    : const Icon(Icons.medication),
                title:
                    Text('${displayTime(x['time'] as String)}  ${x['name']}'),
                subtitle: Text(
                    '${x['note']}${status == null ? '' : '\nToday: $status'}'),
                isThreeLine: status != null,
                trailing: PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'delete') {
                      if (Platform.isAndroid)
                        await notifier.cancel(100000 + id);
                      await db
                          .delete('medicines', where: 'id=?', whereArgs: [id]);
                      widget.changed();
                    } else {
                      await mark(id, v);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'taken', child: Text('Taken today')),
                    PopupMenuItem(
                        value: 'skipped', child: Text('Skipped today')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ));
            }).toList())),
            Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                    onPressed: add,
                    icon: const Icon(Icons.add),
                    label: const Text('Add medicine + photo'))),
          ]);
        },
      );
}


class VoiceAlarmScreen extends StatefulWidget {
  final Map<String, Object?> routine;
  const VoiceAlarmScreen({super.key, required this.routine});
  @override
  State<VoiceAlarmScreen> createState() => _VoiceAlarmScreenState();
}
class _VoiceAlarmScreenState extends State<VoiceAlarmScreen> {
  final AudioPlayer tone = AudioPlayer();
  final AudioPlayer voice = AudioPlayer();
  bool stopped = false;
  @override
  void initState() { super.initState(); _start(); }

  Future<bool> _alarmWait(int seconds) async {
    for (var i = 0; i < seconds * 5; i++) {
      if (!mounted || stopped) return false;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return mounted && !stopped;
  }

  Future<void> _startTone() async {
    if (!mounted || stopped) return;
    await tone.setReleaseMode(ReleaseMode.loop);
    await tone.setVolume((widget.routine['tone_volume'] as num? ?? 0.85).toDouble());
    final alarmTone = widget.routine['alarm_tone'] as String? ?? 'classic';
    await tone.play(v3AlarmTones.containsKey(alarmTone) ? AssetSource('alarm_$alarmTone.wav') : DeviceFileSource(alarmTone));
  }

  Future<void> _start() async {
    try {
      await _startTone();
      final file = widget.routine['voice'] as String?;
      if (file == null || !File(file).existsSync()) return;

      if (!await _alarmWait(4)) return;

      while (mounted && !stopped) {
        try {
          await tone.setVolume((widget.routine['duck_volume'] as num? ?? 0.20).toDouble());
          await voice.setVolume((widget.routine['voice_volume'] as num? ?? 1.0).toDouble());
          await voice.setReleaseMode(ReleaseMode.stop);
          final finished = voice.onPlayerComplete.first;
          await voice.play(DeviceFileSource(file));
          await finished.timeout(
            const Duration(seconds: 90),
            onTimeout: () {},
          );
        } catch (e) {
          debugPrint('Voice playback: $e');
        } finally {
          if (mounted && !stopped) {
            await tone.setVolume((widget.routine['tone_volume'] as num? ?? 0.85).toDouble());
          }
        }
        if (!await _alarmWait(6)) break;
      }
    } catch (e) {
      debugPrint('Alarm error: $e');
    }
  }

  void _stop() { stopped = true; tone.stop(); voice.stop(); Navigator.of(context).pop(); }
  @override
  void dispose() { stopped = true; tone.dispose(); voice.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xffe6f3ed),
    body: SafeArea(child: Center(child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.alarm_on, size: 88, color: green),
        const SizedBox(height: 20),
        Text(displayTime(widget.routine['time'] as String), style: const TextStyle(fontSize: 44, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Text(widget.routine['title'] as String, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24)),
        const SizedBox(height: 35),
        FilledButton.icon(onPressed: _stop, icon: const Icon(Icons.stop), label: const Text('Dismiss alarm')),
      ]),
    ))),
  );
}

class UtilityBillsPage extends StatefulWidget {
  final VoidCallback changed;
  const UtilityBillsPage({super.key, required this.changed});
  @override State<UtilityBillsPage> createState() => _UtilityBillsPageState();
}
class _UtilityBillsPageState extends State<UtilityBillsPage> {
  static const types = ['Electricity', 'Gas', 'Water', 'Phone', 'Internet', 'Credit Card', 'Other'];
  bool busy = false;
  Future<void> addBill() async {
    final amount = TextEditingController();
    final account = TextEditingController();
    String type = types.first;
    DateTime due = DateTime.now().add(const Duration(days: 7));
    String? photo;
    String? extracted;
    bool reading = false;
    if (!mounted) return;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('নতুন বিল'),
      content: SizedBox(width: (MediaQuery.sizeOf(ctx).width - 80).clamp(220.0, 480.0), child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(initialValue: type, decoration: const InputDecoration(labelText: 'Bill type'),
          items: types.map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(),
          onChanged: (v) { if (v != null) refresh(() => type = v); }),
        entry(amount, 'Amount (৳)', type: const TextInputType.numberWithOptions(decimal: true)),
        entry(account, 'Account / reference (optional)'),
        ListTile(title: const Text('Due date'), subtitle: Text(DateFormat('dd MMM yyyy').format(due)),
          trailing: const Icon(Icons.calendar_month), onTap: () async {
            final d = await showDatePicker(context: ctx, initialDate: due,
              firstDate: DateTime(2020), lastDate: DateTime(2100));
            if (d != null) refresh(() => due = d);
          }),
        OutlinedButton.icon(icon: const Icon(Icons.document_scanner), label: Text(reading ? 'Reading...' : 'Scan bill photo'),
          onPressed: reading ? null : () async {
            refresh(() => reading = true);
            try {
              
final source = await showModalBottomSheet<ImageSource>(
  context: ctx,
  builder: (sheetCtx) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.camera_alt),
          title: const Text('Take Photo - Camera'),
          onTap: () => Navigator.pop(sheetCtx, ImageSource.camera),
        ),
        ListTile(
          leading: const Icon(Icons.photo_library),
          title: const Text('Choose from Gallery'),
          onTap: () => Navigator.pop(sheetCtx, ImageSource.gallery),
        ),
      ],
    ),
  ),
);
if (source == null) return;
final picked = await ImagePicker().pickImage(
  source: source,
  imageQuality: 95,
  maxWidth: 2400,
);

              if (picked == null) return;
              final dir = await getApplicationDocumentsDirectory();
              final dest = p.join(dir.path, 'bill_${DateTime.now().microsecondsSinceEpoch}.jpg');
              await File(picked.path).copy(dest);
              photo = dest;
              if (Platform.isAndroid || Platform.isIOS) {
                final reader = TextRecognizer(script: TextRecognitionScript.latin);
                try {
                  final text = (await reader.processImage(InputImage.fromFilePath(dest))).text;
                  extracted = text;
                  final dateMatch = RegExp(r'(?:(?:due\s*date|payment\s*due|last\s*date)[^\n\r\d]{0,25})(\d{1,2}[./-]\d{1,2}[./-]\d{4})', caseSensitive: false).firstMatch(text);
                  if (dateMatch != null) {
                    final parts = dateMatch.group(1)!.split(RegExp(r'[./-]')).map(int.parse).toList();
                    final proposed = DateTime(parts[2], parts[1], parts[0]);
                    if (proposed.year == parts[2] && proposed.month == parts[1] && proposed.day == parts[0]) due = proposed;
                  }
                } finally { await reader.close(); }
              } else {
                extracted = 'OCR requires Android/iOS. Please enter due date manually.';
              }
            } catch (e) { debugPrint('OCR error: $e'); extracted = 'OCR failed. Please enter bill details manually.'; }
            finally { if (ctx.mounted) refresh(() => reading = false); }
          }),
        if (photo != null) Text('Photo attached • Verify amount and due date before saving', style: TextStyle(color: Colors.orange.shade900)),
        if (extracted != null) SizedBox(height: 110, child: SingleChildScrollView(child: SelectableText(extracted!, style: const TextStyle(fontSize: 11)))),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () async {
          final value = money(amount.text);
          if (value <= 0) { v3Message(ctx, 'Enter a valid bill amount'); return; }
          try {
            final id = await db.insert('utility_bills', {
              'type': type, 'amount': value, 'due_date': DateFormat('yyyy-MM-dd').format(due),
              'account': account.text.trim(), 'photo': photo, 'paid': 0, 'posted': 0,
            });
            if (Platform.isAndroid) {
              try {
                final when = due.subtract(const Duration(days: 3));
                final target = tz.TZDateTime(tz.local, when.year, when.month, when.day, 9);
                if (target.isAfter(tz.TZDateTime.now(tz.local))) {
                  await notifier.zonedSchedule(200000 + id, 'JIBON • বিলের সময়',
                    '$type bill due on ${DateFormat('dd MMM yyyy').format(due)}', target,
                    const NotificationDetails(android: AndroidNotificationDetails('jibon_bills', 'Bill reminders', importance: Importance.high)),
                    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle);
                }
              } catch (_) { /* Bill stays saved even if notification permission is unavailable. */ }
            }
            if (ctx.mounted) Navigator.pop(ctx, true);
          } catch (e) { if (ctx.mounted) v3Message(ctx, 'Save failed: $e'); }
        }, child: const Text('Save bill')),
      ],
    )));
    amount.dispose(); account.dispose();
    if (ok == true && mounted) widget.changed();
  }
  Future<void> markPaid(Map<String, Object?> bill) async {
    if (busy || bill['paid'] == 1) return;
    setState(() => busy = true);
    try {
      await db.transaction((tx) async {
        final id = bill['id'] as int;
        final rows = await tx.query('utility_bills', where: 'id=? AND paid=0', whereArgs: [id]);
        if (rows.isEmpty) return;
        await tx.insert('transactions', {
          'amount': -(bill['amount'] as int), 'category': bill['type'] as String,
          'note': 'Utility bill due ${bill['due_date']}${(bill['account'] as String).isEmpty ? '' : ' • ${bill['account']}'}',
          'created': DateTime.now().toIso8601String(), 'source': 'utility_bill', 'source_id': id,
        });
        await tx.update('utility_bills', {'paid': 1, 'posted': 1}, where: 'id=? AND paid=0', whereArgs: [id]);
      });
      if (Platform.isAndroid) await notifier.cancel(200000 + (bill['id'] as int));
      if (mounted) widget.changed();
    } catch (e) { if (mounted) v3Message(context, 'Payment failed: $e'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, Object?>>>(
    future: db.query('utility_bills', orderBy: 'paid ASC, due_date ASC'),
    builder: (context, snap) {
      if (snap.hasError) return Center(child: Text('Bill loading failed: ${snap.error}'));
      if (!snap.hasData) return const Center(child: CircularProgressIndicator());
      final rows = snap.data!;
      return Column(children: [
        heading('বিলের খাতা • Utility Bills'),
        Padding(padding: const EdgeInsets.all(12), child: FilledButton.icon(onPressed: addBill,
          icon: const Icon(Icons.add_a_photo), label: const Text('Add / Scan Bill'))),
        Expanded(child: rows.isEmpty ? const Center(child: Text('No bills yet')) : ListView.builder(
          itemCount: rows.length, itemBuilder: (context, i) {
            final b = rows[i];
            return Card(clipBehavior: Clip.antiAlias, child: ListTile(
              leading: Icon(b['paid'] == 1 ? Icons.check_circle : Icons.receipt_long, color: green),
              title: Text('${b['type']} • ${taka(b['amount'] as int)}'),
              subtitle: Text('Due ${b['due_date']}${b['paid'] == 1 ? ' • Paid' : ''}'),
              trailing: b['paid'] == 1 ? const Icon(Icons.done_all) : TextButton(
                onPressed: busy ? null : () => markPaid(b), child: const Text('Mark paid')),
              onTap: b['photo'] == null ? null : () => showDialog<void>(context: context,
                builder: (ctx) => AlertDialog(content: Image.file(File(b['photo'] as String)),
                  actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))])),
            ));
          })),
      ]);
    },
  );
}
