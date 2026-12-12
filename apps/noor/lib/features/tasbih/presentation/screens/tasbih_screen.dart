import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/l10n/app_localizations.dart';

class TasbihScreen extends StatefulWidget {
  const TasbihScreen({super.key});

  @override
  State<TasbihScreen> createState() => _TasbihScreenState();
}

class _TasbihScreenState extends State<TasbihScreen> with TickerProviderStateMixin {
  static const List<int> _targets = <int>[33, 33, 34, 33];
  static const List<String> _countKeys = <String>[
    'muslim.tasbih.subhan', 'muslim.tasbih.hamd',
    'muslim.tasbih.tahlil', 'muslim.tasbih.takbir',
  ];
  static const List<String> _roundKeys = <String>[
    'muslim.tasbih.rounds.subhan', 'muslim.tasbih.rounds.hamd',
    'muslim.tasbih.rounds.tahlil', 'muslim.tasbih.rounds.takbir',
  ];

  final List<int> _counts = <int>[0, 0, 0, 0];
  final List<int> _rounds = <int>[0, 0, 0, 0];
  int _selected = 0;
  bool _loaded = false;
  late final AnimationController _beadMotion;

  List<String> _labels(AppLocalizations l10n) => <String>[
        l10n.tasbihSubhan, l10n.tasbihHamd,
        l10n.tasbihTahlil, l10n.tasbihTakbir,
      ];

  @override
  void initState() {
    super.initState();
    _beadMotion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    unawaited(_load());
  }

  @override
  void dispose() {
    _beadMotion.dispose();
    super.dispose();
  }

