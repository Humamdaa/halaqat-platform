import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

enum AppError implements Exception {
  invalidCredentials('اسم المستخدم أو كلمة المرور غير صحيحة'),
  network('تعذر الاتصال بالخادم. تحقق من اتصال الإنترنت ثم حاول مرة أخرى.'),
  timeout('انتهت مهلة الاتصال. حاول مرة أخرى.'),
  sessionExpired('انتهت صلاحية الجلسة. سجّل الدخول مرة أخرى.'),
  permission('ليس لديك صلاحية لتنفيذ هذه العملية.'),
  duplicate('هذه البيانات موجودة مسبقاً.'),
  accountExists('يوجد حساب بهذا الاسم بالفعل.'),
  weakPassword('كلمة المرور ضعيفة. اختر كلمة مرور أقوى.'),
  rateLimited('محاولات كثيرة. انتظر قليلاً ثم حاول مرة أخرى.'),
  invalidInvite('رابط الانضمام غير صالح أو تم إيقافه.'),
  inviteRoleMismatch('نوع التسجيل لا يطابق رابط الدعوة.'),
  registrationFailed('تعذر إنشاء الحساب. حاول مرة أخرى.'),
  joinLinkFailed('تعذر إنشاء رابط الانضمام. حاول مرة أخرى.'),
  noActiveTerm('لا توجد دورة حالية. أنشئ أو فعّل دورة أولاً.'),
  unexpected('حدث خطأ غير متوقع. حاول مرة أخرى.');

  const AppError(this.message);

  final String message;

  static AppError from(Object? error) {
    if (error is AppError) return error;
    if (error is TimeoutException) return timeout;
    if (error is SocketException) return network;
    if (error is AuthSessionMissingException) return sessionExpired;
    if (error is AuthUnknownException) return from(error.originalError);

    final code = switch (error) {
      AuthException() => error.code,
      PostgrestException() => error.code,
      StorageException() => error.statusCode,
      _ => null,
    };
    final known = switch (code) {
      'invalid_credentials' => invalidCredentials,
      'session_expired' ||
      'session_not_found' ||
      'refresh_token_not_found' ||
      'refresh_token_already_used' ||
      'invalid_jwt' ||
      'bad_jwt' ||
      'PGRST301' ||
      'PGRST303' ||
      '401' =>
        sessionExpired,
      '408' || '504' || 'request_timeout' || '57014' || 'PGRST003' => timeout,
      '42501' || '403' => permission,
      '23505' => duplicate,
      'user_already_exists' || 'email_exists' => accountExists,
      'weak_password' => weakPassword,
      'over_request_rate_limit' || '429' => rateLimited,
      _ => null,
    };
    if (known != null) return known;

    if (error is AuthException) {
      if (error.statusCode == '408' || error.statusCode == '504') {
        return timeout;
      }
      if (error.statusCode == '429') return rateLimited;
      if (error.message.toLowerCase() == 'invalid login credentials') {
        return invalidCredentials;
      }
      if (error is AuthRetryableFetchException && error.statusCode == null) {
        return error.message.startsWith('TimeoutException') ? timeout : network;
      }
    }

    // The HTTP client can wrap transport errors on both web and native.
    if (error is Exception && error.toString().startsWith('ClientException:')) {
      return network;
    }
    return unexpected;
  }

  static Future<T> guard<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(from(error), stackTrace);
    }
  }
}
