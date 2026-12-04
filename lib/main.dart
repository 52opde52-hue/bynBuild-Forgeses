import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const ForgeApp());
}

class ForgeApp extends StatelessWidget {
  const ForgeApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'صانع الجزية',
        theme: ThemeData.dark(useMaterial3: true),
        builder: (c, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const GameScreen(),
      );
}

enum Phase { menu, play, over }

enum Relic { cornerstone, luck, hammer, crit, scale, day }

extension RelicInfo on Relic {
  String get emoji => const ['🛡️', '🍀', '🔨', '⚡', '🐲', '⏳'][index];
  String get title => const [
        'الحجر الأساسي',
        'نفل الحظ',
        'المطرقة الذهبية',
        'شرارة القوة',
        'حراشف التنين',
        'ساعة الرمل'
      ][index];
  String get desc => const [
        'ينجو سيفك من أول تحطّم في كل عقد',
        'يقلّل احتمال التحطّم 4%',
        'تزيد مكسب كل ضربة 25%',
        'ترفع فرصة الضربة القاضية 12%',
        'تزيد قيمة الجزية المقدَّمة 15%',
        'يضيف يومين لكل عقد'
      ][index];
  int get cost => const [30, 35, 40, 40, 50, 45][index];
}

class Station {
  final String id, title;
  final double x, z, ly;
  const Station(this.id, this.title, this.x, this.z, this.ly);
}

class Spark {
  double x, y, z, vx, vy, vz, life;
  Spark(this.x, this.y, this.z, this.vx, this.vy, this.vz, this.life);
}

class Box {
  final double cx, cy, cz, sx, sy, sz, bias;
  Color color;
  final bool glow;
  Box(this.cx, this.cy, this.cz, this.sx, this.sy, this.sz, this.color,
      {this.glow = false, this.bias = 0});
}

class Quad {
  final List<double> v;
  final Color c;
  Quad(this.v, this.c);
}

class Game extends ChangeNotifier {
  final rnd = Random();
  final ValueNotifier<int> tick = ValueNotifier<int>(0);
  double x = 0, z = 0, yaw = 0, pitch = 0, time = 0, swing = 1, shake = 0, msgT = 0;
  Offset joy = Offset.zero;
  Phase phase = Phase.menu;
  int contract = 1, daysLeft = 5, target = 70, paid = 0, totalPaid = 0;
  int best = 0, value = 0, strikes = 0, shield = 0;
  bool hasBlade = false, relicOpen = false;
  String msg = '';
  final Set<Relic> relics = {};
  List<Relic> offers = [];
  Station? near;
  final List<Spark> sparks = [];

  final stations = const [
    Station('furnace', 'الفرن', -7, 9, 2.9),
    Station('anvil', 'السندان', 0, 4.5, 1.9),
    Station('tribute', 'جزية التنين', 0, 7.6, 1.9),
    Station('relic', 'آلة الآثار', 7, 9, 3.3),
  ];

  final List<Box> boxes = [];
  final List<Quad> bg = [];
  final List<List<double>> solids = [];
  late final Box fire, orb;
  final List<double> ceil = [-11, 5, -7, 11, 5, -7, 11, 5, 13, -11, 5, 13];

  Game() {
    _buildWorld();
  }

  @override
  void dispose() {
    tick.dispose();
    super.dispose();
  }

  Box _b(double x, double z, double sx, double sy, double sz, int col,
      {double y0 = 0, bool glow = false, bool solid = false}) {
    final b = Box(x, y0 + sy / 2, z, sx, sy, sz, Color(col), glow: glow);
    boxes.add(b);
    if (solid) solids.add([x, z, sx / 2, sz / 2]);
    return b;
  }

