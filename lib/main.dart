import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const BpApp());

// ---------- Model ----------
class Reading {
  final int sys, dia, pulse; // pulse 0 = nahi daala
  final DateTime time;
  final String note;
  Reading(this.sys, this.dia, this.pulse, this.time, this.note);

  Map<String, dynamic> toJson() =>
      {'s': sys, 'd': dia, 'p': pulse, 't': time.toIso8601String(), 'n': note};
  factory Reading.fromJson(Map<String, dynamic> j) =>
      Reading(j['s'], j['d'], j['p'] ?? 0, DateTime.parse(j['t']), j['n'] ?? '');
}

class Cat {
  final String label, advice;
  final Color color;
  const Cat(this.label, this.color, this.advice);
}

Cat categorize(int s, int d) {
  if (s > 180 || d > 120) {
    return const Cat('Bahut High (Crisis)', Color(0xFF7B1FA2),
        '5 minute aaram se baithkar dobara check karein. Agar phir bhi itna hi aaye, ya seene mein dard, chakkar, saans phoolna ho toh turant doctor/emergency se sampark karein.');
  }
  if (s < 90 || d < 60) {
    return const Cat('Low BP', Color(0xFF1565C0),
        'BP kam hai. Pani piyein, aaram karein. Chakkar ya kamzori ho toh doctor ko batayein.');
  }
  if (s >= 140 || d >= 90) {
    return const Cat('High (Stage 2)', Color(0xFFC62828),
        'BP high hai. Doctor ko yeh reading dikhayein aur dawai time par lein.');
  }
  if (s >= 130 || d >= 81) {
    return const Cat('High (Stage 1)', Color(0xFFEF6C00),
        'BP thoda high hai. Namak kam karein, tehelein, aur doctor ko dikhate rahein.');
  }
  if (s > 120) {
    return const Cat('Thoda Badha Hua', Color(0xFFF9A825),
        'Sambhal kar rahein. Namak kam aur roz halki walk karein.');
  }
  return const Cat('Normal', Color(0xFF2E7D32), 'Bahut badhiya! Yahi range bani rakhein.');
}

// ---------- Local storage ----------
class Store {
  static const _k = 'bp_readings';
  static Future<List<Reading>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_k);
    if (raw == null) return [];
    return (jsonDecode(raw) as List).map((e) => Reading.fromJson(e)).toList()
      ..sort((a, b) => b.time.compareTo(a.time));
  }

  static Future<void> save(List<Reading> l) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_k, jsonEncode(l.map((e) => e.toJson()).toList()));
  }
}

// ---------- Helpers ----------
const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String fmtDate(DateTime t) => '${t.day} ${_mon[t.month - 1]} ${t.year}';
String shortDate(DateTime t) => '${t.day} ${_mon[t.month - 1]}';
String fmtTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour >= 12 ? 'PM' : 'AM'}';
}

String slot(DateTime t) {
  final h = t.hour;
  if (h >= 5 && h < 12) return 'Subah';
  if (h >= 12 && h < 16) return 'Dopahar';
  if (h >= 16 && h < 20) return 'Shaam';
  return 'Raat';
}

String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'abhi abhi';
  if (d.inMinutes < 60) return '${d.inMinutes} minute pehle';
  if (d.inHours < 24) return '${d.inHours} ghante pehle';
  if (d.inDays < 30) return '${d.inDays} din pehle';
  return fmtDate(t);
}

