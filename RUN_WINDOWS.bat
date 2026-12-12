@echo off
title Halaqat Real App
where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter is not available in PATH.
  pause
  exit /b 1
)
if not exist .env (
  copy .env.example .env
  echo Created .env. Fill SUPABASE_URL and SUPABASE_ANON_KEY then run again.
  pause
  exit /b 0
)
flutter create . --platforms=android,web,windows --project-name halaqat_real_app
flutter pub get
flutter run
