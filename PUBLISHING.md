# دليل النشر: GitHub و Google Play

رقم الحزمة: **`com.blackringsecurity.nabby`** (ما يتغير بعد أول رفع على جوجل بلاي).

## 1. رفع المشروع على GitHub (مرة وحدة)

```bash
cd nabby
gh repo create Black-Ring-Security/nabby --public --source . --push \
  --description "Free, open source SSH and SFTP client for Android by Black Ring Security" \
  --homepage "https://black-ring-security.github.io/nabby/"
bash tool/setup_github_secrets.sh Black-Ring-Security/nabby   # يرفع مفتاح التوقيع كأسرار مشفرة
```

بعدها من صفحة المستودع:
- **Settings → Pages → Build and deployment → Deploy from a branch → `main` / `/docs` → Save**
  - الموقع يصير: https://black-ring-security.github.io/nabby/
  - سياسة الخصوصية: https://black-ring-security.github.io/nabby/privacy.html  ← هذا الرابط تحطه في جوجل بلاي
- **Settings → Security → Private vulnerability reporting → Enable** (عشان رابط SECURITY.md يشتغل)
- **About (الترس جنب الوصف) → Topics**: `ssh` `sftp` `terminal` `android` `flutter`

## 2. البناء

### نسخة اختبار محلية

عند غياب ملف التوقيع `android/key.properties`، يمكنك إنشاء نسخة منفصلة باسم **Nabby Preview** بمفتاح الاختبار. رقم حزمتها `com.blackringsecurity.nabby.preview`، لذا يمكنك تثبيتها بجانب نسخة المتجر ببيانات منفصلة. لا ترفع هذه النسخة إلى المتجر.

```bash
ORG_GRADLE_PROJECT_allowDebugSigning=true flutter build apk --release
```

تتطلب نسخة التوزيع ملف `android/key.properties` الذي يحتوي على القيم `storeFile` و`storePassword` و`keyAlias` و`keyPassword`. مسار ملف المفتاح النسبي يبدأ من `android/app/`.

### من Android Studio
1. ثبّت إضافتي **Flutter** و **Dart**: Settings → Plugins.
2. افتح مجلد `nabby` كله (مو `android` بس).
3. **Build → Flutter → Build App Bundle**.
4. الملف: `build/app/outputs/bundle/release/app-release.aab`

### من الطرفية
```bash
flutter build appbundle --release
```

### أو من GitHub تلقائياً
```bash
VERSION=$(sed -nE 's/^version: *([^+]+)[+].*/\1/p' pubspec.yaml)
test -n "$VERSION" && git tag "v$VERSION" && git push origin "v$VERSION"
```
GitHub Actions يبني APK و AAB موقّعين وينشرهم في صفحة **Releases**.  
إذا كانت متغيرات WIF (`PLAY_WORKLOAD_IDENTITY_PROVIDER` + `PLAY_SERVICE_ACCOUNT`) مضبوطة، يرفع الـ AAB إلى Google Play على مسار **internal** بحالة **completed** افتراضياً (يصل للمجربين الداخليين مباشرة). يمكن تغيير المسار/الحالة عبر `PLAY_TRACK` / `PLAY_STATUS`.

التوقيع يقرأ من `android/key.properties` و `android/app/nabby-release.jks`.
**خذ نسخة احتياطية منهم في مكان آمن ولا ترفعهم على GitHub.** (مستثنين في `.gitignore`.)

### رفع تلقائي إلى Google Play (مرة وحدة)

كثير من المؤسسات تمنع إنشاء مفاتيح JSON (`iam.disableServiceAccountKeyCreation`).  
**الطريقة الموصى بها: Workload Identity Federation — بدون أي ملف مفتاح، وبدون تسريب.**

