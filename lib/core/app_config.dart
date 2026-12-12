import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConfig {
  static String get supabaseUrl => dotenv.env['SUPABASE_URL'] ?? '';
  static String get supabaseAnonKey => dotenv.env['SUPABASE_ANON_KEY'] ?? '';

  static void validate() {
    if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
      throw StateError('Missing SUPABASE_URL or SUPABASE_ANON_KEY in .env');
    }
  }

  static String internalEmail(String username) {
    final clean =
        username.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');
    return '$clean@halaqat.local';
  }
}
