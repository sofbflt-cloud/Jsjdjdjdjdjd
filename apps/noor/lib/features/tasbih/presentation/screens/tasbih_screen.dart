import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TasbihScreen extends StatefulWidget {
  const TasbihScreen({super.key});
  @override
  State<TasbihScreen> createState() => _TasbihScreenState();
}

class _Dhikr {
  const _Dhikr(this.ar, this.en, this.goal);
  final String ar;
  final String en;
  final int goal;
}

class _TasbihScreenState extends State<TasbihScreen> {
  static const List<_Dhikr> _items = <_Dhikr>[
    _Dhikr('سُبْحَانَ اللَّه', 'Subhan Allah', 33),
    _Dhikr('الْحَمْدُ لِلَّه', 'Alhamdulillah', 33),
    _Dhikr('لَا إِلَٰهَ إِلَّا اللَّه', 'La ilaha illa Allah', 34),
    _Dhikr('اللَّهُ أَكْبَر', 'Allahu Akbar', 33),
  ];
  final List<int> _count = <int>[0, 0, 0, 0];
  final List<int> _rounds = <int>[0, 0, 0, 0];
  int _active = 0;
  bool _ready = false;

  int get _target => _items[_active].goal;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      for (int i = 0; i < _items.length; i++) {
        _count[i] = p.getInt('muslim.tasbih.count.$i') ?? 0;
        _rounds[i] = p.getInt('muslim.tasbih.rounds.$i') ?? 0;
      }
      _active = (p.getInt('muslim.tasbih.active') ?? 0).clamp(0, _items.length - 1);
      _ready = true;
    });
  }

  Future<void> _save() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.setInt('muslim.tasbih.active', _active);
    for (int i = 0; i < _items.length; i++) {
      await p.setInt('muslim.tasbih.count.$i', _count[i]);
      await p.setInt('muslim.tasbih.rounds.$i', _rounds[i]);
    }
  }

  Future<void> _tap() async {
    if (!_ready) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (_count[_active] + 1 >= _target) {
        _count[_active] = 0;
        _rounds[_active]++;
        HapticFeedback.mediumImpact();
      } else {
        _count[_active]++;
      }
    });
    await _save();
  }

  Future<void> _choose(int index) async {
    setState(() => _active = index);
    await _save();
  }

  Future<void> _reset() async {
    setState(() {
      _count[_active] = 0;
      _rounds[_active] = 0;
    });
    HapticFeedback.heavyImpact();
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final bool ar = Localizations.localeOf(context).languageCode == 'ar';
    final Color green = Theme.of(context).colorScheme.primary;
    final Color muted = Theme.of(context).colorScheme.onSurface.withOpacity(0.56);
    final double width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      appBar: AppBar(
        title: Text(ar ? 'السبحة' : 'Tasbih'),
        actions: <Widget>[
          IconButton(
            tooltip: ar ? 'تصفير الذكر الحالي' : 'Reset current dhikr',
            onPressed: _reset,
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: SafeArea(
        child: !_ready
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: <Widget>[
                  SizedBox(
                    height: 116,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      scrollDirection: Axis.horizontal,
                      itemCount: _items.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 9),
                      itemBuilder: (BuildContext context, int index) {
                        final bool selected = index == _active;
                        final _Dhikr item = _items[index];
                        return SizedBox(
                          width: math.max(132.0, width * 0.205),
                          child: Material(
                            color: selected ? green : Theme.of(context).colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(22),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(22),
                              onTap: () => _choose(index),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: <Widget>[
                                    Text(
                                      ar ? item.ar : item.en,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      style: TextStyle(
                                        color: selected ? Colors.white : Theme.of(context).colorScheme.onSurface,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      ar ? 'الهدف ${item.goal}' : 'Goal ${item.goal}',
                                      style: TextStyle(color: selected ? Colors.white70 : muted, fontWeight: FontWeight.w700, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _tap,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: <Widget>[
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 22),
                            width: double.infinity,
                            constraints: const BoxConstraints(minHeight: 150, maxHeight: 205),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(color: green.withOpacity(0.22), width: 1.4),
                            ),
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.all(18),
                                child: Text(
                                  _items[_active].ar,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: width < 380 ? 27 : 34,
                                    height: 1.45,
                                    fontWeight: FontWeight.w900,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Column(
                            children: <Widget>[
                              Text(
                                '${_count[_active]}',
                                style: TextStyle(
                                  fontSize: width < 380 ? 76 : 92,
                                  height: 1,
                                  fontWeight: FontWeight.w900,
                                  color: green,
                                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                ar ? 'الهدف: ${_target}' : 'Target: ${_target}',
                                style: TextStyle(color: muted, fontSize: 18, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                ar ? 'الجولات المكتملة: ${_rounds[_active]}' : 'Completed rounds: ${_rounds[_active]}',
                                style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                ar ? 'انقر في أي مكان للتسبيح' : 'Tap anywhere to count',
                                style: TextStyle(color: green, fontSize: 15, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                          SizedBox(
                            height: 120,
                            width: double.infinity,
                            child: CustomPaint(painter: _TasbihBeadsPainter(color: green)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _reset,
                            icon: const Icon(Icons.restart_alt),
                            label: Text(ar ? 'تصفير' : 'Reset'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _tap,
                            icon: const Icon(Icons.touch_app),
                            label: Text(ar ? 'سبّح' : 'Count'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _TasbihBeadsPainter extends CustomPainter {
  const _TasbihBeadsPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double bead = (size.width / 17).clamp(22.0, 35.0).toDouble();
    final double y0 = size.height * 0.50;
    for (int i = 0; i < 11; i++) {
      final double t = i / 10;
      final double x = bead + t * (size.width - 2 * bead);
      final double y = y0 + (1 - (t - 0.5).abs() * 2) * 29;
      final Rect bounds = Rect.fromCircle(center: Offset(x, y), radius: bead * 0.78);
      final Paint fill = Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.34, -0.42),
          radius: 0.95,
          colors: <Color>[
            color.withOpacity(0.20),
            color.withOpacity(0.84),
            Color.lerp(color, Colors.black, 0.36)!,
          ],
          stops: const <double>[0, 0.34, 1],
        ).createShader(bounds);
      canvas.drawCircle(Offset(x, y), bead * 0.78, fill);
      canvas.drawCircle(
        Offset(x, y),
        bead * 0.78,
        Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = Colors.white.withOpacity(0.45),
      );
      canvas.drawCircle(
        Offset(x - bead * 0.22, y - bead * 0.25),
        bead * 0.16,
        Paint()..color = Colors.white.withOpacity(0.78),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TasbihBeadsPainter oldDelegate) => oldDelegate.color != color;
}
