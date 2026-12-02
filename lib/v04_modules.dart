part of 'main.dart';

class TodoPage extends StatefulWidget {
  final VoidCallback changed;
  const TodoPage({super.key, required this.changed});
  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> {
  int filter = 0;

  Future<void> _form([Map<String, Object?>? existing]) async {
    final controller = TextEditingController(text: existing?['title']?.toString() ?? '');
    DateTime? due = existing?['due_date'] == null ? null : DateTime.tryParse('${existing!['due_date']}');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, updateDialog) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(children: [
            const Icon(Icons.task_alt_rounded, color: green),
            const SizedBox(width: 10),
            Expanded(child: Text(existing == null ? 'নতুন করণীয়' : 'করণীয় সম্পাদনা')),
          ]),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  maxLines: 2,
                  minLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'কাজের নাম', hintText: 'কী করতে হবে?', prefixIcon: Icon(Icons.edit_note_rounded)),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () async {
                    final selected = await showDatePicker(
                      context: dialogContext,
                      initialDate: due ?? DateTime.now(),
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (selected != null) updateDialog(() => due = selected);
                  },
                  icon: const Icon(Icons.event_outlined),
                  label: Text(due == null ? 'শেষ তারিখ (ঐচ্ছিক)' : DateFormat('dd MMM yyyy').format(due!)),
                ),
                if (due != null)
                  TextButton.icon(
                    onPressed: () => updateDialog(() => due = null),
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('তারিখ সরান'),
                  ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('বাতিল')),
            FilledButton.icon(
              onPressed: () async {
                if (controller.text.trim().isEmpty) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(const SnackBar(content: Text('কাজের নাম লিখুন')));
                  return;
                }
                final data = <String, Object?>{
                  'title': controller.text.trim(),
                  'due_date': due == null ? null : DateFormat('yyyy-MM-dd').format(due!),
                };
                try {
                  if (existing == null) {
                    await db.insert('todos', {...data, 'done': 0, 'created': DateTime.now().toIso8601String()});
                  } else {
                    await db.update('todos', data, where: 'id=?', whereArgs: [existing['id']]);
                  }
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text('সংরক্ষণ করা যায়নি: $e')));
                }
              },
              icon: const Icon(Icons.save_outlined),
              label: const Text('সংরক্ষণ'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (saved == true && mounted) { setState(() {}); widget.changed(); }
  }

  Future<void> _toggle(Map<String, Object?> task, bool checked) async {
    try {
      await db.update('todos', {'done': checked ? 1 : 0}, where: 'id=?', whereArgs: [task['id']]);
      if (mounted) setState(() {});
      widget.changed();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('আপডেট করা যায়নি: $e')));
    }
  }

  Future<void> _delete(Map<String, Object?> task) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('কাজটি মুছে ফেলবেন?'),
      content: Text('${task['title']}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('বাতিল')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('মুছে ফেলুন')),
      ],
    ));
    if (confirmed != true) return;
    try {
      await db.delete('todos', where: 'id=?', whereArgs: [task['id']]);
      if (mounted) setState(() {});
      widget.changed();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('মুছে ফেলা যায়নি: $e')));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, Object?>>>(
    future: db.query('todos', orderBy: 'done ASC, id DESC'),
    builder: (context, snapshot) {
      if (snapshot.hasError) return Center(child: Text('করণীয় লোড হয়নি: ${snapshot.error}'));
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final all = snapshot.data!;
      final completed = all.where((r) => r['done'] == 1).length;
      final pending = all.length - completed;
      final visible = all.where((r) => filter == 0 || (filter == 1 ? r['done'] != 1 : r['done'] == 1)).toList();
      return Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('আমার করণীয়', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 3),
            const Text('প্রতিদিনের কাজ গুছিয়ে রাখুন', style: TextStyle(color: Colors.black54)),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: green, borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                const Icon(Icons.task_alt_rounded, size: 34, color: Colors.white),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$pendingটি কাজ বাকি', style: const TextStyle(fontSize: 22, color: Colors.white, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('$completedটি সম্পন্ন  •  মোট ${all.length}টি', style: const TextStyle(color: Colors.white70)),
                ])),
              ]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 0, label: Text('সব')),
                  ButtonSegment(value: 1, label: Text('বাকি')),
                  ButtonSegment(value: 2, label: Text('সম্পন্ন')),
                ],
                selected: {filter},
                onSelectionChanged: (value) => setState(() => filter = value.first),
              )),
            ]),
          ]),
        ),
        Expanded(child: visible.isEmpty
          ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.check_circle_outline_rounded, size: 50, color: green),
              const SizedBox(height: 10),
              Text(filter == 1 ? 'কোনো বাকি কাজ নেই' : filter == 2 ? 'এখনো কোনো কাজ সম্পন্ন হয়নি' : 'এখনো কোনো কাজ যোগ করা হয়নি'),
            ]))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
              itemCount: visible.length,
              itemBuilder: (context, index) {
                final task = visible[index];
                final done = task['done'] == 1;
                final due = task['due_date']?.toString();
                final date = due == null ? null : DateTime.tryParse(due);
                final overdue = !done && date != null && DateUtils.dateOnly(date).isBefore(DateUtils.dateOnly(DateTime.now()));
                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 5),
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    child: Row(children: [
                      Checkbox(value: done, onChanged: (value) => _toggle(task, value == true), activeColor: green),
                      Expanded(child: InkWell(
                        onTap: () => _form(task),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${task['title']}', maxLines: 3, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, decoration: done ? TextDecoration.lineThrough : null, color: done ? Colors.black45 : Colors.black87)),
                            if (date != null) ...[
                              const SizedBox(height: 5),
                              Row(children: [
                                Icon(Icons.event_outlined, size: 14, color: overdue ? Colors.red : Colors.black54),
                                const SizedBox(width: 4),
                                Flexible(child: Text(DateFormat('dd MMM yyyy').format(date), style: TextStyle(fontSize: 12, color: overdue ? Colors.red : Colors.black54))),
                                if (overdue) const Text('  •  সময় পেরিয়েছে', style: TextStyle(fontSize: 11, color: Colors.red)),
                              ]),
                            ],
                          ]),
                        ),
                      )),
                      PopupMenuButton<String>(
                        tooltip: 'কাজের অপশন',
                        onSelected: (action) { if (action == 'edit') _form(task); if (action == 'delete') _delete(task); },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit_outlined), SizedBox(width: 10), Text('সম্পাদনা')])),
                          PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete_outline, color: Colors.red), SizedBox(width: 10), Text('মুছে ফেলুন')])),
                        ],
                      ),
                    ]),
                  ),
                );
              },
            )),
        SafeArea(top: false, child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: () => _form(), icon: const Icon(Icons.add_task_rounded), label: const Text('নতুন কাজ যোগ করুন'),
          )),
        )),
      ]);
    },
  );
}