  void _animateBeads() {
    unawaited(_beadMotion.forward(from: 0).then((_) {
      if (mounted) _beadMotion.reverse();
    }));
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      for (int i = 0; i < 4; i++) {
        _counts[i] = (prefs.getInt(_countKeys[i]) ?? 0).clamp(0, _targets[i] - 1).toInt();
        _rounds[i] = prefs.getInt(_roundKeys[i]) ?? 0;
      }
      _selected = (prefs.getInt('muslim.tasbih.selected') ?? 0).clamp(0, 3).toInt();
      _loaded = true;
    });
  }

  Future<void> _save() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (int i = 0; i < 4; i++) {
      await prefs.setInt(_countKeys[i], _counts[i]);
      await prefs.setInt(_roundKeys[i], _rounds[i]);
    }
    await prefs.setInt('muslim.tasbih.selected', _selected);
  }

  Future<void> _increment() async {
    if (!_loaded) return;
    HapticFeedback.selectionClick();
    _animateBeads();
    setState(() {
      if (_counts[_selected] + 1 >= _targets[_selected]) {
        _counts[_selected] = 0;
        _rounds[_selected]++;
        HapticFeedback.mediumImpact();
      } else {
        _counts[_selected]++;
      }
    });
    await _save();
  }

  Future<void> _select(int index) async {
    setState(() => _selected = index);
    await _save();
  }

  Future<void> _resetSelected() async {
    setState(() {
      _counts[_selected] = 0;
      _rounds[_selected] = 0;
    });
    HapticFeedback.mediumImpact();
    await _save();
  }

  Future<void> _resetAll() async {
    setState(() {
      for (int i = 0; i < 4; i++) {
        _counts[i] = 0;
        _rounds[i] = 0;
      }
    });
    await _save();
  }

  String _arabicNumber(int value) {
    const String western = '0123456789';
    const String arabic = '٠١٢٣٤٥٦٧٨٩';
    return value.toString().split('').map((String c) {
      final int i = western.indexOf(c);
      return i < 0 ? c : arabic[i];
    }).join();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ThemeData theme = Theme.of(context);
    const Color green = Color(0xFF0C7257);
    const Color paper = Color(0xFFF7F5EF);
    final List<String> labels = _labels(l10n);
    final int target = _targets[_selected];
    final int totalRounds = _rounds.fold<int>(0, (int a, int b) => a + b);

    return Scaffold(
      backgroundColor: theme.brightness == Brightness.dark
          ? theme.scaffoldBackgroundColor : paper,
      appBar: AppBar(
        title: Text(l10n.tasbih),
        actions: <Widget>[
          PopupMenuButton<String>(
            tooltip: l10n.tasbihReset,
            onSelected: (String value) => value == 'all' ? _resetAll() : _resetSelected(),
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(value: 'selected', child: Text(l10n.tasbihReset)),
              const PopupMenuItem<String>(value: 'all', child: Text('تصفير الكل')),
            ],
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double scale = (constraints.maxWidth / 390).clamp(0.78, 1.25).toDouble();
            return Column(
              children: <Widget>[
                SizedBox(
                  height: 96 * scale,
                  child: ListView.separated(
                    reverse: true,
                    padding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 8),
                    scrollDirection: Axis.horizontal,
                    itemCount: 4,
                    separatorBuilder: (_, __) => SizedBox(width: 8 * scale),
                    itemBuilder: (BuildContext context, int index) {
                      final bool active = _selected == index;
                      return GestureDetector(
                        onTap: () => _select(index),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 116 * scale,
                          padding: EdgeInsets.symmetric(horizontal: 8 * scale, vertical: 10),
                          decoration: BoxDecoration(
                            color: active ? green : theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(20 * scale),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(labels[index], maxLines: 2, textAlign: TextAlign.center,
                                style: TextStyle(color: active ? Colors.white : theme.colorScheme.onSurface,
                                  fontSize: 13 * scale, fontWeight: FontWeight.w900)),
                              const SizedBox(height: 6),
                              Text(_arabicNumber(_targets[index]) + ' مرة',
                                style: TextStyle(color: active ? Colors.white70 : theme.colorScheme.onSurfaceVariant,
                                  fontSize: 11 * scale, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _increment,
                    child: Column(
                      children: <Widget>[
                        const Spacer(flex: 2),
                        Container(
                          margin: EdgeInsets.symmetric(horizontal: 18 * scale),
                          width: double.infinity,
                          constraints: BoxConstraints(minHeight: 132 * scale),
                          padding: EdgeInsets.symmetric(horizontal: 18 * scale, vertical: 28 * scale),
                          decoration: BoxDecoration(
                            color: theme.brightness == Brightness.dark ? theme.colorScheme.surface : const Color(0xFFF8F7F2),
                            border: Border.all(color: green.withOpacity(0.22), width: 1.3),
                            borderRadius: BorderRadius.circular(28 * scale),
                          ),
                          alignment: Alignment.center,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            child: Text(labels[_selected], key: ValueKey<int>(_selected),
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 29 * scale, height: 1.5,
                                fontWeight: FontWeight.w900, color: theme.colorScheme.onSurface)),
                          ),
                        ),
                        SizedBox(height: 24 * scale),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 120),
                          child: Text(_arabicNumber(_counts[_selected]),
                            key: ValueKey<String>(_selected.toString() + ':' + _counts[_selected].toString()),
                            style: TextStyle(fontSize: 88 * scale, height: 1, color: green,
                              fontWeight: FontWeight.w900,
                              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()])),
                        ),
                        SizedBox(height: 10 * scale),
                        Text(l10n.tasbihTargetLabel + ': ' + _arabicNumber(target),
                          style: TextStyle(fontSize: 18 * scale,
                            color: theme.colorScheme.onSurfaceVariant, fontWeight: FontWeight.w800)),
                        SizedBox(height: 10 * scale),
                        Text(l10n.tasbihTapHint,
                          style: TextStyle(fontSize: 15 * scale, color: green, fontWeight: FontWeight.w800)),
                        const Spacer(flex: 2),
                        SizedBox(
                          height: 190 * scale,
                          width: double.infinity,
                          child: AnimatedBuilder(
                            animation: _beadMotion,
                            builder: (BuildContext context, Widget? child) => CustomPaint(
                              painter: _TasbihBeadsPainter(
                                color: green,
                                progress: target == 0 ? 0 : _counts[_selected] / target,
                                phase: _beadMotion.value,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(18 * scale, 0, 18 * scale, 16 * scale),
                  child: Row(
                    children: <Widget>[
                      Expanded(child: _TasbihStat(label: l10n.tasbihCount,
                        value: _arabicNumber(_rounds[_selected] * target + _counts[_selected]))),
                      SizedBox(width: 10 * scale),
                      Expanded(child: _TasbihStat(label: l10n.tasbihCompletedRounds,
                        value: _arabicNumber(totalRounds))),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TasbihStat extends StatelessWidget {
  const _TasbihStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(15),
      color: Theme.of(context).colorScheme.surfaceContainerHighest),
    child: Row(children: <Widget>[
      Expanded(child: Text(label, style: Theme.of(context).textTheme.labelMedium)),
      Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
    ]),
  );
}

class _TasbihBeadsPainter extends CustomPainter {
  const _TasbihBeadsPainter({
    required this.color,
    required this.progress,
    required this.phase,
  });

  final Color color;
  final double progress;
  final double phase;

  static const int _beadCount = 33;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // The string and bead centres use the entire available width. The first
    // and last beads sit just inside the canvas edge, without a side inset.
    final double spacing = size.width / _beadCount;
    final double radius = (spacing * 0.46).clamp(4.2, 18.0).toDouble();
    final double baseY = size.height * 0.43;
    final double curveDepth = size.height * 0.25;

    final Paint stringPaint = Paint()
      ..color = color.withOpacity(0.52)
      ..strokeWidth = (radius * 0.22).clamp(1.4, 3.2).toDouble()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final Path stringPath = Path()
      ..moveTo(0, baseY)
      ..quadraticBezierTo(
        size.width * 0.5,
        baseY + curveDepth * 1.65,
        size.width,
        baseY,
      );
    canvas.drawPath(stringPath, stringPaint);

    final int activeIndex =
        (progress.clamp(0.0, 1.0) * _beadCount).floor().clamp(0, _beadCount - 1).toInt();
    final double pulse = math.sin(phase * math.pi).clamp(0.0, 1.0).toDouble();
    final double activeScale = 1.0 + pulse * 0.34;

    for (int index = 0; index < _beadCount; index++) {
      final double t = (index + 0.5) / _beadCount;
      final double distanceFromMiddle = (t - 0.5).abs() * 2;
      final double y = baseY + curveDepth * (1 - distanceFromMiddle * distanceFromMiddle);
      final bool completed = index < activeIndex;
      final bool active = index == activeIndex;

      // Only the bead that is being counted moves. This makes every tap read
      // as a physical step along the tasbih rather than a uniform wave.
      final double lift = active ? pulse * radius * 0.48 : 0;
      final double x = size.width * t;
      final Offset centre = Offset(x, y - lift);
      final double beadRadius = radius * (active ? activeScale : 1.0);
      final Rect beadRect = Rect.fromCircle(
        center: centre,
        radius: beadRadius,
      );

      if (active) {
        canvas.drawCircle(
          centre,
          beadRadius * (1.42 + pulse * 0.12),
          Paint()
            ..color = color.withOpacity(0.13 + pulse * 0.18)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
        canvas.drawCircle(
          centre,
          beadRadius * 1.42,
          Paint()
            ..color = color.withOpacity(0.48 + pulse * 0.22)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4 + pulse * 1.2,
        );
      }

      final Color highlight =
          Color.lerp(color, Colors.white, completed || active ? 0.76 : 0.60)!;
      final Paint beadPaint = Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.38, -0.44),
          radius: 1.12,
          colors: <Color>[
            highlight,
            Color.lerp(color, Colors.white, 0.16)!,
            color,
            Color.lerp(color, Colors.black, 0.48)!,
          ],
          stops: const <double>[0, 0.27, 0.68, 1],
        ).createShader(beadRect);

      canvas.drawCircle(centre, beadRadius, beadPaint);
      canvas.drawCircle(
        centre,
        beadRadius,
        Paint()
          ..color = Colors.white.withOpacity(active ? 0.68 : 0.30)
          ..style = PaintingStyle.stroke
          ..strokeWidth = active ? 1.9 : 1.0,
      );
      canvas.drawCircle(
        Offset(
          centre.dx - beadRadius * 0.30,
          centre.dy - beadRadius * 0.34,
        ),
        beadRadius * 0.20,
        Paint()..color = Colors.white.withOpacity(0.82),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TasbihBeadsPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.progress != progress ||
      oldDelegate.phase != phase;
}
