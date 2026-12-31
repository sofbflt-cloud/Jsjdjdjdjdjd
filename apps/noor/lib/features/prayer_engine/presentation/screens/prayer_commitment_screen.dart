import 'dart:async';

import 'package:flutter/material.dart';

import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/l10n/app_localizations.dart';

class PrayerCommitmentScreen extends StatefulWidget {
  const PrayerCommitmentScreen({
    super.key,
    required this.prayer,
    required this.prayerAt,
    required this.delayMinutes,
    required this.onConfirm,
    required this.onStopAdhan,
    required this.onSnooze,
  });

  final PrayerName prayer;
  final DateTime prayerAt;
  final int delayMinutes;
  final Future<void> Function(String status) onConfirm;
  final Future<void> Function() onStopAdhan;
  final Future<bool> Function() onSnooze;

  @override
  State<PrayerCommitmentScreen> createState() => _PrayerCommitmentScreenState();
}

class _PrayerCommitmentScreenState extends State<PrayerCommitmentScreen> {
  Timer? _ticker;
  String _selected = 'on_time';
  bool _saving = false;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    // No kiosk mode and no forced wake lock: the user retains the normal
    // power button, navigation and Android screen timeout controls.
    _ticker = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  Future<void> _finish() => _finishWithStatus(_selected);

