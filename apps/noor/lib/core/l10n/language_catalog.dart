class AppLanguage {
  const AppLanguage({
    required this.code,
    required this.nativeName,
    required this.englishName,
    this.isRtl = false,
  });

  final String code;
  final String nativeName;
  final String englishName;
  final bool isRtl;
}

const List<AppLanguage> kAppLanguages = <AppLanguage>[
  AppLanguage(code: 'ar', nativeName: 'العربية', englishName: 'Arabic', isRtl: true),
  AppLanguage(code: 'en', nativeName: 'English', englishName: 'English'),
  AppLanguage(code: 'fr', nativeName: 'Français', englishName: 'French'),
  AppLanguage(code: 'es', nativeName: 'Español', englishName: 'Spanish'),
  AppLanguage(code: 'tr', nativeName: 'Türkçe', englishName: 'Turkish'),
  AppLanguage(code: 'ur', nativeName: 'اردو', englishName: 'Urdu', isRtl: true),
];

String appLanguageName(String code) {
  for (final AppLanguage language in kAppLanguages) {
    if (language.code == code) return language.nativeName;
  }
  return 'English';
}
