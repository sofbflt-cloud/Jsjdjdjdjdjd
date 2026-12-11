# NOOR build setup

The Android assembly workflow rebases generated source commits on the latest main before publishing the complete app tree. See README.md for pinned projects and release prerequisites.


The latest CI applies the tasbih, privacy/terms, developer contacts, special Android permission prompts, and prayer-focus scheduling updates. Overlay and battery permissions remain optional and user-controlled in Android system settings.

CI script corrected: optional first-run overlay and battery dialogs now use Python syntax.

First-run onboarding now explains and offers the optional overlay and battery optimization permissions. Users may decline and change them later in adhan settings.

First-run permission prompt labels reuse the existing Arabic and English Android settings translations.

About screen displays developer name محمد and Telegram @mouhamed_ma.

Android overlay uses the Activity application context; the first-run DND prompt uses the existing localized silentMode label. Battery exemption opens Android's app-specific user approval intent.