  Future<void> _finishWithStatus(String status) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onConfirm(status);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _stopAdhan() async {
    if (_saving) return;
    try {
      await widget.onStopAdhan();
      if (!mounted) return;
      final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic ? 'تم إيقاف صوت الأذان.' : 'Adhan audio stopped.')),
      );
    } catch (_) {
      if (!mounted) return;
      final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic ? 'تعذّر إيقاف صوت الأذان.' : 'Could not stop the adhan sound.')),
      );
    }
  }

  Future<void> _snooze() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final bool scheduled = await widget.onSnooze();
      if (!mounted) return;
      if (scheduled) {
        Navigator.of(context).pop();
      } else {
        final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isArabic ? 'تعذّر تأجيل الأذان.' : 'Could not snooze the adhan.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _prayerName(AppLocalizations l10n) => switch (widget.prayer) {
        PrayerName.fajr => l10n.fajr,
        PrayerName.dhuhr => l10n.dhuhr,
        PrayerName.asr => l10n.asr,
        PrayerName.maghrib => l10n.maghrib,
        PrayerName.isha => l10n.isha,
        PrayerName.sunrise => l10n.sunrise,
      };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    const Color green = Color(0xFF0C7257);
    const Color paper = Color(0xFFF7F3E9);
    final bool delayed = !_now.isBefore(widget.prayerAt.add(Duration(minutes: widget.delayMinutes)));
    final int elapsed = _now.difference(widget.prayerAt).inMinutes.clamp(0, 9999);
    final bool prayerStarted = !_now.isBefore(widget.prayerAt);
    final int timeMinutes = (prayerStarted
            ? _now.difference(widget.prayerAt).inMinutes
            : widget.prayerAt.difference(_now).inMinutes)
        .clamp(0, 9999);
    final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final String name = _prayerName(l10n);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: paper,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double scale = (constraints.maxWidth / 390).clamp(0.82, 1.18);
              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 24 * scale, vertical: 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          const Icon(Icons.lock_outline, color: green),
                          const Spacer(),
                          Text(
                            _now.hour.toString().padLeft(2, '0') + ':' +
                                _now.minute.toString().padLeft(2, '0'),
                            style: TextStyle(fontSize: 18 * scale, fontWeight: FontWeight.w800, color: Colors.black54),
                          ),
                        ],
                      ),
                      SizedBox(height: 14 * scale),
                      SizedBox(
                        width: 246 * scale,
                        height: 246 * scale,
                        child: Stack(
                          alignment: Alignment.center,
                          children: <Widget>[
                            for (final double inset in <double>[0, 18, 36])
                              Container(
                                width: (246 - inset * 2) * scale,
                                height: (246 - inset * 2) * scale,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: green.withOpacity(inset == 36 ? 0.55 : 0.18),
                                    width: 2,
                                  ),
                                ),
                              ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  delayed ? l10n.prayerTimePassed(elapsed) : l10n.prayerTimeNow,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: green, fontWeight: FontWeight.w700, fontSize: 14 * scale),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  name,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: green, fontSize: 35 * scale, height: 1.12, fontWeight: FontWeight.w900),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  prayerStarted
                                      ? (isArabic ? 'مضى $timeMinutes دقيقة منذ الأذان' : '$timeMinutes minutes since adhan')
                                      : (isArabic ? 'متبقي $timeMinutes دقيقة' : '$timeMinutes minutes remaining'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.black54, fontSize: 13 * scale, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 9),
                                Icon(Icons.lock, color: green, size: 23 * scale),
                              ],
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 10 * scale),
                      Column(
                        children: <Widget>[
                          Text(l10n.prayerFocusHadithTitle, style: TextStyle(color: green, fontSize: 19 * scale, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 10),
                          Text(
                            '«' + l10n.prayerFocusHadith + '»',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 21 * scale, height: 1.45, color: const Color(0xFF282A27), fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            l10n.prayerFocusHintLine,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.black54, fontSize: 13 * scale, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      SizedBox(height: 20 * scale),
                      Column(
                        children: <Widget>[
                          _statusTile(l10n.prayerFocusOnTime, 'on_time', scale, green),
                          _statusTile(l10n.prayerFocusLate, 'late', scale, green),
                          _statusTile(l10n.prayerFocusMissed, 'missed', scale, green),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: green,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(vertical: 17 * scale),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(48)),
                              ),
                              onPressed: _saving ? null : _finish,
                              icon: _saving
                                  ? SizedBox(width: 19 * scale, height: 19 * scale, child: const CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Icon(Icons.check_circle_outline),
                              label: Text(l10n.confirmPrayer, style: TextStyle(fontSize: 17 * scale, fontWeight: FontWeight.w900)),
                            ),
                          ),
                           const SizedBox(height: 10),
                           Wrap(
                             spacing: 8,
                             runSpacing: 8,
                             alignment: WrapAlignment.center,
                             children: <Widget>[
                               OutlinedButton.icon(
                                 onPressed: _saving ? null : _stopAdhan,
                                 icon: const Icon(Icons.volume_off_outlined),
                                 label: Text(Localizations.localeOf(context).languageCode == 'ar'
                                     ? 'إيقاف صوت الأذان' : 'Stop adhan sound'),
                               ),
                               OutlinedButton.icon(
                                 onPressed: _saving ? null : _snooze,
                                 icon: const Icon(Icons.snooze_rounded),
                                 label: Text(Localizations.localeOf(context).languageCode == 'ar'
                                     ? 'تأجيل 5 دقائق' : 'Snooze 5 minutes'),
                               ),
                             ],
                           ),
                           TextButton(
                             onPressed: _saving ? null : () => _finishWithStatus('ignored'),
                             child: Text(Localizations.localeOf(context).languageCode == 'ar'
                                 ? 'تجاهل' : 'Dismiss'),
                           ),

                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          const Icon(Icons.circle, color: green, size: 8),
                          const SizedBox(width: 8),
                          Text(l10n.prayerFocusPinned, style: TextStyle(color: Colors.black45, fontSize: 12 * scale, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _statusTile(String title, String value, double scale, Color green) {
    final bool selected = _selected == value;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        border: Border.all(color: selected ? green : green.withOpacity(0.25), width: selected ? 2 : 1.2),
        borderRadius: BorderRadius.circular(17),
        color: selected ? green.withOpacity(0.04) : Colors.transparent,
      ),
      child: RadioListTile<String>(
        value: value,
        groupValue: _selected,
        onChanged: (String? next) => setState(() => _selected = next ?? value),
        activeColor: green,
        title: Text(title, textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17 * scale)),
        controlAffinity: ListTileControlAffinity.trailing,
        contentPadding: EdgeInsets.symmetric(horizontal: 8 * scale),
        dense: true,
      ),
    );
  }
}