  void _buildWorld() {
    for (var i = 0; i < 11; i++) {
      for (var j = 0; j < 10; j++) {
        final x0 = -11.0 + 2 * i, z0 = -7.0 + 2 * j;
        bg.add(Quad([x0, 0, z0, x0 + 2, 0, z0, x0 + 2, 0, z0 + 2, x0, 0, z0 + 2],
            (i + j) % 2 == 0 ? const Color(0xFF6A646C) : const Color(0xFF5C5760)));
      }
    }
    Color wc(int a) {
      final h = (a % 5) * 3;
      return Color.fromARGB(255, 104 + h, 98 + h, 112 + h);
    }

    for (var r = 0; r < 2; r++) {
      final y0 = 2.5 * r, y1 = y0 + 2.5;
      for (var i = 0; i < 11; i++) {
        final x0 = -11.0 + 2 * i;
        bg.add(Quad([x0, y0, 13, x0 + 2, y0, 13, x0 + 2, y1, 13, x0, y1, 13], wc(i * 7 + r * 5)));
        bg.add(Quad([x0, y0, -7, x0 + 2, y0, -7, x0 + 2, y1, -7, x0, y1, -7], wc(i * 3 + r * 2)));
      }
      for (var j = 0; j < 10; j++) {
        final z0 = -7.0 + 2 * j;
        bg.add(Quad([-11, y0, z0, -11, y0, z0 + 2, -11, y1, z0 + 2, -11, y1, z0], wc(j * 11 + r)));
        bg.add(Quad([11, y0, z0, 11, y0, z0 + 2, 11, y1, z0 + 2, 11, y1, z0], wc(j * 13 + r * 3)));
      }
    }
    // furnace
    _b(-7, 9, 3, 2.4, 2, 0xFF55504F, solid: true);
    _b(-7, 9.3, 1, 1.6, 1, 0xFF47423F, y0: 2.4);
    fire = _b(-7, 7.96, 1.6, 1.0, 0.08, 0xFFFF6A10, y0: 0.5, glow: true);
    // anvil
    _b(0, 4.5, 1.2, 0.7, 1.0, 0xFF5A3A22, solid: true);
    _b(0, 4.5, 0.8, 0.35, 0.5, 0xFF3C3C46, y0: 0.7, solid: true);
    _b(0, 4.5, 1.9, 0.35, 0.7, 0xFF6A6A78, y0: 1.05);
    // relic machine
    _b(7, 9, 2, 2.6, 1.6, 0xFF53437A, solid: true);
    orb = _b(7, 8.14, 0.9, 0.9, 0.08, 0xFF7DF9FF, y0: 1.2, glow: true);
    _b(6.3, 8.14, 0.2, 0.6, 0.08, 0xFFB46CFF, y0: 1.6, glow: true);
    _b(7.7, 8.14, 0.2, 0.6, 0.08, 0xFFB46CFF, y0: 1.6, glow: true);
    // dragon
    _b(0, 10.7, 5, 1.6, 2.6, 0xFF5B1414, solid: true);
    solids.add([0, 9, 0.9, 0.8]);
    _b(0, 9.0, 1.8, 1.3, 1.6, 0xFF7A1B1B, y0: 1.0);
    _b(-0.6, 9.0, 0.2, 0.7, 0.2, 0xFFD8CFA8, y0: 2.3);
    _b(0.6, 9.0, 0.2, 0.7, 0.2, 0xFFD8CFA8, y0: 2.3);
    _b(-0.5, 8.18, 0.25, 0.2, 0.05, 0xFFFFE030, y0: 1.8, glow: true);
    _b(0.5, 8.18, 0.25, 0.2, 0.05, 0xFFFFE030, y0: 1.8, glow: true);
    _b(-3.2, 10.9, 0.3, 2.4, 2.4, 0xFF5A1414, y0: 0.3);
    _b(3.2, 10.9, 0.3, 2.4, 2.4, 0xFF5A1414, y0: 0.3);
    // tribute chest
    _b(0, 7.6, 2.0, 0.8, 1.1, 0xFF6B4A1E, solid: true);
    _b(0, 7.6, 2.1, 0.25, 1.2, 0xFFE0B040, y0: 0.8);
    // pillars + torches
    for (final p in const [[-8.0, -3.0], [8.0, -3.0], [-8.0, 3.0], [8.0, 3.0]]) {
      _b(p[0], p[1], 1, 5, 1, 0xFF6E676C, solid: true);
      final tx = p[0] + (p[0] > 0 ? -0.65 : 0.65);
      _b(tx, p[1], 0.25, 0.5, 0.25, 0xFFFFA030, y0: 2.6, glow: true);
    }
    // crates
    _b(-9.3, -2, 1.4, 1.2, 1.4, 0xFF5A4630, solid: true);
    _b(9.3, -4, 1.4, 1.2, 1.4, 0xFF5A4630, solid: true);
    _b(-9.3, 6, 1.0, 1.0, 1.0, 0xFF4E3C28, solid: true);
  }

