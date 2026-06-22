import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import '../main.dart';

class LanguageService {
  static Future<void> setLanguage(String? languageCode) async {
    final box = Hive.box('settings');

    if (languageCode == null) {
      await box.delete('languageCode');

      Future.delayed(const Duration(milliseconds: 300), () {
        localeNotifier.value = null;
      });

      return;
    }

    await box.put('languageCode', languageCode);

    Future.delayed(const Duration(milliseconds: 300), () {
      localeNotifier.value = Locale(languageCode);
    });
  }

  static String? getCurrentLanguageCode() {
    return Hive.box('settings').get('languageCode') as String?;
  }
}