#### أ) Service account (بدون Keys)
1. [Google Cloud](https://console.cloud.google.com/) → **IAM → Service accounts → Create**  
   اسم مثلاً: `nabby-play-upload` — **لا تنشئ Key**.
2. فعّل: [Google Play Android Developer API](https://console.cloud.google.com/apis/library/androidpublisher.googleapis.com).
3. [Play Console](https://play.google.com/console) → **Users and permissions → Invite**  
   إيميل الـ service account (`…@….iam.gserviceaccount.com`)  
   صلاحيات: View app information + Release to production/testing.

#### ب) ربط GitHub بـ GCP (Workload Identity) — مرة وحدة من Cloud Shell
استبدل القيم ثم نفّذ:

```bash
PROJECT_ID="$(gcloud config get-value project)"
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
REPO="Black-Ring-Security/nabby"
SA_EMAIL="nabby-play-upload@${PROJECT_ID}.iam.gserviceaccount.com"   # عدّل الاسم إن لزم
POOL="github-pool"
PROVIDER="github-provider"

gcloud iam workload-identity-pools create "$POOL" \
  --location="global" --display-name="GitHub Actions"

gcloud iam workload-identity-pools providers create-oidc "$PROVIDER" \
  --location="global" --workload-identity-pool="$POOL" \
  --display-name="GitHub" \
  --issuer-uri="https://token.actions.githubusercontent.com" \
  --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.ref=assertion.ref" \
  --attribute-condition="assertion.repository=='${REPO}'"

gcloud iam service-accounts add-iam-policy-binding "$SA_EMAIL" \
  --role="roles/iam.workloadIdentityUser" \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL}/attribute.repository/${REPO}"

echo "PLAY_WORKLOAD_IDENTITY_PROVIDER=projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL}/providers/${PROVIDER}"
echo "PLAY_SERVICE_ACCOUNT=${SA_EMAIL}"
```

#### ج) Variables في GitHub (مو Secrets فيها مفاتيح)
**Repo → Settings → Secrets and variables → Actions → Variables:**

| Variable | القيمة |
|---|---|
| `PLAY_WORKLOAD_IDENTITY_PROVIDER` | السطر اللي طبعه الأمر أعلاه `projects/…/providers/…` |
| `PLAY_SERVICE_ACCOUNT` | إيميل الـ service account |
| `PLAY_TRACK` (اختياري) | `production` / `internal` / … |
| `PLAY_STATUS` (اختياري) | `completed` (افتراضي) أو `draft` |

**لا تلصق مفاتيح في الشات.** الـ Variables هذي معرفات عامة للمشروع، مو مفاتيح سرية.

راجع المسار والحالة قبل دفع أي وسم إصدار. للإبقاء على الإصدار كمسوّدة إلى حين المراجعة، اضبط `PLAY_STATUS` على `draft` قبل دفع الوسم.

#### بديل (إذا المؤسسة سمحت بمفاتيح JSON)
`bash tool/setup_play_secret.sh …` وسر `PLAY_SERVICE_ACCOUNT_JSON` — غير مفضّل إذا السياسة تمنع المفاتيح.

## 3. إنشاء التطبيق في Play Console
1. https://play.google.com/console ثم **Create app**.
2. الاسم `Nabby - SSH & SFTP Client`، النوع App، مجاني.
3. خلّي **Play App Signing** مفعّل. ملف `nabby-release.jks` يصير **upload key**.

## 4. البيانات المطلوبة
| القسم | الإجابة |
|---|---|
| Privacy policy | `https://black-ring-security.github.io/nabby/privacy.html` |
| Data safety | راجع سلوك الإصدار الفعلي وسياسة الخصوصية وأجب عن أسئلة النموذج في Play Console |
| Ads | No ads |
| Content rating | جاوب الاستبيان (أداة، بدون محتوى حساس) |
| Target audience | 18+ |
| Category | Tools |
| App access | All functionality available without special access (ما فيه تسجيل دخول) |
| **Foreground service** | النوع: **Special use**. الوصف: "Keeps interactive SSH terminal sessions connected while the app is in the background, started only when the user opens a session". لازم فيديو قصير: تفتح جلسة، تطلع من التطبيق، الإشعار يظهر والجلسة تبقى شغالة |

## 5. ملفات المتجر (`fastlane/metadata/android/`)
| الملف | المكان في Play Console |
|---|---|
| `en-US/title.txt` و `ar/title.txt` | App name |
| `*/short_description.txt` | Short description |
| `*/full_description.txt` | Full description |
| `en-US/images/icon.png` | App icon 512×512 |
| `en-US/images/featureGraphic.png` | Feature graphic 1024×500 |
| `en-US/images/phoneScreenshots/` و `ar/images/phoneScreenshots/` | لقطات الشاشة (2-8، مقاس 1080×2160) |
| `*/changelogs/<versionCode>.txt` | Release notes (CI copies these into Play `whatsnew-en-US` / `whatsnew-ar` automatically) |

أضف العربية من **Store presence → Main store listing → Manage translations → Arabic**.

## 6. الاختبار قبل النشر
**حساب المطور الشخصي الجديد:** جوجل تشترط **اختبار مغلق مع 12 مختبر لمدة 14 يوم** قبل النشر للعامة.
1. Testing → Closed testing → أنشئ track، ارفع الـ AAB، أضف إيميلات المختبرين.
2. بعد 14 يوم: Production → Apply for production.
(حساب منظمة ما عليه هذا الشرط.)

## 7. التحديثات
1. عدّل الكود.
2. ارفع النسخة في `pubspec.yaml`: `version: 1.0.1+2`. **الرقم بعد `+` لازم يزيد كل مرة.**
3. اكتب ملاحظات التحديث في `fastlane/metadata/android/en-US/changelogs/2.txt` (و `ar`) و `CHANGELOG.md`.
4. تأكّد من تطابق وسم الإصدار مع رقم النسخة قبل إرساله كما في قسم البناء.
5. ينشر سير العمل **GitHub Release** تلقائيًا. عند تفعيل WIF أو سر `PLAY_SERVICE_ACCOUNT_JSON`، يُرفع ملف AAB إلى المسار والحالة المحدّدين أعلاه.
   بدون السر: حمّل الـ AAB من Releases وارفعه يدوياً: Play Console → Production → Create new release.

بعد مراجعة جوجل:
- جوجل بلاي **يحدّث التطبيق تلقائياً** للمستخدمين.
- داخل التطبيق يطلع **"Update downloaded → RESTART"** أول ما يفتحه المستخدم.
- في الإعدادات زر **Check for updates**.
- اللي ثبتوا الـ APK من GitHub يحدّثون يدوياً من صفحة Releases.

**كل تحديث لازم يكون موقّع بنفس `nabby-release.jks`.**