class LoanPage extends StatefulWidget { final VoidCallback changed; const LoanPage({super.key,required this.changed}); @override State<LoanPage> createState()=>_LoanPageState(); }
class _LoanPageState extends State<LoanPage> with SingleTickerProviderStateMixin {
  late final TabController tabs; @override void initState(){super.initState();tabs=TabController(length:2,vsync:this);} @override void dispose(){tabs.dispose();super.dispose();}
  Future<void> addLoan() async {
    final name = TextEditingController();
    final amount = TextEditingController();
    String kind = tabs.index == 0 ? 'taken' : 'given';
    DateTime date = DateTime.now();
    DateTime? dueDate;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('ধার-দেনা যোগ করুন'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'ধরন', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'taken', child: Text('নিয়েছি')),
                    DropdownMenuItem(value: 'given', child: Text('দিয়েছি')),
                  ],
                  onChanged: (v) => setLocal(() => kind = v!),
                ),
                entry(name, 'নাম'),
                entry(amount, 'Amount', type: const TextInputType.numberWithOptions(decimal: true)),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event),
                  title: Text('তারিখ: ${DateFormat('dd MMM yyyy').format(date)}'),
                  onTap: () async {
                    final d = await showDatePicker(context: ctx, firstDate: DateTime(2000), lastDate: DateTime(2100), initialDate: date);
                    if (d != null) setLocal(() => date = d);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_available),
                  title: Text(dueDate == null ? 'Due Date (ঐচ্ছিক)' : 'Due: ${DateFormat('dd MMM yyyy').format(dueDate!)}'),
                  trailing: dueDate == null ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setLocal(() => dueDate = null)),
                  onTap: () async {
                    final d = await showDatePicker(context: ctx, firstDate: date, lastDate: DateTime(2100), initialDate: dueDate ?? date);
                    if (d != null) setLocal(() => dueDate = d);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final a = money(amount.text);
                if (name.text.trim().isEmpty || a <= 0) return;
                try {
                await db.transaction((tx) async {
                  // A loan changes cash but must not count as income or expense.
                  if (kind == 'given' && await walletBalance(tx) < a) {
                    throw StateError('ধার দেওয়ার মতো পর্যাপ্ত টাকা নেই। পয়সার থলিতে শুরুর টাকা দিন।');
                  }
                  final loanId = await tx.insert('loans', {
                    'kind': kind,
                    'name': name.text.trim(),
                    'amount': a,
                    'remaining': a,
                    'date': DateFormat('yyyy-MM-dd').format(date),
                    'due_date': dueDate == null ? null : DateFormat('yyyy-MM-dd').format(dueDate!),
                  });
                  await postLoanWalletEntry(tx, kind == 'taken' ? a : -a, loanId,
                      kind == 'taken' ? 'loan_taken' : 'loan_given', name.text.trim());
                });
                if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) { if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$e'))); }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    amount.dispose();
    if (ok == true) { setState(() {}); widget.changed(); }
  }
  Future<void> payment(Map<String,Object?> r) async {final c=TextEditingController();final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(r['kind']=='taken'?'ফেরত দিয়েছি':'ফেরত পেয়েছি'),content:entry(c,'Amount',type:const TextInputType.numberWithOptions(decimal:true)),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()async{final a=money(c.text),rem=r['remaining'] as int;if(a<=0||a>rem)return;try { await db.transaction((tx)async{final payId = await tx.insert('loan_payments',{'loan_id':r['id'],'amount':a,'date':DateTime.now().toIso8601String()});await postLoanWalletEntry(tx, r['kind']=='taken' ? -a : a, payId, r['kind']=='taken' ? 'loan_repaid' : 'loan_collected', '${r['name']}');await tx.update('loans',{'remaining':rem-a},where:'id=?',whereArgs:[r['id']]);});if(ctx.mounted)Navigator.pop(ctx,true); } catch(e) { if(ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$e'))); }},child:const Text('OK'))]));c.dispose();if(ok==true){setState((){});widget.changed();}}
  Widget list(String kind) => FutureBuilder<List<Map<String, Object?>>>(
    future: db.query('loans', where: 'kind=?', whereArgs: [kind], orderBy: 'date DESC,id DESC'),
    builder: (context, snapshot) {
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final rows = snapshot.data!;
      final total = rows.fold<int>(0, (sum, row) => sum + (row['remaining'] as int));
      final settled = rows.where((r) => (r['remaining'] as int) == 0).length;
      return Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xff0e684f),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(kind == 'taken' ? 'আমার পরিশোধ বাকি' : 'আমার পাওনা বাকি',
                style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 6),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                child: Text(taka(total), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800))),
              const SizedBox(height: 8),
              Text('মোট ${rows.length}টি হিসাব  •  $settledটি সম্পন্ন',
                style: const TextStyle(color: Colors.white70)),
            ]),
          ),
        ),
        Expanded(child: rows.isEmpty
          ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.account_balance_wallet_outlined, size: 48, color: Color(0xff0e684f)),
              const SizedBox(height: 12),
              const Text('এখনো কোনো ধার-দেনার হিসাব নেই'),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: addLoan, icon: const Icon(Icons.add), label: const Text('নতুন হিসাব যোগ করুন')),
            ]))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
              itemCount: rows.length,
              itemBuilder: (context, i) {
                final r = rows[i];
                final remaining = r['remaining'] as int;
                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        CircleAvatar(backgroundColor: const Color(0xffe1f2e9),
                          child: Icon(kind == 'taken' ? Icons.south_west_rounded : Icons.north_east_rounded,
                            color: const Color(0xff0e684f))),
                        const SizedBox(width: 10),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${r['name']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text('${r['date']}', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                        ])),
                        Flexible(child: FittedBox(fit: BoxFit.scaleDown,
                          child: Text(taka(remaining), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xff0e684f))))),
                      ]),
                      const SizedBox(height: 10),
                      Text('মূল: ${taka(r['amount'] as int)}${r['due_date'] == null ? '' : '  •  শেষ তারিখ: ${r['due_date']}'}',
                        style: const TextStyle(color: Colors.black54, fontSize: 12)),
                      const SizedBox(height: 10),
                      if (remaining == 0)
                        const Row(children: [Icon(Icons.check_circle, color: Color(0xff0e684f), size: 18), SizedBox(width: 6), Text('সম্পূর্ণ পরিশোধিত')])
                      else
                        Align(alignment: Alignment.centerRight, child: FilledButton.tonalIcon(
                          onPressed: () => payment(r),
                          icon: const Icon(Icons.payments_outlined, size: 18),
                          label: Text(kind == 'taken' ? 'ফেরত দিন' : 'আদায় করুন'),
                        )),
                    ]),
                  ),
                );
              },
            )),
      ]);
    },
  );

  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(children: [
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('ধার-দেনা', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          SizedBox(height: 4),
          Text('দেওয়া-নেওয়ার সব হিসাব এক জায়গায়', style: TextStyle(color: Colors.black54)),
        ])),
        IconButton.filled(tooltip: 'নতুন ধার-দেনা', onPressed: addLoan, icon: const Icon(Icons.add)),
      ]),
    ),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TabBar(controller: tabs, tabs: const [
        Tab(text: 'আমি নিয়েছি'),
        Tab(text: 'আমি দিয়েছি'),
      ]),
    ),
    Expanded(child: TabBarView(controller: tabs, children: [list('taken'), list('given')])),
  ]);

}

