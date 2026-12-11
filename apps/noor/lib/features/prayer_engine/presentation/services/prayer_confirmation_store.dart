import 'package:shared_preferences/shared_preferences.dart';

class PrayerConfirmationStore {
  const PrayerConfirmationStore();

  String _key(String prayerKey, DateTime at) {
    final String month = at.month.toString().padLeft(2, '0');
    final String day = at.day.toString().padLeft(2, '0');
    return 'muslim.prayer.confirmed.' + at.year.toString() + '-' + month + '-' + day + '.' + prayerKey;
  }

  Future<String?> status(String prayerKey, DateTime at) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key(prayerKey, at));
  }

  Future<bool> isConfirmed(String prayerKey, DateTime at) async =>
      (await status(prayerKey, at)) != null;

  Future<void> confirm(String prayerKey, DateTime at, String value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(prayerKey, at), value);
  }
}
