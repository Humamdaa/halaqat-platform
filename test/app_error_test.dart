import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:halaqat_real_app/core/errors/app_error.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('maps invalid credentials to the Arabic sign-in message', () {
    final error = AppError.from(
      const AuthException('server detail', code: 'invalid_credentials'),
    );
    expect(error.message, 'اسم المستخدم أو كلمة المرور غير صحيحة');
  });

  test('distinguishes transport failures and timeouts', () {
    expect(AppError.from(const SocketException('host')), AppError.network);
    expect(AppError.from(AuthRetryableFetchException()), AppError.network);
    expect(AppError.from(TimeoutException('host')), AppError.timeout);
    expect(
      AppError.from(AuthRetryableFetchException(statusCode: '504')),
      AppError.timeout,
    );
    expect(
      AppError.from(AuthRetryableFetchException(statusCode: '500')),
      AppError.unexpected,
    );
  });

  test('distinguishes expired sessions from insufficient permission', () {
    expect(
      AppError.from(AuthSessionMissingException()),
      AppError.sessionExpired,
    );
    expect(
      AppError.from(const PostgrestException(message: 'jwt', code: 'PGRST301')),
      AppError.sessionExpired,
    );
    expect(
      AppError.from(const PostgrestException(message: 'role', code: '42501')),
      AppError.permission,
    );
  });

  test('guard exposes only a safe failure and preserves successful results',
      () async {
    expect(await AppError.guard(() async => 42), 42);
    await expectLater(
      AppError.guard<void>(() async => throw StateError('sensitive details')),
      throwsA(AppError.unexpected),
    );
  });
}
