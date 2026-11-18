# لوحة التحكم

لوحة تحكم غرف المسابقات في المتصفح (Flutter web).

- تتكلم مع الخادم فقط عبر `lib/backend/admin_backend.dart`. كود Supabase موجود في `lib/backend/supabase_admin_backend.dart` وحده.
- كل صلاحية تُفحص في قاعدة البيانات (RLS)، واللوحة تُخفي فقط الأقسام غير المسموحة.
- كل نصوص اللوحة في `lib/l10n/app_ar.arb`.
- الألوان والخط من الحزمة المشتركة `packages/brand`.

## التشغيل

```
cd admin
cp config/dev.example.json config/dev.json   # ثم ضع عنوان المشروع والمفتاح العام
flutter run -d chrome --web-port 3000 --dart-define-from-file=config/dev.json
flutter test
```

المنفذ 3000 مهم: الدخول (رابط البريد أو Google) يعود إلى `http://localhost:3000`، وهو `site_url` في Supabase.

## عند رفع اللوحة على الإنترنت

أضف عنوانها الجديد إلى `additional_redirect_urls` في `supabase/config.toml` ثم `supabase config push`، وإلا يرفض Supabase العودة إليه بعد الدخول.
