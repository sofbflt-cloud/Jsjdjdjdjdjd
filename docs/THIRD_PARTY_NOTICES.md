# إشعارات ومصادر الطرف الثالث

هذا المشروع يضم كوداً ومكتبات وبيانات وأصولاً من مصادر متعددة. لا يفترض هذا الملف أن جميع المواد تخضع لترخيص واحد.

## مشاريع المصدر

| المكوّن | المصدر المثبت | الترخيص المعروف من ملف المصدر |
|---|---|---|
| تطبيق Flutter الأساسي | [omaryounesEG/awan](https://github.com/omaryounesEG/awan) — commit `71a553afbd54a2b2408ee61c070c7b191be280a4` | MIT — `apps/noor/LICENSE` |
| مكتبة القرآن المساندة | [alheekmahlib/quran_library](https://github.com/alheekmahlib/quran_library) — commit `a292b6da4e74e6c1f7d8093b08b3c423a74d7c69` | MIT — `apps/noor/third_party/quran_library/LICENSE`؛ توجد إشعارات إضافية داخل المصدر |
| مصدر Ansari | [iaser-ai/ansari](https://github.com/iaser-ai/ansari) — commit `6805cc45474fc3bcb28bddf0b7ccaf23557f17c9` | MIT — `apps/noor/backend/ansari/LICENSE` |
| GraphView | ضمن `apps/noor/third_party/graphview` | MIT — `apps/noor/third_party/graphview/LICENSE` |

## مواد تحتاج جرداً مستقلاً قبل إعادة التوزيع

ترخيص كود التطبيق لا يمنح تلقائياً حق إعادة نشر كل بياناته وأصوله. يجب التحقق من شروط وإسناد كل من:

- نص المصحف ورسمه ومصادر بياناته وأرقام الآيات.
- خطوط Amiri Quran وScheherazade New وUthmanic Hafs وIBM Plex Arabic، وإرفاق OFL/ملفات الترخيص المناسبة.
- التلاوات والأذان والتنبيهات الصوتية وأصوات الأذكار.
- قواعد الحديث والرواة وشروح الحديث والتفسير.
- الكتب المؤرشفة وملفات المكتبة، وبيانات المتشابهات.
- أي نماذج ذكاء اصطناعي أو tokenizer أو embeddings أو مكتبات native.

في شجرة المشروع توجد تراخيص إضافية لمواد محددة، مثل `apps/noor/third_party/quran_library/NOTICE` و`apps/noor/third_party/quran_library/assets/quran_lab/LICENSE-QuranLab-NPL-1.2.txt` وملف OFL في شجرة ansari. يجب قراءة كل إشعار في سياقه وعدم اعتبار ترخيص الكود ترخيصاً للمواد الدينية أو الصوتية.

## سياسة التوزيع

لا يضع المستودع رخصة عامة واحدة على الجذر حالياً، لأن الملفات المرفقة لها أصحاب حقوق وشروط مختلفة. حافظ على ملفات LICENSE وNOTICE الأصلية عند النسخ أو إعادة التوزيع، ولا تنشر محتوى لا تملك حق توزيعه.