  String get actionLabel {
    switch (near?.id) {
      case 'furnace':
        return '🔥\nاسحب سيفًا';
      case 'anvil':
        return '🔨\nاضرب';
      case 'tribute':
        return '🐉\nقدّم الجزية';
      case 'relic':
        return '🔮\nآلة الآثار';
      default:
        return '🚶\nاقترب من محطة';
    }
  }

  double get breakChance {
    final c = 0.04 + 0.035 * strikes - (relics.contains(Relic.luck) ? 0.04 : 0);
    return c.clamp(0.02, 0.85).toDouble();
  }

  double get critChance => 0.10 + (relics.contains(Relic.crit) ? 0.12 : 0);

  void _say(String t) {
    msg = t;
    msgT = 2.4;
  }

  void start() {
    x = 0;
    z = 0;
    yaw = 0;
    pitch = 0;
    contract = 1;
    totalPaid = 0;
    relics.clear();
    hasBlade = false;
    relicOpen = false;
    phase = Phase.play;
    _newContract();
    _say('اسحب سيفًا من الفرن 🔥 (يسار)');
    notifyListeners();
  }

  void _newContract() {
    daysLeft = 5 + (relics.contains(Relic.day) ? 2 : 0);
    target = 70 + 60 * (contract - 1);
    paid = 0;
    shield = relics.contains(Relic.cornerstone) ? 1 : 0;
    final pool = Relic.values.where((r) => !relics.contains(r)).toList()..shuffle(rnd);
    offers = pool.take(3).toList();
  }

  void _burst(int n, double sp) {
    for (var i = 0; i < n; i++) {
      final a = rnd.nextDouble() * 2 * pi;
      sparks.add(Spark(0, 1.5, 4.5, cos(a) * sp * rnd.nextDouble(),
          2 + rnd.nextDouble() * sp, sin(a) * sp * rnd.nextDouble(), 0.6 + rnd.nextDouble() * 0.6));
    }
  }

  void _resolve() {
    if (paid >= target) {
      best = max(best, contract);
      contract++;
      _newContract();
      _say('✅ اكتمل العقد! عقد جديد أصعب');
    } else if (daysLeft <= 0) {
      best = max(best, contract - 1);
      phase = Phase.over;
    }
  }

  void action() {
    if (phase != Phase.play || relicOpen) return;
    final s = near;
    if (s == null) return;
    switch (s.id) {
      case 'furnace':
        if (hasBlade) {
          _say('عندك سيف بالفعل');
        } else if (daysLeft <= 0) {
          _say('انتهت الأيام');
        } else {
          hasBlade = true;
          value = 10;
          strikes = 0;
          daysLeft--;
          _say('🔥 سيف جديد — اذهب إلى السندان');
        }
        break;
      case 'anvil':
        if (!hasBlade) {
          _say('اسحب سيفًا من الفرن أولًا');
        } else if (swing >= 0.6) {
          _strike();
        }
        break;
      case 'tribute':
        if (!hasBlade) {
          _say('لا يوجد سيف لتقدّمه');
        } else {
          final credit = (value * (relics.contains(Relic.scale) ? 1.15 : 1.0)).floor();
          paid += credit;
          totalPaid += credit;
          hasBlade = false;
          _say('🐉 قدّمت جزية بقيمة $credit');
          _resolve();
        }
        break;
      case 'relic':
        relicOpen = true;
        break;
    }
    notifyListeners();
  }

