# SHARM CRUISE — Geospatial Transfer Dispatch

## Status
Database foundation is applied in Supabase and versioned in this branch. The dispatcher UI, hotel geocoding review, route-provider integration and scenario tests remain follow-up implementation work. Existing booking/transfer rows were not rewritten.

## Existing data model reused
- `hotels`: hotel name, area and pickup notes; now has nullable latitude/longitude, geocoding status/source and verification timestamp.
- `vehicles`: existing fleet records remain user-managed and can be added/activated at any time; optional driver details and notes were added.
- `transfers`: booking-to-vehicle assignment remains the operational record; route plan and stop-sequence fields were added.
- `dispatch_route_plans`: stores a versioned route proposal/snapshot per trip, vehicle and leg, including ordered stops, geometry, distance, ETA, passenger/capacity snapshot and warnings.

## Dispatch rules
1. Only active vehicles are candidates. Never assume a fixed fleet or create vehicle records automatically.
2. Passenger count on a vehicle must not exceed its current operating capacity. Missing capacity is a blocking review item, not an assumed value.
3. Cluster pickups by verified road proximity and compatible pickup-time windows, not by area label alone.
4. Prefer continuous road direction and low backtracking. Detect route reversals/U-turn risk from road-network legs; do not use straight-line distance as an ETA.
5. Keep each booking's pickup time and passenger mix. Do not merge or alter bookings to make a route fit.
6. Produce a suggested plan first. A manager/operations user reviews and approves before assignments are treated as final.
7. Preserve manual edits and record route provider, algorithm version, warnings and the approved route snapshot.

## Mapping and provider plan
- Map display can use OpenStreetMap tiles and Leaflet for the first no-billing prototype.
- Road routing can use a replaceable provider adapter. Google Maps Routes API can be enabled later with a server-side API key and budget controls; no Google key, paid service or billing change is created by this migration.
- Google Earth is useful for visual inspection/KML export, but road-distance and ETA calculations must come from a road-routing engine.
- Hotel coordinates must be geocoded as candidates and manually verified before they affect automatic dispatch. Name-only matches must never be silently accepted.

## Required next steps
1. Import the supplied hotel list through a reviewed name/area matching pass; preserve source names and aliases.
2. Geocode each hotel and review duplicates/ambiguous names; record verified coordinates.
3. Build dispatch screen with map, active fleet, seats remaining, pickup windows and route warnings.
4. Implement clustering and route ordering against road-network distances; allow manual vehicle and stop reassignment.
5. Test capacity edge cases, same-area road separation, time-window conflicts, U-turn/backtracking, missing coordinates and vehicle deactivation.


## المرحلة التالية: معاينة مسار الطرق

- أضيفت شاشة اختيار رحلة وحجوزات مؤكدة، مع اختيار سيارة نشطة من الأسطول.
- يتم رفض المعاينة إذا كانت سعة السيارة غير مسجلة أو كان عدد الركاب أكبر من السعة.
- يتم تجميع الحجوزات في محطات حسب الفندق، ولا يسمح بحساب المسار إذا كان أحد الفنادق بلا إحداثيات موثقة.
- تستخدم المعاينة خدمة OSRM العامة `/trip/v1/driving` لترتيب المحطات على شبكة الطرق وإرجاع هندسة الطريق والمسافة وزمن القيادة التقديري.
- المسار المعروض اقتراح غير معتمد ولا يُحفظ ولا يغيّر سجلات `transfers` في هذه المرحلة. خدمة OSRM العامة تجريبية وليست ضمان تشغيل إنتاجي.
- لم تُختبر نتيجة طريق حقيقية بعد؛ قاعدة البيانات وقت التنفيذ بها 14 فندقًا بلا إحداثيات و0 سيارات. يلزم إدخال مواقع مؤكدة وسيارات فعلية قبل اختبار سيناريو حي.
- لا يتم افتراض نقطة الميناء أو إضافة محطة انطلاق غير موثقة، لذلك معاينة المسار الحالية تربط محطات الفنادق المختارة فقط.


## حفظ المقترح وربطه بسجلات الترانسفير

