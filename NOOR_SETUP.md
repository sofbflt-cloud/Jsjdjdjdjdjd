# NOOR build setup

The Android assembly workflow rebases generated source commits on the latest main before publishing the complete app tree. See README.md for pinned projects and release prerequisites.


The latest CI applies the tasbih, privacy/terms, developer contacts, special Android permission prompts, and prayer-focus scheduling updates. Overlay and battery permissions remain optional and user-controlled in Android system settings.

CI script corrected: optional first-run overlay and battery dialogs now use Python syntax.