  void _strike() {
    swing = 0;
    HapticFeedback.mediumImpact();
    if (rnd.nextDouble() < breakChance) {
      if (shield > 0) {
        shield--;
        strikes++;
        shake = 0.7;
        _say('🛡️ الحجر الأساسي أنقذ سيفك!');
        _burst(10, 3);
        return;
      }
      hasBlade = false;
      shake = 1;
      _burst(30, 6);
      _say('💥 تحطّم السيف!');
      _resolve();
      return;
    }
    var gain = 5.0 + rnd.nextInt(8);
    final crit = rnd.nextDouble() < critChance;
    if (crit) gain *= 2.2;
    if (relics.contains(Relic.hammer)) gain *= 1.25;
    final g = gain.round();
    value += g;
    strikes++;
    shake = crit ? 0.8 : 0.4;
    _burst(crit ? 24 : 12, crit ? 5 : 3);
    _say(crit ? '✨ ضربة قاضية! +$g' : '+$g');
  }

  void buy(Relic r) {
    if (!hasBlade || value < r.cost) return;
    relics.add(r);
    offers.remove(r);
    hasBlade = false;
    relicOpen = false;
    if (r == Relic.day) daysLeft += 2;
    if (r == Relic.cornerstone) shield++;
    _say('${r.emoji} حصلت على ${r.title}');
    _resolve();
    notifyListeners();
  }

  void closeRelics() {
    relicOpen = false;
    notifyListeners();
  }

  List<Box> bladeBoxes() {
    final t = (value / 140).clamp(0.0, 1.0).toDouble();
    var col = Color.lerp(const Color(0xFF9AA0AA), const Color(0xFFFF7A18), t)!;
    if (value > 100) col = Color.lerp(col, const Color(0xFFFFF0A0), ((value - 100) / 80).clamp(0.0, 1.0).toDouble())!;
    return [
      Box(0.1, 1.45, 4.5, 1.7, 0.1, 0.28, col, glow: value > 40, bias: 30),
      Box(-0.85, 1.45, 4.5, 0.15, 0.12, 0.55, const Color(0xFF6B4A1E), bias: 30),
      Box(-1.2, 1.45, 4.5, 0.5, 0.14, 0.14, const Color(0xFF4A3018), bias: 30),
    ];
  }

  void update(double dt) {
    time += dt;
    final wasMsg = msgT > 0;
    if (phase == Phase.menu) yaw += dt * 0.12;
    if (phase == Phase.play && !relicOpen) _move(dt);
    if (swing < 1) swing = min(1.0, swing + dt * 3.0);
    shake = max(0.0, shake - dt * 2.2);
    if (msgT > 0) msgT -= dt;
    for (final s in sparks) {
      s.vy -= 9 * dt;
      s.x += s.vx * dt;
      s.y += s.vy * dt;
      s.z += s.vz * dt;
      if (s.y < 0) {
        s.y = 0;
        s.vy = -s.vy * 0.3;
      }
      s.life -= dt;
    }
    sparks.removeWhere((s) => s.life <= 0);
    Station? n;
    var bd = 3.3;
    for (final s in stations) {
      final d = sqrt((s.x - x) * (s.x - x) + (s.z - z) * (s.z - z));
      if (d < bd) {
        bd = d;
        n = s;
      }
    }
    final changed = n != near || wasMsg != (msgT > 0);
    near = n;
    tick.value++;
    if (changed) notifyListeners();
  }

