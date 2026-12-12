# Halaqat | حلقات

Halaqat is an Arabic-first Flutter app for managing Quran study circles. It connects mosque supervisors, teachers, and students through role-based workflows backed by Supabase.

## Features

| Role | What they can do |
| --- | --- |
| Supervisor | Manage terms, circles, enrollment requests, and mosque scoring settings. Review term and circle rankings, student performance, and session history. |
| Teacher | Review assigned circles, track attendance and memorization, record session scores, and make audited point adjustments for eligible students in active circles. |
| Student | Review attendance, memorization, assignments, points, mosque rank, and manual adjustment history. |

The app uses right-to-left layouts and Material 3. This checkout includes Android and Windows targets.

## Architecture

- `lib/features/` contains role-specific screens, controllers, and shared UI.
- `lib/models/` contains typed records and reports.
- `lib/services/` contains Supabase data access and response mapping.
- `supabase/migrations/` contains incremental application migrations. `supabase/tests/` contains PostgreSQL fixtures for report and authorization checks.

Supabase provides Auth, PostgreSQL, row-level security, and Storage. Reports use stored session scores. Manual point adjustments are kept in a separate audit ledger.

## Local setup

Install Flutter 3.47.0 and run `flutter doctor`. For Android, install the Android SDK and use a JDK supported by the project’s Android Gradle Plugin. The CI workflow uses Java 17.

Copy `.env.example` to `.env` and fill in the client settings. PowerShell users can run `Copy-Item .env.example .env`.

| Variable | Value |
| --- | --- |
| `SUPABASE_URL` | HTTPS URL of the Supabase project. |
| `SUPABASE_ANON_KEY` | Supabase publishable key or legacy public `anon` key. |

The configuration is bundled in the client and should contain only public settings. Keep database passwords, Supabase secret and service-role keys, and Android signing credentials outside client assets and Git.

```sh
flutter pub get
flutter run
```

### Supabase setup

The checked-in migrations extend an **existing Halaqat database**. The baseline schema, Auth hooks, Storage setup, enrollment functions, and original RLS policies are required before these migrations can run. This repository does not include that baseline. For a new environment, obtain the approved baseline from the project maintainer.

Review and apply these files in order in the intended environment:

1. [Supervisor student reports](supabase/migrations/202612120001_supervisor_student_report.sql)
2. [Teacher circle reports](supabase/migrations/202612130001_teacher_circle_report.sql)
3. [Manual point adjustments and adjusted rankings](supabase/migrations/202612130002_student_point_adjustments.sql)

The app uses username-based sign-in through Supabase Auth. Provision the initial supervisor through your existing Halaqat administration process, then use invitation links and approval to enroll teachers and students.

## Verification

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --release
```

The feature tests use local fixtures rather than a live Supabase project. Run the SQL fixtures against disposable, empty PostgreSQL databases with `psql -f supabase/tests/supervisor_student_report.sql` and `psql -f supabase/tests/student_point_adjustments.sql`. The point-adjustment fixture initializes its database, so use a separate database for that file.

## Signed Android builds

The current release is **1.0.0**, with Android version code **4**. Android uses the existing package ID to preserve installation identity. For future updates, reuse the release signing key and increment the version code.

Set `HALAQAT_KEYSTORE_PATH`, `HALAQAT_KEYSTORE_PASSWORD`, `HALAQAT_KEY_ALIAS`, and `HALAQAT_KEY_PASSWORD` through your local secret manager before building. Run `apksigner verify --verbose --print-certs build/app/outputs/flutter-apk/app-release.apk` to verify the result. Builds without signing credentials are unsigned verification artifacts.

GitHub Actions runs formatting, analysis, tests, and an Android release build. To request a signed build from `main`, configure the `android-release` environment and run **Flutter Android** with **sign_release** enabled.

- Environment variables for Actions: `SUPABASE_URL` and `SUPABASE_ANON_KEY`
- Environment secrets for Actions: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, and `ANDROID_KEY_PASSWORD`

Store the keystore and recovery credentials in backed-up, access-controlled storage. Android updates require the same signing identity.