String dayLabel(DateTime t) {
  final n = DateTime.now();
  final diff = DateTime(n.year, n.month, n.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  if (diff == 0) return 'Aaj';
  if (diff == 1) return 'Kal';
  return fmtDate(t);
}

// ---------- App ----------
class BpApp extends StatelessWidget {
  const BpApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'BP Diary',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFFC62828),
      scaffoldBackgroundColor: const Color(0xFFF4F5F7),
    ),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Reading> _list = [];
  bool _loading = true;
  int _range = 7; // 7, 30 ya 0 (sab)

  @override
  void initState() {
    super.initState();
    Store.load().then((l) => setState(() {
      _list = l;
      _loading = false;
    }));
  }

  List<Reading> get _filtered => _range == 0
      ? _list
      : _list.where((r) => r.time.isAfter(DateTime.now().subtract(Duration(days: _range)))).toList();

  void _sort() => _list.sort((a, b) => b.time.compareTo(a.time));

  // Add ya Edit dono yahin se
  Future<void> _openSheet([Reading? old]) async {
    final r = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AddSheet(edit: old),
    );
    if (r == null) return;
    if (r == 'delete' && old != null) {
      await _delete(old);
      return;
    }
    if (r is! Reading) return;
    setState(() {
      if (old != null) _list.remove(old);
      _list.add(r);
      _sort();
    });
    await Store.save(_list);
    if (!mounted) return;
    if (old != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Reading update ho gayi')));
      return;
    }
    final c = categorize(r.sys, r.dia);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('${r.sys}/${r.dia} — ${c.label}', style: TextStyle(color: c.color)),
        content: Text(c.advice, style: const TextStyle(fontSize: 16)),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Theek hai'))],
      ),
    );
  }

  Future<void> _delete(Reading r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('${r.sys}/${r.dia} wali reading hatayein?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Nahi')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Haan, hatao')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _list.remove(r));
    await Store.save(_list);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: const Text('Reading hata di gayi'),
        action: SnackBarAction(
          label: 'Wapas lao',
          onPressed: () {
            setState(() {
              _list.add(r);
              _sort();
            });
            Store.save(_list);
          },
        ),
      ));
  }

  Reading? _highest(List<Reading> l) => l.isEmpty ? null : l.reduce((a, b) => a.sys >= b.sys ? a : b);

  String _avg(List<Reading> l) {
    if (l.isEmpty) return '--';
    final s = l.map((e) => e.sys).reduce((a, b) => a + b) / l.length;
    final d = l.map((e) => e.dia).reduce((a, b) => a + b) / l.length;
    return '${s.round()}/${d.round()}';
  }

  String _avgPulse(List<Reading> l) {
    final p = l.where((e) => e.pulse > 0).toList();
    if (p.isEmpty) return '--';
    return '${(p.map((e) => e.pulse).reduce((a, b) => a + b) / p.length).round()}';
  }

  void _copyReport() {
    final f = _filtered;
    if (f.isEmpty) return;
    final h = _highest(f)!;
    final b = StringBuffer('BP Report (${fmtDate(DateTime.now())})\n');
    b.writeln(_range == 0 ? 'Poora record' : 'Pichle $_range din');
    b.writeln('Total readings: ${f.length}');
    b.writeln('Average: ${_avg(f)}');
    b.writeln('Sabse high: ${h.sys}/${h.dia} (${fmtDate(h.time)})');
    b.writeln('--------------------');
    for (final r in f) {
      b.writeln('${fmtDate(r.time)}, ${fmtTime(r.time)}  ${r.sys}/${r.dia}'
          '${r.pulse > 0 ? '  Pulse ${r.pulse}' : ''}  (${categorize(r.sys, r.dia).label})'
          '${r.note.isNotEmpty ? '  - ${r.note}' : ''}');
    }
    Clipboard.setData(ClipboardData(text: b.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report copy ho gayi — WhatsApp par doctor ko bhej sakte hain')));
  }

  @override
  Widget build(BuildContext context) {
    final f = _filtered;
    final hi = _highest(f);
    return Scaffold(
      appBar: AppBar(
        title: const Text('BP Diary', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 24)),
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
              tooltip: 'Doctor ke liye report copy karein',
              onPressed: _copyReport,
              icon: const Icon(Icons.ios_share)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSheet(),
        icon: const Icon(Icons.add),
        label: const Text('BP Daalein', style: TextStyle(fontSize: 16)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _list.isEmpty
          ? _empty()
          : ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        children: [
          _latest(_list.first),
          const SizedBox(height: 16),
          Row(children: [
            for (final (v, l) in const [(7, '7 din'), (30, '30 din'), (0, 'Sab')])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                    label: Text(l), selected: _range == v, onSelected: (_) => setState(() => _range = v)),
              ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            _stat('Average', _avg(f)),
            const SizedBox(width: 10),
            _stat('Sabse high', hi == null ? '--' : '${hi.sys}/${hi.dia}'),
            const SizedBox(width: 10),
            _stat('Avg pulse', _avgPulse(f)),
          ]),
          if (f.length >= 2) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: _box,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('BP ka graph', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                const Row(children: [
                  Icon(Icons.circle, size: 10, color: Colors.red),
                  Text('  Upper    '),
                  Icon(Icons.circle, size: 10, color: Colors.blue),
                  Text('  Lower'),
                ]),
                const SizedBox(height: 12),
                SizedBox(
                    height: 190,
                    width: double.infinity,
                    child: CustomPaint(painter: ChartPainter(f.take(14).toList().reversed.toList()))),
              ]),
            ),
          ],
          if (f.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('Is samay mein koi reading nahi hai.', style: TextStyle(fontSize: 16))),
            ),
          ..._history(f),
          _footer(),
        ],
      ),
    );
  }

  List<Widget> _history(List<Reading> f) {
    final out = <Widget>[];
    String? last;
    for (final r in f) {
      final d = dayLabel(r.time);
      if (d != last) {
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 0, 8),
          child: Text(d, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.black54)),
        ));
        last = d;
      }
      out.add(_tile(r));
    }
    return out;
  }

  BoxDecoration get _box => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: const Color(0xFFE6E8EC)),
  );

  Widget _empty() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: Colors.red.shade50, shape: BoxShape.circle),
          child: Icon(Icons.favorite, size: 56, color: Colors.red.shade700),
        ),
        const SizedBox(height: 20),
        const Text('Abhi koi reading nahi hai',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        const Text('Neeche "BP Daalein" dabakar pehli reading save karein.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.4)),
        _footer(),
      ]),
    ),
  );

  Widget _footer() => const Padding(
    padding: EdgeInsets.only(top: 28),
    child: Center(
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('Made with ', style: TextStyle(color: Colors.black45)),
        Icon(Icons.favorite, size: 14, color: Color(0xFFC62828)),
        Text(' by Divyansh', style: TextStyle(color: Colors.black45, fontWeight: FontWeight.w600)),
      ]),
    ),
  );

  Widget _latest(Reading r) {
    final c = categorize(r.sys, r.dia);
    final fg = c.color.computeLuminance() > 0.4 ? Colors.black87 : Colors.white;
    Widget chip(IconData i, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(i, size: 16, color: fg.withValues(alpha: 0.75)),
      const SizedBox(width: 4),
      Text(t, style: TextStyle(color: fg.withValues(alpha: 0.85), fontSize: 14)),
    ]);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: c.color, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Aakhri reading  •  ${ago(r.time)}',
            style: TextStyle(color: fg.withValues(alpha: 0.8), fontSize: 15)),
        Text('${r.sys}/${r.dia}',
            style: TextStyle(color: fg, fontSize: 68, fontWeight: FontWeight.w800, height: 1.1)),
        Text(c.label, style: TextStyle(color: fg, fontSize: 24, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(c.advice, style: TextStyle(color: fg.withValues(alpha: 0.9), fontSize: 15, height: 1.35)),
        const SizedBox(height: 14),
        Wrap(spacing: 18, runSpacing: 6, children: [
          chip(Icons.access_time, '${slot(r.time)}, ${fmtTime(r.time)}'),
          if (r.pulse > 0) chip(Icons.favorite, 'Pulse ${r.pulse}'),
        ]),
      ]),
    );
  }

  Widget _stat(String label, String value) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: _box,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Colors.black54, fontSize: 13)),
        const SizedBox(height: 4),
        FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
      ]),
    ),
  );

  Widget _tile(Reading r) {
    final c = categorize(r.sys, r.dia);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openSheet(r),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(width: 6, color: c.color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 0, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text('${r.sys}/${r.dia}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 10),
                      Flexible(
                          child: Text(c.label,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.color, fontSize: 15, fontWeight: FontWeight.w700))),
                    ]),
                    const SizedBox(height: 2),
                    Text('${slot(r.time)}, ${fmtTime(r.time)}${r.pulse > 0 ? '   •   Pulse ${r.pulse}' : ''}',
                        style: const TextStyle(color: Colors.black54)),
                    if (r.note.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(r.note, style: const TextStyle(fontStyle: FontStyle.italic, color: Colors.black87)),
                      ),
                  ]),
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (v) => v == 'edit' ? _openSheet(r) : _delete(r),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit karein')),
                  PopupMenuItem(value: 'delete', child: Text('Hatayein')),
                ],
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ---------- Add / Edit reading ----------
class AddSheet extends StatefulWidget {
  final Reading? edit;
  const AddSheet({super.key, this.edit});
  @override
  State<AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<AddSheet> {
  late final _sys = TextEditingController(text: widget.edit?.sys.toString() ?? '');
  late final _dia = TextEditingController(text: widget.edit?.dia.toString() ?? '');
  late final _pul = TextEditingController(
      text: (widget.edit?.pulse ?? 0) > 0 ? widget.edit!.pulse.toString() : '');
  late final _note = TextEditingController(text: widget.edit?.note ?? '');
  late DateTime _time = widget.edit?.time ?? DateTime.now(); // naya ho toh aaj ki date-time apne aap
  String? _err;

  @override
  void dispose() {
    _sys.dispose();
    _dia.dispose();
    _pul.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final d = await showDatePicker(
        context: context,
        initialDate: _time.isAfter(DateTime.now()) ? DateTime.now() : _time,
        firstDate: DateTime(2020),
        lastDate: DateTime.now());
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_time));
    if (t == null) return;
    setState(() => _time = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  void _save() {
    final s = int.tryParse(_sys.text), d = int.tryParse(_dia.text), p = int.tryParse(_pul.text) ?? 0;
    if (s == null || d == null || s < 50 || s > 300 || d < 30 || d > 200 || s <= d) {
      setState(() => _err = 'Upper (SYS) aur Lower (DIA) sahi daalein. Upper hamesha Lower se bada hota hai.');
      return;
    }
    Navigator.pop(context, Reading(s, d, p, _time, _note.text.trim()));
  }

  InputDecoration _dec(String l) =>
      InputDecoration(labelText: l, border: const OutlineInputBorder(), counterText: '');

  // Type karte hi status dikhta hai
  Widget _preview() {
    final s = int.tryParse(_sys.text), d = int.tryParse(_dia.text);
    if (s == null || d == null || s < 50 || s <= d) return const SizedBox(height: 12);
    final c = categorize(s, d);
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2),
      child: Row(children: [
        Icon(Icons.circle, size: 14, color: c.color),
        const SizedBox(width: 8),
        Text(c.label, style: TextStyle(color: c.color, fontSize: 17, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    const big = TextStyle(fontSize: 26, fontWeight: FontWeight.w700);
    final editing = widget.edit != null;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text(editing ? 'Reading badlein' : 'Nayi BP reading',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
          if (editing)
            TextButton.icon(
              onPressed: () => Navigator.pop(context, 'delete'),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Hatayein'),
              style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
            ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
              child: TextField(
                  controller: _sys, autofocus: !editing, style: big, maxLength: 3,
                  onChanged: (_) => setState(() => _err = null),
                  keyboardType: TextInputType.number, decoration: _dec('Upper (SYS)'))),
          const SizedBox(width: 12),
          Expanded(
              child: TextField(
                  controller: _dia, style: big, maxLength: 3,
                  onChanged: (_) => setState(() => _err = null),
                  keyboardType: TextInputType.number, decoration: _dec('Lower (DIA)'))),
        ]),
        _preview(),
        const SizedBox(height: 10),
        TextField(
            controller: _pul, maxLength: 3, keyboardType: TextInputType.number,
            decoration: _dec('Pulse / Dhadkan (zaroori nahi)')),
        const SizedBox(height: 12),
        TextField(controller: _note, decoration: _dec('Note (jaise: dawai li, sar dard tha)')),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.access_time),
          title: Text('${fmtDate(_time)}, ${fmtTime(_time)}'),
          trailing: TextButton(onPressed: _pick, child: const Text('Badlein')),
        ),
        if (_err != null) Text(_err!, style: TextStyle(color: Colors.red.shade700)),
        const SizedBox(height: 8),
        SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton(
                onPressed: _save,
                child: Text(editing ? 'Update Karein' : 'Save Karein', style: const TextStyle(fontSize: 18)))),
      ]),
    );
  }
}