  void _move(double dt) {
    var jx = joy.dx, jy = joy.dy;
    final m = sqrt(jx * jx + jy * jy);
    if (m < 0.12) return;
    if (m > 1) {
      jx /= m;
      jy /= m;
    }
    const sp = 4.2;
    final s = sin(yaw), c = cos(yaw);
    var nx = x + (s * jy + c * jx) * sp * dt;
    var nz = z + (c * jy - s * jx) * sp * dt;
    const r = 0.55;
    for (final b in solids) {
      final dx = nx - b[0], dz = nz - b[1];
      final ox = b[2] + r - dx.abs(), oz = b[3] + r - dz.abs();
      if (ox > 0 && oz > 0) {
        if (ox < oz) {
          nx += (dx >= 0 ? 1 : -1) * ox;
        } else {
          nz += (dz >= 0 ? 1 : -1) * oz;
        }
      }
    }
    x = nx.clamp(-10.3, 10.3).toDouble();
    z = nz.clamp(-6.3, 12.3).toDouble();
  }
}

class ForgePainter extends CustomPainter {
  final Game g;
  ForgePainter(this.g) : super(repaint: g.tick);

  static const nearZ = 0.12;
  double w = 0, h = 0, focal = 1, px = 0, pz = 0, cs = 1, sn = 0;
  double ox = 0, oy = 0, pitchPx = 0;
  static const eye = 1.7;
  final Map<String, TextPainter> _tp = {};
  final Paint _fill = Paint()..isAntiAlias = false;
  final Paint _edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..isAntiAlias = false;

  // ألوان ثابتة بدون أي إضاءة: تظليل بسيط حسب اتجاه الوجه فقط
  Color _col(Color b, double k) => Color.fromARGB(
      255,
      (b.red * k).clamp(0.0, 255.0).round(),
      (b.green * k).clamp(0.0, 255.0).round(),
      (b.blue * k).clamp(0.0, 255.0).round());

  void _poly(Canvas c, List<double> v, Color base, {double k = 1, bool edge = true}) {
    final n = v.length ~/ 3;
    final pts = <List<double>>[];
    for (var i = 0; i < n; i++) {
      final dx = v[i * 3] - px, dy = v[i * 3 + 1] - eye, dz = v[i * 3 + 2] - pz;
      pts.add([dx * cs - dz * sn, dy, dx * sn + dz * cs]);
    }
    final out = <List<double>>[];
    for (var i = 0; i < n; i++) {
      final a = pts[i], b = pts[(i + 1) % n];
      final ai = a[2] >= nearZ, bi = b[2] >= nearZ;
      if (ai) out.add(a);
      if (ai != bi) {
        final t = (nearZ - a[2]) / (b[2] - a[2]);
        out.add([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, nearZ]);
      }
    }
    if (out.length < 3) return;
    final path = Path();
    for (var i = 0; i < out.length; i++) {
      final p = out[i];
      final sx = w / 2 + ox + p[0] / p[2] * focal;
      final sy = h / 2 + oy + pitchPx - p[1] / p[2] * focal;
      if (!sx.isFinite || !sy.isFinite) return;
      if (i == 0) {
        path.moveTo(sx, sy);
      } else {
        path.lineTo(sx, sy);
      }
    }
    path.close();
    final col = _col(base, k);
    c.drawPath(path, _fill..color = col);
    if (edge) c.drawPath(path, _edge..color = _col(base, k * 0.72));
  }

  List<double> _fv(int f, double x, double y, double z, double hx, double hy, double hz) {
    switch (f) {
      case 0:
        return [x + hx, y - hy, z - hz, x + hx, y + hy, z - hz, x + hx, y + hy, z + hz, x + hx, y - hy, z + hz];
      case 1:
        return [x - hx, y - hy, z - hz, x - hx, y - hy, z + hz, x - hx, y + hy, z + hz, x - hx, y + hy, z - hz];
      case 2:
        return [x - hx, y + hy, z - hz, x - hx, y + hy, z + hz, x + hx, y + hy, z + hz, x + hx, y + hy, z - hz];
      case 3:
        return [x - hx, y - hy, z + hz, x + hx, y - hy, z + hz, x + hx, y + hy, z + hz, x - hx, y + hy, z + hz];
      default:
        return [x - hx, y - hy, z - hz, x - hx, y + hy, z - hz, x + hx, y + hy, z - hz, x + hx, y - hy, z - hz];
    }
  }

