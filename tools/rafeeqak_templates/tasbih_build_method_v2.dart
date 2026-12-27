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
                                          '$_selected:\${_counts[_selected]}',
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
                                        'من \${_arabicNumber(target)}',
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