// ---------- Chart ----------
class ChartPainter extends CustomPainter {
  final List<Reading> data; // purani se nayi
  ChartPainter(this.data);

  void _txt(Canvas c, String t, Offset o, {bool right = false}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: const TextStyle(fontSize: 11, color: Colors.black54)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, right ? Offset(o.dx - tp.width, o.dy) : o);
  }

  @override
  void paint(Canvas c, Size s) {
    const padL = 30.0, padR = 8.0, padT = 8.0, padB = 22.0;
    final lo = (data.map((e) => e.dia).reduce(min) - 10).toDouble();
    final hi = (data.map((e) => e.sys).reduce(max) + 10).toDouble();
    double y(num v) => padT + (hi - v) / (hi - lo) * (s.height - padT - padB);
    double x(int i) => padL + i * (s.width - padL - padR) / (data.length - 1);

    final grid = Paint()
      ..color = Colors.grey.shade300
      ..strokeWidth = 1;
    for (final g in [80, 120]) {
      if (g > lo && g < hi) {
        c.drawLine(Offset(padL, y(g)), Offset(s.width - padR, y(g)), grid);
        _txt(c, '$g', Offset(0, y(g) - 7));
      }
    }
    _txt(c, shortDate(data.first.time), Offset(padL - 4, s.height - 15));
    _txt(c, shortDate(data.last.time), Offset(s.width - padR + 4, s.height - 15), right: true);

    void line(int Function(Reading) f, Color col) {
      final path = Path();
      for (var i = 0; i < data.length; i++) {
        final o = Offset(x(i), y(f(data[i])));
        if (i == 0) {
          path.moveTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      c.drawPath(
          path,
          Paint()
            ..color = col
            ..strokeWidth = 2.5
            ..style = PaintingStyle.stroke);
      for (var i = 0; i < data.length; i++) {
        c.drawCircle(Offset(x(i), y(f(data[i]))), 4, Paint()..color = col);
      }
    }

    line((e) => e.sys, Colors.red);
    line((e) => e.dia, Colors.blue);
  }

  @override
  bool shouldRepaint(ChartPainter old) => true;
}