  static const _nrm = [
    [1.0, 0.0, 0.0],
    [-1.0, 0.0, 0.0],
    [0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0],
    [0.0, 0.0, -1.0]
  ];

  void _drawBox(Canvas c, Box b) {
    final hx = b.sx / 2, hy = b.sy / 2, hz = b.sz / 2;
    for (var f = 0; f < 5; f++) {
      final n = _nrm[f];
      final fx = b.cx + n[0] * hx, fy = b.cy + n[1] * hy, fz = b.cz + n[2] * hz;
      if (n[0] * (fx - px) + n[1] * (fy - eye) + n[2] * (fz - pz) >= 0) continue;
      final k = b.glow ? 1.0 : const [0.82, 0.68, 1.0, 0.75, 0.6][f];
      _poly(c, _fv(f, b.cx, b.cy, b.cz, hx, hy, hz), b.color, k: k, edge: !b.glow);
    }
  }

  List<double>? _pj(double x, double y, double z) {
    final dx = x - px, dy = y - eye, dz = z - pz;
    final cz = dx * sn + dz * cs;
    if (cz < 0.3) return null;
    return [w / 2 + ox + (dx * cs - dz * sn) / cz * focal, h / 2 + oy + pitchPx - dy / cz * focal, cz];
  }

  @override
  void paint(Canvas c, Size s) {
    w = s.width;
    h = s.height;
    focal = h * 1.05;
    px = g.x;
    pz = g.z;
    cs = cos(g.yaw);
    sn = sin(g.yaw);
    pitchPx = g.pitch * focal;
    ox = sin(g.time * 70) * 8 * g.shake;
    oy = cos(g.time * 63) * 6 * g.shake;
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF3A3340));

    _poly(c, g.ceil, const Color(0xFF3A3340), edge: false);
    for (final q in g.bg) {
      _poly(c, q.v, q.c, k: q.v[1] == 0 && q.v[4] == 0 ? 1.0 : 0.85);
    }

    final items = <(Box, double)>[];
    final all = <Box>[...g.boxes, if (g.hasBlade) ...g.bladeBoxes()];
    for (final b in all) {
      final d2 = (b.cx - px) * (b.cx - px) + (b.cz - pz) * (b.cz - pz) - b.bias;
      items.add((b, d2));
    }
    items.sort((a, b) => b.$2.compareTo(a.$2));
    for (final it in items) {
      _drawBox(c, it.$1);
    }

    for (final sp in g.sparks) {
      final p = _pj(sp.x, sp.y, sp.z);
      if (p == null) continue;
      c.drawCircle(Offset(p[0], p[1]), max(1.5, 0.07 * focal / p[2]),
          Paint()..color = Color.fromARGB((255 * (sp.life * 1.5).clamp(0.0, 1.0)).round(), 255, 190, 70));
    }

    for (final st in g.stations) {
      final p = _pj(st.x, st.ly, st.z);
      if (p == null || p[2] > 15) continue;
      final hot = g.near == st;
      final tp = _tp.putIfAbsent(
          '${st.id}_$hot',
          () => TextPainter(
              text: TextSpan(
                  text: st.title,
                  style: TextStyle(
                      color: hot ? const Color(0xFFFFD36B) : Colors.white70,
                      fontSize: 14,
                      fontWeight: FontWeight.bold)),
              textDirection: TextDirection.rtl)
            ..layout());
      final r = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(p[0], p[1]), width: tp.width + 16, height: tp.height + 8),
          const Radius.circular(10));
      c.drawRRect(r, Paint()..color = Colors.black54);
      tp.paint(c, Offset(p[0] - tp.width / 2, p[1] - tp.height / 2));
    }

    if (g.phase == Phase.play) {
      final t = g.swing;
      double ang;
      if (t >= 1) {
        ang = 0.1;
      } else if (t < 0.35) {
        ang = 0.1 + (-0.9 - 0.1) * (t / 0.35);
      } else {
        final u = (t - 0.35) / 0.65;
        ang = -0.9 + (0.1 + 0.9) * u * u;
      }
      c.save();
      c.translate(w * 0.80, h * 1.02);
      c.rotate(ang);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(-8, -h * 0.55, 8, 0), const Radius.circular(4)),
          Paint()..color = const Color(0xFF6B4A1E));
      c.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(-38, -h * 0.64, 38, -h * 0.50), const Radius.circular(6)),
          Paint()..color = const Color(0xFF7C8088));
      c.restore();
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with SingleTickerProviderStateMixin {
  final g = Game();
  late final Ticker _t;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _t = createTicker((d) {
      final dt = ((d - _last).inMicroseconds / 1e6).clamp(0.0, 0.05).toDouble();
      _last = d;
      g.update(dt);
    })..start();
  }

  @override
  void dispose() {
    _t.dispose();
    g.dispose();
    super.dispose();
  }

  Widget _card(Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
        child: child,
      );

  Widget _hud() {
    final prog = g.target == 0 ? 0.0 : (g.paid / g.target).clamp(0.0, 1.0).toDouble();
    return Positioned(
      top: 8,
      left: 12,
      right: 12,
      child: IgnorePointer(
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _card(SizedBox(
              width: 210,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('📜 العقد ${g.contract}   ⏳ ${g.daysLeft} يوم',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                LinearProgressIndicator(value: prog, minHeight: 8, color: const Color(0xFFE0B040)),
                const SizedBox(height: 2),
                Text('الجزية: ${g.paid} / ${g.target}', style: const TextStyle(fontSize: 12)),
              ]),
            )),
            const Spacer(),
            _card(g.hasBlade
                ? Text(
                    '⚔️ ${g.value}   🔨 ${g.strikes}   ☠️ ${(g.breakChance * 100).round()}%${g.shield > 0 ? "   🛡️" : ""}',
                    style: const TextStyle(fontWeight: FontWeight.bold))
                : const Text('لا يوجد سيف بيدك')),
          ]),
          const SizedBox(height: 6),
          if (g.relics.isNotEmpty)
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: _card(Text(g.relics.map((r) => r.emoji).join(' '), style: const TextStyle(fontSize: 20)))),
        ]),
      ),
    );
  }

  Widget _toast() {
    if (g.msgT <= 0 || g.msg.isEmpty) return const SizedBox();
    return Positioned(
      top: 96,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: Opacity(
            opacity: g.msgT.clamp(0.0, 1.0).toDouble(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(color: const Color(0xBF000000), borderRadius: BorderRadius.circular(14)),
              child: Text(g.msg, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _overlay(Widget child) => Positioned.fill(
        child: Container(color: Colors.black54, child: Center(child: child)),
      );

  Widget _panel(List<Widget> kids) => Container(
        width: 460,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xEE1A1420),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE0B040), width: 1.5),
        ),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: kids)),
      );

  Widget _menu() => _overlay(_panel([
        const Text('⚒️ صانع الجزية', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        const Text(
            'أنت حدّاد محبوس في ورشة مظلمة والتنين يطلب جزية. اسحب سيفًا من الفرن، واضربه على السندان لترفع قيمته — لكن كل ضربة تزيد خطر تحطّمه. قدّم السيوف للتنين لإكمال العقد، أو ضحِّ بسيف في آلة الآثار للحصول على آثار تغيّر القواعد.\n\n🕹️ العصا اليسرى: حركة   👆 اسحب الشاشة: نظر   🔘 الزر الأيمن: تفاعل',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, height: 1.5)),
        const SizedBox(height: 14),
        FilledButton(onPressed: g.start, child: const Padding(padding: EdgeInsets.all(8), child: Text('ابدأ العقد', style: TextStyle(fontSize: 18)))),
      ]));

  Widget _over() => _overlay(_panel([
        const Text('☠️ انتهت الأيام!', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        Text('العقود المكتملة: ${g.contract - 1}\nأفضل نتيجة: ${g.best}\nإجمالي الجزية: ${g.totalPaid}',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.6)),
        const SizedBox(height: 14),
        FilledButton(onPressed: g.start, child: const Padding(padding: EdgeInsets.all(8), child: Text('عقد جديد', style: TextStyle(fontSize: 18)))),
      ]));

  Widget _relics() => _overlay(_panel([
        const Text('🔮 آلة الآثار', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(g.hasBlade ? 'سيفك الحالي بقيمة ${g.value} (سيُضحّى به)' : 'لا يوجد سيف بيدك — اسحب سيفًا وارفع قيمته أولًا',
            style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 8),
        if (g.offers.isEmpty) const Text('لا توجد آثار متاحة في هذا العقد'),
        for (final r in g.offers)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Text(r.emoji, style: const TextStyle(fontSize: 26)),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(r.desc, style: const TextStyle(fontSize: 12, color: Colors.white70)),
              ])),
              FilledButton(
                  onPressed: g.hasBlade && g.value >= r.cost ? () => g.buy(r) : null,
                  child: Text('${r.cost}+')),
            ]),
          ),
        TextButton(onPressed: g.closeRelics, child: const Text('إغلاق')),
      ]));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: ForgePainter(g))),
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerMove: (e) {
              if (g.phase == Phase.play && !g.relicOpen) {
                g.yaw += e.delta.dx * 0.006;
                g.pitch = (g.pitch - e.delta.dy * 0.004).clamp(-0.45, 0.45).toDouble();
              }
            },
            child: const SizedBox.expand(),
          ),
        ),
        ListenableBuilder(
          listenable: g,
          builder: (context, _) => Stack(children: [
            if (g.phase == Phase.play) ...[
              _hud(),
              Positioned(left: 28, bottom: 24, child: Joy(g)),
              Positioned(
                right: 28,
                bottom: 24,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => g.action(),
                  child: Container(
                    width: 120,
                    height: 120,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: g.near != null ? const Color(0xFFD9822B) : Colors.white24,
                      border: Border.all(color: Colors.white54, width: 3),
                    ),
                    child: Text(g.actionLabel,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
            ],
            if (g.phase == Phase.menu) _menu(),
            if (g.phase == Phase.over) _over(),
            if (g.phase == Phase.play && g.relicOpen) _relics(),
          ]),
        ),
        ValueListenableBuilder<int>(
          valueListenable: g.tick,
          builder: (context, _, __) => g.phase == Phase.play ? _toast() : const SizedBox.shrink(),
        ),
      ]),
    );
  }
}

class Joy extends StatefulWidget {
  final Game g;
  const Joy(this.g, {super.key});
  @override
  State<Joy> createState() => _JoyState();
}

class _JoyState extends State<Joy> {
  Game get g => widget.g;

  void _u(PointerEvent e) {
    final d = e.localPosition - const Offset(75, 75);
    final l = d.distance;
    final c = l > 55 ? d * (55 / l) : d;
    setState(() => g.joy = Offset(c.dx / 55, -c.dy / 55));
  }

  void _r() => setState(() => g.joy = Offset.zero);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      height: 150,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _u,
        onPointerMove: _u,
        onPointerUp: (_) => _r(),
        onPointerCancel: (_) => _r(),
        child: Stack(children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white12,
              border: Border.all(color: Colors.white38, width: 2),
            ),
          ),
          Positioned(
            left: 75 - 24 + g.joy.dx * 55,
            top: 75 - 24 - g.joy.dy * 55,
            child: Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white54),
            ),
          ),
        ]),
      ),
    );
  }
}
