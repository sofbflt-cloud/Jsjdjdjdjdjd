import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/features/asma_ul_husna/data/allah_names.dart';

class AllahNamesScreen extends ConsumerStatefulWidget {
  const AllahNamesScreen({super.key});

  @override
  ConsumerState<AllahNamesScreen> createState() => _AllahNamesScreenState();
}

class _AllahNamesScreenState extends ConsumerState<AllahNamesScreen> {
  static const String _progressKey = 'asma_ul_husna_memorized_v1';

  final TextEditingController _searchController = TextEditingController();
  Set<int> _memorized = <int>{};
  bool _loadingProgress = true;
  bool _showMemorizedOnly = false;
  String _query = '';

  bool get _isArabic => Localizations.localeOf(context).languageCode == 'ar';

  String _label(String ar, String en) => _isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProgress() async {
    try {
      final List<String>? saved =
          ref.read(sharedPreferencesProvider).getStringList(_progressKey);
      if (!mounted) return;
      setState(() {
        _memorized = (saved ?? <String>[])
            .map(int.tryParse)
            .whereType<int>()
            .where((int id) => id >= 1 && id <= kAllahNames.length)
            .toSet();
        _loadingProgress = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingProgress = false);
    }
  }

  Future<void> _toggleMemorized(AllahName name) async {
    final Set<int> next = Set<int>.from(_memorized);
    if (!next.add(name.number)) next.remove(name.number);

    setState(() => _memorized = next);
    try {
      await ref.read(sharedPreferencesProvider).setStringList(
            _progressKey,
            next.map((int id) => id.toString()).toList()..sort(),
          );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_label(
            'تعذّر حفظ التقدم على هذا الجهاز.',
            'Could not save progress on this device.',
          )),
        ),
      );
    }
  }

  List<AllahName> get _visibleNames {
    final String query = _query.trim().toLowerCase();
    return kAllahNames.where((AllahName name) {
      if (_showMemorizedOnly && !_memorized.contains(name.number)) {
        return false;
      }
      if (query.isEmpty) return true;
      return name.arabic.contains(query) ||
          name.transliteration.toLowerCase().contains(query) ||
          name.meaningAr.contains(query) ||
          name.meaningEn.toLowerCase().contains(query) ||
          name.number.toString() == query;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<AllahName> names = _visibleNames;
    final int total = kAllahNames.length;
    final int completed = _memorized.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(_label('أسماء الله الحسنى', 'The Most Beautiful Names')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: <Widget>[
          Card(
            color: scheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'وَلِلَّهِ الْأَسْمَاءُ الْحُسْنَىٰ فَادْعُوهُ بِهَا',
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      height: 1.8,
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _label(
                      '﴿ولله الأسماء الحسنى فادعوه بها﴾ — الأعراف: 180',
                      '“To Allah belong the Most Beautiful Names, so call upon Him by them.” — Qur’an 7:180',
                    ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          _label('تقدم الحفظ', 'Memorization progress'),
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      Text(
                        '$completed / $total',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: scheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: total == 0 ? 0 : completed / total,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _label(
                      'علّم الاسم بعد مراجعته، وسيُحفظ تقدمك على الجهاز.',
                      'Mark a name after reviewing it. Your progress is saved on this device.',
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchController,
            onChanged: (String value) => setState(() => _query = value),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: _label('ابحث بالاسم أو المعنى...', 'Search name or meaning...'),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: _label('مسح البحث', 'Clear search'),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close),
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SegmentedButton<bool>(
            segments: <ButtonSegment<bool>>[
              ButtonSegment<bool>(
                value: false,
                label: Text(_label('كل الأسماء', 'All names')),
                icon: const Icon(Icons.list_alt),
              ),
              ButtonSegment<bool>(
                value: true,
                label: Text(_label('المحفوظة', 'Memorized')),
                icon: const Icon(Icons.check_circle_outline),
              ),
            ],
            selected: <bool>{_showMemorizedOnly},
            showSelectedIcon: false,
            onSelectionChanged: (Set<bool> value) =>
                setState(() => _showMemorizedOnly = value.first),
          ),
          const SizedBox(height: 12),
          if (_loadingProgress)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(22),
                child: CircularProgressIndicator(),
              ),
            )
          else if (names.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Text(
                  _showMemorizedOnly
                      ? _label(
                          'لم تحفظ أي اسم بعد. ابدأ بمراجعة الأسماء ثم علّم ما حفظته.',
                          'No memorized names yet. Review the names and mark the ones you have memorized.',
                        )
                      : _label('لا توجد نتائج مطابقة.', 'No matching names found.'),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            for (final AllahName name in names)
              _AllahNameTile(
                name: name,
                memorized: _memorized.contains(name.number),
                isArabic: _isArabic,
                onToggle: () => _toggleMemorized(name),
                onOpen: () => _showDetails(name),
              ),
          const SizedBox(height: 12),
          _SourceNote(isArabic: _isArabic),
        ],
      ),
    );
  }

  Future<void> _showDetails(AllahName name) async {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                name.arabic,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                name.transliteration,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 14),
              Text(
                _label('المعنى', 'Meaning'),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Text(
                _isArabic ? name.meaningAr : name.meaningEn,
                textAlign: _isArabic ? TextAlign.right : TextAlign.left,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  _toggleMemorized(name);
                },
                icon: Icon(
                  _memorized.contains(name.number)
                      ? Icons.check_circle
                      : Icons.bookmark_add_outlined,
                ),
                label: Text(
                  _memorized.contains(name.number)
                      ? _label('إزالة من المحفوظ', 'Remove from memorized')
                      : _label('علّمت هذا الاسم', 'Mark as memorized'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllahNameTile extends StatelessWidget {
  const _AllahNameTile({
    required this.name,
    required this.memorized,
    required this.isArabic,
    required this.onToggle,
    required this.onOpen,
  });

  final AllahName name;
  final bool memorized;
  final bool isArabic;
  final VoidCallback onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: <Widget>[
              CircleAvatar(
                radius: 19,
                backgroundColor: memorized
                    ? scheme.primary
                    : scheme.secondaryContainer,
                foregroundColor: memorized
                    ? scheme.onPrimary
                    : scheme.onSecondaryContainer,
                child: Text(
                  name.number.toString(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name.arabic,
                      textDirection: TextDirection.rtl,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontFamily: 'IBMPlexSansArabic',
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name.transliteration,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isArabic ? name.meaningAr : name.meaningEn,
                      textAlign: isArabic ? TextAlign.right : TextAlign.left,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: memorized
                    ? (isArabic ? 'إزالة علامة الحفظ' : 'Remove memorized mark')
                    : (isArabic ? 'تمت المراجعة والحفظ' : 'Mark as memorized'),
                onPressed: onToggle,
                icon: Icon(
                  memorized
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color: memorized ? scheme.primary : scheme.outline,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceNote extends StatelessWidget {
  const _SourceNote({required this.isArabic});

  final bool isArabic;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextStyle? style = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
          height: 1.55,
        );

    return Card(
      color: scheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Text(
          isArabic
              ? 'المراجع والتنبيه العلمي:\n'
                  '• القرآن الكريم: الأعراف (7:180).\n'
                  '• أصل حديث التسعة والتسعين: صحيح البخاري (7392) وصحيح مسلم (2677).\n'
                  '• سرد الأسماء في القائمة المشهورة: جامع الترمذي (3507). وفي رواية الترمذي (3508) ورد أصل الحديث دون سرد الأسماء؛ لذلك يناقش أهل العلم ثبوت القائمة التفصيلية بعينها.\n'
                  'هذه قائمة تعليمية مشهورة، ولا تعني حصر أسماء الله فيها؛ فله سبحانه أسماء لم يطلعنا عليها.'
              : 'Sources and scholarly note:\n'
                  '• Qur’an 7:180.\n'
                  '• The authentic hadith about the ninety-nine names: Sahih al-Bukhari 7392 and Sahih Muslim 2677.\n'
                  '• The familiar detailed enumeration is reported in Jami at-Tirmidhi 3507. In Tirmidhi 3508 the core hadith is narrated without listing the names; scholars therefore discuss the attribution of this exact enumeration.\n'
                  'This is a well-known learning list, not a claim that Allah’s names are limited to these ninety-nine.',
          style: style,
        ),
      ),
    );
  }
}