class SpecialDaysPage extends StatefulWidget {final VoidCallback changed;const SpecialDaysPage({super.key,required this.changed});@override State<SpecialDaysPage> createState()=>_SpecialDaysPageState();}
class _SpecialDaysPageState extends State<SpecialDaysPage>{
  Future<void> schedule(int id,String title,DateTime date,int before,bool alarm) async {if(!Platform.isAndroid)return;var d=date.subtract(Duration(days:before));var target=tz.TZDateTime(tz.local,d.year,d.month,d.day,9);final now=tz.TZDateTime.now(tz.local);if(!target.isAfter(now)){target=tz.TZDateTime(tz.local,date.year+1,date.month,date.day,9).subtract(Duration(days:before));}await notifier.zonedSchedule(300000+id,'JIBON • বিশেষ দিন',title,target,NotificationDetails(android:AndroidNotificationDetails(alarm?'jibon_special_alarm':'jibon_special','বিশেষ দিন',importance:Importance.max,priority:Priority.max,category:alarm?AndroidNotificationCategory.alarm:null)),androidScheduleMode:AndroidScheduleMode.inexactAllowWhileIdle,matchDateTimeComponents:DateTimeComponents.dateAndTime);}
  Future<void> add()async{final title=TextEditingController();String type='Birthday';DateTime date=DateTime.now();bool alarm=false;int before=1;final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setLocal)=>AlertDialog(title:const Text('বিশেষ দিন যোগ করুন'),content:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButtonFormField<String>(initialValue:type,decoration:const InputDecoration(labelText:'ধরন',border:OutlineInputBorder()),items:['Birthday','Anniversary','Special Day'].map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),onChanged:(v)=>setLocal(()=>type=v!)),const SizedBox(height:8),entry(title,'নাম / উপলক্ষ'),ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.cake),title:Text(DateFormat('dd MMM yyyy').format(date)),onTap:()async{final d=await showDatePicker(context:ctx,firstDate:DateTime(1900),lastDate:DateTime(2100),initialDate:date);if(d!=null)setLocal(()=>date=d);}),DropdownButtonFormField<int>(initialValue:before,decoration:const InputDecoration(labelText:'কত আগে মনে করাবে',border:OutlineInputBorder()),items:const [DropdownMenuItem(value:0,child:Text('একই দিন')),DropdownMenuItem(value:1,child:Text('১ দিন আগে')),DropdownMenuItem(value:3,child:Text('৩ দিন আগে')),DropdownMenuItem(value:7,child:Text('৭ দিন আগে'))],onChanged:(v)=>setLocal(()=>before=v!)),SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Alarm চাই'),value:alarm,onChanged:(v)=>setLocal(()=>alarm=v))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()async{if(title.text.trim().isEmpty)return;final id=await db.insert('special_days',{'type':type,'title':title.text.trim(),'event_date':DateFormat('yyyy-MM-dd').format(date),'remind_before':before,'alarm':alarm?1:0});await schedule(id,'${type=='Birthday'?'🎂':type=='Anniversary'?'❤️':'⭐'} ${title.text.trim()}',date,before,alarm);if(ctx.mounted)Navigator.pop(ctx,true);},child:const Text('Save'))])));title.dispose();if(ok==true){setState((){});widget.changed();}}
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, Object?>>>(
      future: db.query('special_days', orderBy: 'event_date ASC'),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snapshot.data!;
        return Column(
          children: [
            heading('বিশেষ দিন'),
            Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton.icon(
                onPressed: add,
                icon: const Icon(Icons.celebration),
                label: const Text('বিশেষ দিন যোগ করুন'),
              ),
            ),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('কোনো বিশেষ দিন নেই'))
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, i) {
                        final r = rows[i];
                        final type = '${r['type']}';
                        final emoji = type == 'Birthday'
                            ? '🎂'
                            : type == 'Anniversary'
                                ? '❤️'
                                : '⭐';
                        final cardColor = type == 'Birthday'
                            ? const Color(0xfffff1f5)
                            : type == 'Anniversary'
                                ? const Color(0xfffff4e8)
                                : const Color(0xffeef7ff);
                        return Card(
                          color: cardColor,
                          child: ListTile(
                            leading: Text(emoji, style: const TextStyle(fontSize: 28)),
                            title: Text('${r['title']}'),
                            subtitle: Text(
                              '${r['event_date']} • ${r['remind_before']} দিন আগে${r['alarm'] == 1 ? ' • Alarm' : ''}',
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                await notifier.cancel(300000 + (r['id'] as int));
                                await db.delete(
                                  'special_days',
                                  where: 'id=?',
                                  whereArgs: [r['id']],
                                );
                                if (mounted) setState(() {});
                                widget.changed();
                              },
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

const officialNewsFeeds = <Map<String, String>>[
  {'name': 'প্রথম আলো', 'feed': 'https://www.prothomalo.com/feed/', 'site': 'https://www.prothomalo.com/'},
  {'name': 'bdnews24.com', 'feed': 'https://bdnews24.com/?widgetName=rssfeed&widgetId=1150&getXmlFeed=true', 'site': 'https://bdnews24.com/'},
  {'name': 'The Daily Star', 'feed': 'https://www.thedailystar.net/frontpage/rss.xml', 'site': 'https://www.thedailystar.net/'},
  {'name': 'Banglanews24', 'feed': 'https://www.banglanews24.com/rss/rss.xml', 'site': 'https://www.banglanews24.com/'},
  {'name': 'যুগান্তর', 'feed': 'https://www.jugantor.com/feed/rss.xml', 'site': 'https://www.jugantor.com/'},
  {'name': 'Jago News 24', 'feed': 'https://www.jagonews24.com/rss/rss.xml', 'site': 'https://www.jagonews24.com/'},
];

class NewsFeedPanel extends StatefulWidget {
  const NewsFeedPanel({super.key});
  @override
  State<NewsFeedPanel> createState() => _NewsFeedPanelState();
}

class _NewsFeedPanelState extends State<NewsFeedPanel> {
  List<Map<String, String>> items = [];
  Set<String> selected = {};
  Set<String> workingSources = {};
  bool loading = false;
  String filter = 'সব খবর';

  @override
  void initState() {
    super.initState();
    loadPrefs();
  }

  Future<void> loadPrefs() async {
    final rows = await db.query('news_sources', where: 'enabled=1');
    selected = rows.map((r) => '${r['name']}').where((n) => officialNewsFeeds.any((f) => f['name'] == n)).toSet();
    if (selected.isEmpty) {
      selected = officialNewsFeeds.map((f) => f['name']!).toSet();
      await db.delete('news_sources');
      for (final n in selected) {
        await db.insert('news_sources', {'name': n, 'enabled': 1}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }
    if (mounted) setState(() {});
    await refresh();
  }

  String clean(String s) => s
      .replaceAll(RegExp(r'<!\[CDATA\[|\]\]>'), '')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .trim();

  String _tag(String block, String name) {
    final m = RegExp('<$name[^>]*>([\\s\\S]*?)</$name>', caseSensitive: false).firstMatch(block);
    return m == null ? '' : clean(m.group(1)!);
  }

  String _atomLink(String block) {
    final m = RegExp(r'''<link[^>]*href=[\"']([^\"']+)[\"'][^>]*/?>''', caseSensitive: false).firstMatch(block);
    return m?.group(1)?.trim() ?? '';
  }

  Future<List<Map<String, String>>> _fetch(Map<String, String> f) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..autoUncompress = true;
    try {
      final req = await client.getUrl(Uri.parse(f['feed']!));
      req.followRedirects = true;
      req.maxRedirects = 5;
      req.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124 Mobile Safari/537.36 JIBON/1.0');
      req.headers.set(HttpHeaders.acceptHeader, 'application/rss+xml, application/atom+xml, application/xml, text/xml, */*');
      req.headers.set(HttpHeaders.acceptLanguageHeader, 'bn-BD,bn;q=0.9,en;q=0.8');
      final res = await req.close();
      if (res.statusCode < 200 || res.statusCode >= 300) return [];
      final xml = await res.transform(utf8.decoder).join();
      final out = <Map<String, String>>[];

      final rss = RegExp(r'<item\b[^>]*>([\s\S]*?)</item>', caseSensitive: false).allMatches(xml);
      for (final m in rss.take(12)) {
        final block = m.group(1)!;
        final title = _tag(block, 'title');
        var link = _tag(block, 'link');
        if (link.isEmpty) link = _tag(block, 'guid');
        final date = _tag(block, 'pubDate').isNotEmpty ? _tag(block, 'pubDate') : _tag(block, 'dc:date');
        if (title.isNotEmpty && link.startsWith('http')) {
          out.add({'source': f['name']!, 'title': title, 'link': link, 'date': date});
        }
      }

      if (out.isEmpty) {
        final atom = RegExp(r'<entry\b[^>]*>([\s\S]*?)</entry>', caseSensitive: false).allMatches(xml);
        for (final m in atom.take(12)) {
          final block = m.group(1)!;
          final title = _tag(block, 'title');
          final link = _atomLink(block);
          final date = _tag(block, 'updated').isNotEmpty ? _tag(block, 'updated') : _tag(block, 'published');
          if (title.isNotEmpty && link.startsWith('http')) {
            out.add({'source': f['name']!, 'title': title, 'link': link, 'date': date});
          }
        }
      }
      return out;
    } catch (_) {
      return [];
    } finally {
      client.close(force: true);
    }
  }

  Future<void> refresh() async {
    if (loading) return;
    setState(() => loading = true);
    final out = <Map<String, String>>[];
    final ok = <String>{};
    for (final f in officialNewsFeeds.where((f) => selected.contains(f['name']))) {
      final got = await _fetch(f);
      if (got.isNotEmpty) {
        ok.add(f['name']!);
        out.addAll(got);
      }
    }
    final seen = <String>{};
    out.retainWhere((n) => seen.add(n['link']!));
    out.sort((a, b) {
      final ad = DateTime.tryParse(a['date'] ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bd = DateTime.tryParse(b['date'] ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bd.compareTo(ad);
    });
    if (mounted) {
      setState(() {
        items = out;
        workingSources = ok;
        if (filter != 'সব খবর' && !workingSources.contains(filter)) filter = 'সব খবর';
        loading = false;
      });
    }
  }

  Future<void> choose() async {
    final temp = {...selected};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('পছন্দের খবরের উৎস'),
          content: SizedBox(
            width: 420,
            child: ListView(
              shrinkWrap: true,
              children: officialNewsFeeds.map((f) => CheckboxListTile(
                value: temp.contains(f['name']),
                title: Text(f['name']!),
                onChanged: (v) => setLocal(() {
                  if (v == true) temp.add(f['name']!); else temp.remove(f['name']);
                }),
              )).toList(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: temp.isEmpty ? null : () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await db.delete('news_sources');
      for (final n in temp) await db.insert('news_sources', {'name': n, 'enabled': 1});
      selected = temp;
      filter = 'সব খবর';
      if (mounted) setState(() {});
      await refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = filter == 'সব খবর' ? items : items.where((n) => n['source'] == filter).toList();
    return Card(
      margin: const EdgeInsets.only(top: 20),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.newspaper, color: green),
              const SizedBox(width: 8),
              const Expanded(child: Text('খবর', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
              IconButton(tooltip: 'উৎস বাছাই', onPressed: choose, icon: const Icon(Icons.tune)),
              IconButton(tooltip: 'Refresh', onPressed: refresh, icon: const Icon(Icons.refresh)),
            ]),
            if (loading) const LinearProgressIndicator(),
            if (!loading && workingSources.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 6),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(label: const Text('সব খবর'), selected: filter == 'সব খবর', onSelected: (_) => setState(() => filter = 'সব খবর')),
                    ),
                    ...officialNewsFeeds.where((f) => selected.contains(f['name']) && workingSources.contains(f['name'])).map((f) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(label: Text(f['name']!), selected: filter == f['name'], onSelected: (_) => setState(() => filter = f['name']!)),
                    )),
                  ]),
                ),
              ),
            if (!loading && items.isEmpty)
              const Padding(padding: EdgeInsets.all(12), child: Text('নির্বাচিত কোনো official feed থেকে এখন খবর পাওয়া যায়নি। Refresh করে আবার চেষ্টা করুন।')),
            if (!loading && items.isNotEmpty && workingSources.length < selected.length)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('${selected.length - workingSources.length}টি feed এই মুহূর্তে সাড়া দেয়নি; বাকি উৎসের খবর দেখানো হচ্ছে।', style: const TextStyle(fontSize: 12)),
              ),
            for (final n in visible.take(12))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.circle, size: 8, color: green),
                title: Text(n['title']!, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(n['source']!),
                onTap: () async {
                  final uri = Uri.tryParse(n['link']!);
                  if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
              ),
          ],
        ),
      ),
    );
  }
}
