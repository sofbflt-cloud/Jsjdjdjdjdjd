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
    const Color green = Color(0xFF174B3A);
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
                  height: 88 * scale,
                  child: ListView.separated(
                    reverse: true,
                    padding: EdgeInsets.symmetric(
                      horizontal: 14 * scale,
                      vertical: 8,
                    ),
                    scrollDirection: Axis.horizontal,
                    itemCount: 4,
                    separatorBuilder: (_, __) => SizedBox(width: 8 * scale),
                    itemBuilder: (BuildContext context, int index) {
                      final bool active = _selected == index;
                      return InkWell(
                        borderRadius: BorderRadius.circular(22 * scale),
                        onTap: () => _select(index),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          width: 112 * scale,
                          padding: EdgeInsets.symmetric(
                            horizontal: 8 * scale,
                            vertical: 9 * scale,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? green
                                : theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(22 * scale),
                            border: Border.all(
                              color: active
                                  ? const Color(0xFFC6A15A)
                                  : green.withOpacity(0.10),
                              width: active ? 1.6 : 1,
                            ),
                            boxShadow: active
                                ? <BoxShadow>[
                                    BoxShadow(
                                      color: green.withOpacity(0.16),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ]
                                : const <BoxShadow>[],
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(
                                labels[index],
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: active
                                      ? Colors.white
                                      : theme.colorScheme.onSurface,
                                  fontSize: 12.5 * scale,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              SizedBox(height: 5 * scale),
                              Text(
                                _arabicNumber(_targets[index]) + ' مرة',
                                style: TextStyle(
                                  color: active
                                      ? Colors.white70
                                      : theme.colorScheme.onSurfaceVariant,
                                  fontSize: 10.5 * scale,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Expanded(
                  child: Column(
                    children: <Widget>[
                      Expanded(
                        child: Center(
                          child: LayoutBuilder(
                            builder: (
                              BuildContext context,
                              BoxConstraints dialConstraints,
                            ) {
                              final double dialSize = math.min(
                                248 * scale,
                                math.min(
                                  dialConstraints.maxWidth - 28 * scale,
                                  dialConstraints.maxHeight - 8 * scale,
                                ),
                              ).clamp(132 * scale, 248 * scale).toDouble();
                              return SizedBox(
                                width: dialSize,
                                height: dialSize,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: <Widget>[
                                    SizedBox.expand(
                                      child: CircularProgressIndicator(
                                        value: target == 0
                                            ? 0
                                            : _counts[_selected] / target,
                                        strokeWidth: 8 * scale,
                                        strokeCap: StrokeCap.round,
                                        backgroundColor:
                                            green.withOpacity(0.13),
                                        valueColor:
                                            const AlwaysStoppedAnimation<Color>(
                                          Color(0xFFC6A15A),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: EdgeInsets.all(17 * scale),
                                      child: Material(
                                        color: theme.brightness == Brightness.dark
                                            ? theme.colorScheme.surface
                                            : const Color(0xFFFCF9F2),
                                        elevation: 3,
                                        shape: CircleBorder(
                                          side: BorderSide(
                                            color: green.withOpacity(0.20),
                                            width: 1.2,
                                          ),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          customBorder: const CircleBorder(),
                                          onTap: _increment,
                                          child: SizedBox.expand(
                                            child: Center(
                                              child: Padding(
                                                padding: EdgeInsets.all(12 * scale),
                                                child: Column(
                                                  mainAxisSize: MainAxisSize.min,
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: <Widget>[
                                                    Text(
                                                      labels[_selected],
                                                      textAlign: TextAlign.center,
                                                      maxLines: 2,
                                                      style: TextStyle(
                                                        fontSize: 17 * scale,
                                                        height: 1.35,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        color: theme.colorScheme
                                                            .onSurface,
                                                      ),
                                                    ),
                                                    SizedBox(height: 5 * scale),
                                                    AnimatedSwitcher(
                                                      duration: const Duration(
                                                        milliseconds: 160,
                                                      ),
                                                      child: Text(
                                                        _arabicNumber(
                                                          _counts[_selected],
                                                        ),
                                                        key: ValueKey<String>(
                                                          '$_selected:${_counts[_selected]}',
                                                        ),
                                                        style: TextStyle(
                                                          fontSize: 54 * scale,
                                                          height: 1.05,
                                                          color: green,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          fontFeatures:
                                                              const <FontFeature>[
                                                            FontFeature
                                                                .tabularFigures(),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                    SizedBox(height: 4 * scale),
                                                    Text(
                                                      'من ' + _arabicNumber(target),
                                                      style: TextStyle(
                                                        fontSize: 12 * scale,
                                                        color: theme.colorScheme
                                                            .onSurfaceVariant,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                    SizedBox(height: 7 * scale),
                                                    Icon(
                                                      Icons.touch_app_rounded,
                                                      size: 19 * scale,
                                                      color: const Color(
                                                        0xFFC6A15A,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.only(
                          top: 2 * scale,
                          bottom: 4 * scale,
                        ),
                        child: Text(
                          l10n.tasbihTapHint,
                          style: TextStyle(
                            fontSize: 13 * scale,
                            color: green,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 112 * scale,
                        width: double.infinity,
                        child: AnimatedBuilder(
                          animation: _beadMotion,
                          builder: (BuildContext context, Widget? child) =>
                              CustomPaint(
                            painter: _TasbihBeadsPainter(
                              color: green,
                              progress: target == 0
                                  ? 0
                                  : _counts[_selected] / target,
                              beadCount: target,
                              completedCount: _counts[_selected],
                              phase: _beadMotion.value,
                            ),
                          ),
                        ),
                      ),
                    ],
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
    final double rx = size.width * 0.43;
    final double ry = size.height * 0.39;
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
