# Mizan Doc

> **Mizan Doc pilot site:** [mizandoc.site](https://mizandoc.site) (also [www.mizandoc.site](https://www.mizandoc.site)) is live on Cloudflare Pages and connected to the Production Supabase project. The tenant schema and a rollback-only two-organization RLS smoke test are verified. The platform is **not yet cleared for real company data**: Auth email/redirect setup, leaked-password protection, full authenticated browser E2E, and payment readiness remain open. The current Mizan Doc tenant has no financial test rows; it can be populated from scratch. See the [latest rollout and pilot gates](docs/MIZAN_DOC_PRODUCTION_ROLLOUT_STATUS_2026-12-01.md) and [commercial architecture](docs/commercial/README.md).

نظام إدارة مالي داخلي مبني باستخدام React + TypeScript + Vite وSupabase.

## Local development

1. Install Node.js 20+ and dependencies:

```bash
npm install
```

2. Copy `.env.example` to `.env.local`.
3. In `.env.local`, replace `PASTE_DEVELOPMENT_PUBLISHABLE_OR_ANON_KEY_HERE` with the **publishable key (or legacy anon key) from the Development Supabase project** whose ref is `buvaukrdvsxvfynwyoku`.
4. Start Vite:

```bash
npm run dev
```

The local Vite development build is deliberately blocked unless it targets the Development project. It cannot accidentally send requests to the Production Supabase project. The URL, key, and project ref must all match. Vite loads `.env.local` automatically; restart the dev server after changing it.

Use only a publishable/anon key in the browser. Never put a `service_role` key or any secret key in a `VITE_*` variable. Local environment files are git-ignored.

For Cloudflare Pages, configure Preview with the Development project's URL/key/ref and Production with the Production project's URL/key/ref. Do not change the production environment variables when setting up local development.

To verify a production build locally:

```bash
npm run build
npm run preview
```

## الوظائف الحالية

- إدارة المشروعات والأشخاص والمستثمرين.
- إعداد طريقة توزيع أرباح وخسائر كل مشروع.
- اتفاقيات المستثمرين، مع السماح بترك تاريخ الانتهاء فارغًا.
- الحسابات المالية وعرض الأرصدة المحسوبة من القيود المرحلة، مع إمكانية ربط حسابات الخزينة والبنك بمشروع محدد أو تركها عامة مشتركة.
- تسجيل الرصيد الافتتاحي المسموح به بقيد يومية متوازن ومعتمد من المالك، مع منع الأرصدة الافتتاحية غير المترابطة محاسبيًا.
- تسجيل الإيرادات والمصروفات والتحويلات والاستثمارات والسحوبات من خلال RPC محاسبي، مع منع السحب الزائد عن رأس مال المستثمر أو الصرف من خزينة غير كافية.
- التحويل الداخلي بين أموال المشروع والخزينة/البنك مع منع التحويل بين مشروعين مختلفين، والتحقق من العملة وطبيعة الحساب والرصيد المتاح.
- تعديل الحركة مع سبب موثق وقيد عكسي، وإلغاء الحركة للمالك مع قيد عكسي.
- سجل تدقيق لتعديلات وإلغاءات الحركات.
- إنشاء مسودة تسوية، حساب التوزيعات، واعتمادها للمالك.
- صرف أرباح المستثمرين بعد اعتماد التسوية من خلال إجراء محاسبي آمن، مع التحقق من الرصيد والمتبقي ومنع تكرار الطلب.
- عكس صرف المستثمر بإجراء مستقل موثق، مع قيد عكسي وسجل تدقيق وإعادة المبلغ إلى المتبقي المستحق.
- إقفال المشروع للمالك فقط بعد اعتماد التسوية النهائية والتحقق من الاتفاقيات والحركات ورؤوس الأموال والخسائر ورصيد خزينة المشروع.
- عند الإقفال، إثبات استحقاق المالك المتراكم كالتزام دفتري، وصرفه لاحقًا من حساب خزينة/بنك بقيد متوازن، مع منع الصرف الزائد أو من حساب تجريبي، ودعم عكس الصرف.
- شاشة قيود يومية للعرض والمراجعة.
- تقارير نتائج المشروعات وميزان مراجعة تراكمي من قيود اليومية المرحلة.

## ضوابط التسويات

اعتماد التسوية يسجل الخسائر الجديدة واسترداد الخسائر السابقة ويربط الاستردادات بالخسائر الأصلية. اعتماد التسوية لا يعني صرف أموال.

حصة المالك/الوالد تُحسب من ربح المستثمر الشخصي بعد استرداد خسائره وفق الاتفاقية، وتظل استحقاقًا متراكمًا غير مصروف خلال التسويات الدورية. عند إقفال المشروع، يُثبت كامل الاستحقاق المتراكم كالتزام على المشروع بقيد يومية متوازن، ثم يمكن صرفه لاحقًا من شاشة المشروعات للمالك فقط. اعتماد التسوية يثبت صافي أرباح المستثمرين كالتزام دفتري بقيد يومية متوازن. صرف أرباح المستثمرين متاح من شاشة تفاصيل التسوية المعتمدة؛ يتم تخفيض الالتزام وتسجيل الحركة والقيد تلقائيًا عبر `record_investor_settlement_payment`، ولا يجوز الإدخال المباشر في `settlement_payments`. عكس الصرف يتم عبر `reverse_investor_settlement_payment` ويعيد الالتزام ورصيد الخزينة. صرف مستحق الوالد بعد الإقفال يتم عبر `record_project_owner_closure_payment`، وعكسه عبر `reverse_project_owner_closure_payment`.

## قاعدة البيانات والترحيلات
فحص الجاهزية التشخيصي للقراءة فقط موجود في `supabase/diagnostics/production_readiness.sql`؛ يعرض سلامة القيود، RLS، إعدادات SECURITY DEFINER، وسجلات الاختبار والحسابات التشغيلية دون تعديل أي بيانات.
وفحص سلامة التسويات والمدفوعات والعكس والإقفال موجود في `supabase/diagnostics/settlement_audit.sql`؛ يتحقق من ربط المدفوعات بالقيود المرحلة والحركات، وعدم تجاوز الاستحقاقات، ووجود قيود العكس وإثبات التزام المالك. كلا الملفين للقراءة فقط.

ملفات `supabase/migrations` توثق التغييرات الإضافية التي طُبقت على قاعدة البيانات الحالية. قاعدة البيانات الأساسية كانت موجودة قبل إضافة هذه الملفات، كما أن سجل الترحيلات بين Development وProduction غير متطابق؛ لذلك لا تشغّل `supabase db push` أو إعادة تشغيل جماعية للترحيلات على أي من المشروعين الحاليين. استخدم ترحيلات forward-only بعد مراجعة ومقارنة المخطط، واحتفظ بنسخة schema baseline قبل إنشاء بيئة جديدة.

بعد كل ترحيل:
- راجع RLS وامتيازات الجداول والدوال.
- نفّذ Supabase security/performance advisors.
- اختبر من حساب owner وحساب operator، وليس من SQL Editor فقط.

## ملاحظات قبل التشغيل المالي الفعلي

عند اعتماد التسوية، تُثبت أرباح المستثمرين المستحقة كالتزام دائن على المشروع مقابل تخفيض حساب توزيعات الأرباح. عند الصرف، يُخفض الالتزام ويُخفض رصيد الخزينة/البنك، وعند العكس يُعاد الالتزام ورصيد الخزينة بقيد عكسي. أما حصة المالك المتراكمة فيتم إثباتها كالتزام دفتري عند إقفال المشروع، ويُخفض الالتزام عند الصرف، ويُعاد عند عكسه.

قاعدة Production الحالية لا تحتوي حاليًا على سجلات مالية أو مشروعات تشغيلية؛ حسابات ومشروعات وحركات الاختبار القديمة غير موجودة في Production. ابدأ إدخال بيانات الشركتين من الصفر بعد استكمال بوابات الإطلاق، ولا تنقل بيانات Development إلى Production دون مراجعة.

حماية كلمات المرور المسرّبة في Supabase Auth ما زالت تحتاج التفعيل من إعدادات Authentication في لوحة Supabase.

لا تُدخل مبالغ افتتاحية للحسابات باعتبارها قيدًا محاسبيًا متوازنًا ما لم تُسجّل مقابلها حركة افتتاحية صحيحة. واحتفظ بنسخة احتياطية قبل أي تعديل على البيانات المالية.

## الأدوار

- `owner` / `organization_owner`: مالك المؤسسة؛ يملك الإعدادات والاعتمادات الحساسة.
- `operator`: تشغيل النظام وتسجيل الحركات اليومية، دون صلاحيات إدارة الحسابات أو اعتماد التسويات النهائية.
- `accountant`: إدارة الحسابات والعمليات المحاسبية وإعداد التسويات وفق الصلاحيات المحددة.
- `viewer`: عرض التقارير والسجلات دون تنفيذ عمليات كتابة.

## حالة الجاهزية

راجع [تقرير حالة الإنتاج والاختبارات وبوابات تشغيل الشركتين](docs/MIZAN_DOC_PRODUCTION_ROLLOUT_STATUS_2026-12-01.md) لمعرفة ما تم التحقق منه وما يتطلب إعدادًا يدويًا قبل إدخال بيانات حقيقية.

## النشر

الـ GitHub Actions يشغّل `npm run build` عند تحديث `main`. إذا كان Cloudflare Pages مربوطًا بالمستودع، راجع سجل Deployments في Cloudflare للتأكد من اكتمال النشر الفعلي بعد نجاح البناء.

## Pilot launch state — 2026-12-01

- Live domain: https://mizandoc.site and https://www.mizandoc.site.
- Production has one Mizan Doc organization, two active members, and a 14-day trial limited to 2 users and 3 projects.
- The 41 tenant-scoped public tables have RLS enabled. Rollback-only tests passed for onboarding and two-organization read/write isolation, owner/operator/viewer permissions, idempotent financial posting, and the real-estate reservation/sale/installment/refund/cancellation lifecycle.
- The existing financial and real-estate tables are currently empty; do not assume any demo balances or transactions exist.
- Paid plans remain inactive; Paymob checkout is not enabled or verified.
- Do not onboard the two pilot companies until Auth redirects/email delivery, leaked-password protection, and authenticated browser E2E gates in the rollout status are completed.