- أضيفت دالة قاعدة بيانات ذرّية `create_dispatch_route_suggestion` بصلاحية المدير والتشغيل فقط.
- تعيد الدالة التحقق من الرحلة والحجوزات المؤكدة والفنادق ذات الإحداثيات المعتمدة والسيارة النشطة وسعتها وعدد الركاب قبل أي كتابة.
- تحفظ سجل `dispatch_route_plans` بحالة `suggested` ومصدر `osrm`، ثم تنشئ/تحدّث سجلات `transfers` المرتبطة بالحجوزات المختارة وترتبها حسب ترتيب محطات الطريق.
- أي ترانسفير قائم بحالة بدأت التنفيذ أو اكتمل يمنع استبداله. الحفظ لا يعتمد الخطة ولا يحولها إلى نشطة.
- تعرض شاشة الترانسفير آخر 25 مقترحًا محفوظًا مع الرحلة والسيارة والسعة والمسافة والزمن والحالة.
- تم التحقق من وجود الدالة في قاعدة البيانات ومنح authenticated صلاحية التنفيذ، ومن صحة ترتيب المحطات وتسلسلها.
- لم يتم تنفيذ حفظ على بيانات تشغيل فعلية أثناء الاختبار؛ لا توجد حاليًا فنادق ذات إحداثيات معتمدة، لذلك لا يمكن تنفيذ سيناريو طريق حي حتى تدخل مواقع مؤكدة.


## توزيع متعدد السيارات

- أضيفت واجهة لاختيار أكثر من سيارة نشطة وتحديد الحجوزات المراد توزيعها.
- يوزع النظام مجموعات الفنادق أولًا مع مراعاة سعة كل سيارة والقرب الجغرافي التقريبي بين الفنادق، ثم يستخدم OSRM لترتيب محطات كل سيارة على شبكة الطرق.
- تظهر معاينة مستقلة لكل سيارة: الركاب/السعة، المسافة، الزمن التقديري، وترتيب الفنادق.
- الحفظ يتم عبر RPC واحدة ذرّية `create_multi_vehicle_dispatch_suggestions`: كل الخطط وسجلات الترانسفير تحفظ معًا أو تتراجع كلها عند فشل أي تحقق.
- يمنع RPC تكرار الحجز بين السيارات، أو استخدام سيارة غير نشطة/بسعة غير مسجلة، أو تجاوز السعة، أو استبدال ترانسفير بدأ تنفيذه.
- يحتفظ كل مسار بحالة `suggested` فقط؛ لا يوجد اعتماد تلقائي أو إرسال للسائق.
- هذا توزيع جغرافي تقريبي أولي وليس solver متكاملًا لتقليل زمن الأسطول؛ كما أن نقطة الميناء غير متاحة بعد، لذلك لا يمكن حساب رحلة كاملة من الميناء إلى الفنادق.


## نقطة التجمع الثابتة ومسارا الذهاب والعودة

- نقطة التشغيل الثابتة هي **وطنية مارينا – شرم الشيخ (Watanya Marina)**، ويُستخدم مرجع الموقع المنشور V72C+XM5، Sharm El Sheikh 2, South Sinai.
- لا توجد نقطة بداية ثابتة أو معروفة للعربية، ولا تُضاف نقطة انطلاق افتراضية.
- لكل سيارة خطان منفصلان:
  1. **ذهاب التجميع:** أول فندق حسب Pickup Time ثم الفنادق التالية بالترتيب التشغيلي ثم وطنية مارينا كآخر نقطة لتسليم الركاب للمركب.
  2. **العودة بعد الرحلة:** الانطلاق من وطنية مارينا ثم توصيل نفس ركاب السيارة إلى فنادقهم.
- تعرض الواجهة الخط المتصل للذهاب والخط المتقطع للعودة، مع مسافة وزمن تقديري مستقل لكل خط.
- تُطلب إحداثيات المارينا من خدمة Photon وقت المعاينة، ولا تُستخدم إحداثيات افتراضية إذا لم يتم العثور على نتيجة تطابق وطنية/Watanya في شرم الشيخ.
- تحفظ RPC خطط الذهاب والعودة؛ خطة الذهاب تربط سجلات transfers، وخطة العودة تسجل كـ leg='return'. **تنبيه:** تنفيذ RPC الحالي ليس ذريًا بالكامل؛ يحفظ الذهاب أولًا ثم العودة، ولذلك يجب إصلاحه قبل وصف العملية بأنها معاملة واحدة مضمونة التراجع.
- ترتيب العودة الحالي يعكس ترتيب محطات التجميع كبداية عملية، ويظل اقتراحًا قابلًا للمراجعة حسب أوقات انتهاء الرحلة وطلبات النزول الفعلية.
- موعد تحرك عربيات العودة من وطنية مارينا ثابت عند **21:00 (9:00 مساءً)**. تم إضافة `scheduled_departure_time` إلى `dispatch_route_plans` وتسجيل `21:00` في خطط العودة، مع إظهار الموعد في معاينة التشغيل. لم يتم افتراض موعد وصول العربيات إلى المارينا قبل التحرك.
