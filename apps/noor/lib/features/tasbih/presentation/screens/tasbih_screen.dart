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
    bool completed = false;
    setState(() {
      final int current = _selected;
      if (_counts[current] + 1 >= _targets[current]) {
        _counts[current] = 0;
        _rounds[current]++;
        _selected = (current + 1) % _targets.length;
        completed = true;
      } else {
        _counts[current]++;
      }
    });
    if (completed) HapticFeedback.mediumImpact();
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
    final bool dark = theme.brightness == Brightness.dark;
    const Color green = Color(0xFF174B3A);
    const Color gold = Color(0xFFC5A45D);
    const Color paper = Color(0xFFF6F3EA);
    final Color accent = dark ? theme.colorScheme.primary : green;
    final Color ink = theme.colorScheme.onSurface;
    final List<String> labels = _labels(l10n);
    final int target = _targets[_selected];
    final int totalRounds = _rounds.fold<int>(0, (int a, int b) => a + b);

    return Scaffold(
      backgroundColor: dark ? theme.scaffoldBackgroundColor : paper,
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          l10n.tasbih,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: <Widget>[
          PopupMenuButton<String>(
            tooltip: l10n.tasbihReset,
            onSelected: (String value) =>
                value == 'all' ? _resetAll() : _resetSelected(),
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'selected',
                child: Text(l10n.tasbihReset),
              ),
              const PopupMenuItem<String>(
                value: 'all',
                child: Text('تصفير الكل'),
              ),
            ],
            icon: const Icon(Icons.restart_alt_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double scale =
                (constraints.maxWidth / 390).clamp(0.82, 1.18).toDouble();
            final double diameter = math.min(
              constraints.maxWidth - 34 * scale,
              constraints.maxHeight * 0.53,
            ).clamp(224.0, 326.0).toDouble();

            return Column(
              children: <Widget>[
                SizedBox(
                  height: 56 * scale,
                  child: ListView.separated(
                    padding: EdgeInsets.symmetric(
                      horizontal: 13 * scale,
                      vertical: 5,
                    ),
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    itemCount: labels.length,
                    separatorBuilder: (_, __) => SizedBox(width: 7 * scale),
                    itemBuilder: (BuildContext context, int index) {
                      final bool selected = _selected == index;
                      return ChoiceChip(
                        label: Text(
                          labels[index],
                          style: TextStyle(
                            fontSize: 12.5 * scale,
                            fontWeight: FontWeight.w800,
                            color: selected ? Colors.white : ink,
                          ),
                        ),
                        selected: selected,
                        showCheckmark: false,
                        selectedColor: accent,
                        backgroundColor: theme.colorScheme.surface,
                        side: BorderSide(
                          color: selected ? accent : theme.dividerColor,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        onSelected: (_) => _select(index),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(top: 2 * scale, bottom: 3 * scale),
                  child: Text(
                    labels[_selected],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18 * scale,
                      fontWeight: FontWeight.w900,
                      color: accent,
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: SizedBox.square(
                      dimension: diameter,
                      child: Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          AnimatedBuilder(
                            animation: _beadMotion,
                            builder: (BuildContext context, Widget? child) =>
                                CustomPaint(
                              size: Size.square(diameter),
                              painter: _TasbihBeadsPainter(
                                color: accent,
                                progress: target == 0
                                    ? 0
                                    : _counts[_selected] / target,
                                beadCount: target,
                                completedCount: _counts[_selected],
                                phase: _beadMotion.value,
                              ),
                            ),
                          ),
                          Material(
                            color: dark
                                ? theme.colorScheme.surface
                                : const Color(0xFFFFFEF8),
                            shape: CircleBorder(
                              side: BorderSide(
                                color: gold.withOpacity(0.72),
                                width: 1.7,
                              ),
                            ),
                            elevation: 3,
                            shadowColor: Colors.black.withOpacity(0.12),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _increment,
                              child: SizedBox.square(
                                dimension: diameter * 0.55,
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: <Widget>[
                                      Text(
                                        _arabicNumber(_counts[_selected]),
                                        key: ValueKey<String>(
                                          '$_selected:${_counts[_selected]}',
                                        ),
                                        style: TextStyle(
                                          fontSize: 55 * scale,
                                          height: 1.04,
                                          color: accent,
                                          fontWeight: FontWeight.w900,
                                          fontFeatures: const <FontFeature>[
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        'من ${_arabicNumber(target)}',
                                        style: TextStyle(
                                          fontSize: 13 * scale,
                                          color: theme.colorScheme.onSurfaceVariant,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 7),
                                      Text(
                                        l10n.tasbihTapHint,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 10.5 * scale,
                                          color: theme.colorScheme.onSurfaceVariant,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    15 * scale,
                    2 * scale,
                    15 * scale,
                    14 * scale,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: _TasbihStat(
                          label: l10n.tasbihCount,
                          value: _arabicNumber(
                            _rounds[_selected] * target + _counts[_selected],
                          ),
                        ),
                      ),
                      SizedBox(width: 9 * scale),
                      Expanded(
                        child: _TasbihStat(
                          label: l10n.tasbihCompletedRounds,
                          value: _arabicNumber(totalRounds),
                        ),
                      ),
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
    required this.beadCount,
    required this.completedCount,
    required this.phase,
  });

  final Color color;
  final double progress;
  final int beadCount;
  final int completedCount;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final double cx = size.width / 2;
    final double cy = size.height / 2;
    final double rx = size.shortestSide * 0.405;
    final double ry = size.shortestSide * 0.405;
    final double spacing = 2 * math.pi / beadCount;
    final double beadRadius = (size.width / beadCount * 0.44).clamp(4.2, 7.2);
    final Rect loop = Rect.fromCenter(
      center: Offset(cx, cy),
      width: rx * 2,
      height: ry * 2,
    );
    final Paint thread = Paint()
      ..color = color.withOpacity(0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    canvas.drawOval(loop, thread);

    final Paint progressArc = Paint()
      ..color = const Color(0xFFC6A15A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(loop, -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0).toDouble(), false, progressArc);

    final double movement = math.sin(phase * math.pi);
    final int activeIndex = completedCount <= 0
        ? 0
        : (completedCount - 1).clamp(0, beadCount - 1).toInt();
    for (int i = 0; i < beadCount; i++) {
      final double localWave = math.sin(phase * math.pi + i * 0.43);
      final double angle = -math.pi / 2 +
          i * spacing +
          movement * 0.12 +
          localWave * 0.025;
      final double radial = 1 + localWave * movement * 0.018;
      final Offset centre = Offset(
        cx + rx * math.cos(angle) * radial,
        cy + ry * math.sin(angle) * radial - localWave * movement * 4.2,
      );
      final bool completed = i < completedCount;
      final bool active = i == activeIndex;
      final double pulse = active ? movement * 0.24 : 0;
      final double radius = beadRadius * (active ? 1.18 + pulse : 1.0);
      final Rect beadRect = Rect.fromCircle(center: centre, radius: radius);
      final Color base = active
          ? const Color(0xFFC6A15A)
          : completed
              ? Color.lerp(color, const Color(0xFFC6A15A), 0.35)!
              : color;
      final Paint bead = Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.42),
          radius: 1.15,
          colors: <Color>[
            Color.lerp(base, Colors.white, 0.82)!,
            Color.lerp(base, Colors.white, 0.18)!,
            base,
            Color.lerp(base, Colors.black, 0.42)!,
          ],
          stops: const <double>[0, 0.24, 0.68, 1],
        ).createShader(beadRect);
      canvas.drawCircle(centre, radius, bead);
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..color = Colors.white.withOpacity(0.48)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      canvas.drawCircle(
        Offset(centre.dx - radius * 0.28, centre.dy - radius * 0.33),
        radius * 0.23,
        Paint()..color = Colors.white.withOpacity(0.82),
      );
      if (active) {
        canvas.drawCircle(
          centre,
          radius + 3,
          Paint()
            ..color = const Color(0xFFDDB65B).withOpacity(0.72)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }

    final Offset top = Offset(cx, cy - ry - beadRadius * 1.35);
    canvas.drawCircle(top, beadRadius * 1.15,
        Paint()..color = const Color(0xFFD5B36A));
    canvas.drawLine(
      Offset(cx, top.dy - beadRadius),
      Offset(cx, 5),
      Paint()
        ..color = color.withOpacity(0.55)
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _TasbihBeadsPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.progress != progress ||
      oldDelegate.beadCount != beadCount ||
      oldDelegate.completedCount != completedCount ||
      oldDelegate.phase != phase;
}
