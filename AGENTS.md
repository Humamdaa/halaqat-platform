# Halaqat — Repository Instructions

## Project and scope
- Halaqat is an Arabic-first Flutter application for Quran circles, using Supabase Auth, PostgreSQL, RLS, and Storage.
- The application roles are `supervisor`, `teacher`, and `student`. The supervisor is the mosque administrator; do not introduce a new `admin` role or change authentication to implement UI features.
- Treat the current repository, its migrations and existing contracts as the source of truth. Inspect them before editing; older examples and file names may differ from the current implementation.
- Make focused changes that satisfy the requested feature. Do not rewrite unrelated screens, routing, authentication, teacher/student flows, or the database. Preserve existing behavior and unrelated user changes. Do not commit, push, deploy, reset or seed a remote database unless explicitly requested.

## Architecture and code quality
- Prefer a lightweight feature-oriented architecture: `UI → Controller → Service → Supabase`, with typed models. Follow existing project conventions rather than introducing a new state management framework.
- Put shared domain models in `lib/models/`, data access in `lib/services/`, and feature screens, controllers and widgets in `lib/features/<role>/`. Feature-only presentation models may remain local to the feature. Reuse models and services when their contracts fit; avoid duplicate types.
- Keep queries and data mapping out of widgets. Widgets should render state, manage ephemeral UI input and delegate business logic. Controllers own loading, filters, selected IDs, pagination, refresh and errors. Services own queries/RPCs and mapping at the data boundary.
- Use dependency injection where useful for testing. Keep files and functions cohesive; extract widgets when genuinely reusable or when a screen becomes hard to read. Avoid unnecessary repositories, use cases, interfaces, barrel files, global singletons beyond existing conventions, and giant files.
- Follow Dart null safety, meaningful names, `const` where appropriate, immutable read models and proper lifecycle management (`dispose`, mounted checks, no notifying disposed controllers). Never start network requests on every build. Prevent stale asynchronous responses from replacing new filter results.
- Reuse existing dependencies and formatters. Do not introduce new packages without a clear need. Do not hide analyzer errors, broad-catch silently, or leave placeholders, TODO-only implementations or fabricated UI data.

## Data, correctness and authorization
- The app is multi-tenant: scope data to the authenticated membership's `mosque_id`. Respect the hierarchy Mosque → Term → Circle → Student Enrollment → Student and Session → Student Session Record. Use IDs, not names, for joins, filtering and navigation.
- Preserve RLS and role boundaries. Never expose a service-role/secret key in Flutter, disable RLS, or widen access to other mosques or roles. Do not rely on client-side filters as an authorization boundary.
- Reuse the existing authorized data access contracts where sufficient. If a necessary read contract is absent, add a narrowly scoped, reviewed, versioned SQL migration, with explicit membership/role checks and least privilege; do not execute it against a hosted database automatically. Explain why it is required. Avoid privileged functions unless genuinely needed; if used, secure execution privileges, fixed search path, schema-qualified objects and authorization checks.
- Points are stored historical snapshots in `student_session_records`. Preserve the existing scoring rules and numeric precision. The established total is attendance + memorization + dua + participation + clothing + bonus − deduction. Attendance points may be negative; manual deductions are subtracted once. Never recalculate historical records from current mosque settings or clamp negative totals without an explicit business requirement.
- Preserve attendance statuses (`present`, `absent`, `late`, `excused`, and null/unrecorded where supported). Missing records are not automatically absences. Distinguish zero, missing, loading and error states. Verify the actual schema and constraints before assuming a field exists.
- Avoid N+1 reads, unbounded history loading, duplicate rows from joins and unnecessary data retrieval. Select necessary columns; use batched reads, server-side aggregation or pagination when appropriate.
- Do not expose private student contact information, credentials, or raw database errors in logs/UI unnecessarily. Keep sensitive data out of fixtures and repository files.

## UI/UX and Arabic localization
- Preserve the existing Material 3 theme and Halaqat visual identity. Use the existing color scheme, typography and components; avoid global theme changes for a local feature.
- Arabic is the primary language. Support RTL consistently, use directional layout properties, and handle Arabic names, mixed Arabic/Latin text and numbers gracefully. Use natural Arabic labels and existing locale-aware formatting where possible.
- Design responsive layouts for mobile, tablet and desktop/web using available width, not device assumptions. Avoid overflow, clipped text, excessive horizontal scrolling and nested unbounded scroll views. Keep interactions discoverable and layouts accessible with readable contrast, touch targets, focus and keyboard navigation.
- Use a clear visual hierarchy, restrained cards, consistent spacing, meaningful icons, concise labels and progressive disclosure. Color is supplementary, not the only signal. Avoid decorative charts, unnecessary gradients, and visual clutter.
- Every data-driven screen must support loading, empty, error/retry and populated states. Refresh should keep meaningful selection and should not discard visible data unnecessarily. Preserve existing navigation and back behavior.

## Verification and delivery
- Before editing: inspect `git status`, relevant screens, routes, models, controllers, services, dependencies, migrations, and existing tests. Preserve unrelated modifications.
- Implement the requested feature end-to-end; do not stop after a plan or visual mockup. Do not claim completion for untested or missing behavior.
- Format changed Dart files, run `flutter analyze`, and run relevant `flutter test` tests. When practical, validate a web build and mobile/desktop layouts. Add focused tests for nontrivial business logic and UI states using the existing test stack. Do not use production credentials or modify hosted data in tests.
- Report changed files, behavior, checks actually run and their results, remaining blockers, any migration/manual steps, and assumptions that matter. Distinguish pre-existing failures from regressions.
