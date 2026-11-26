import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/history_item.dart';

class StorageService {
  static const String _keyHistory = 'debarcode_history_items';

  static Future<List<HistoryItem>> getHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawList = prefs.getStringList(_keyHistory);
      if (rawList == null || rawList.isEmpty) {
        return [];
      }
      return rawList.map((itemStr) {
        final map = jsonDecode(itemStr) as Map<String, dynamic>;
        return HistoryItem.fromJson(map);
      }).toList();
    } catch (e) {
      return [];
    }
  }

  static Future<void> saveItem(HistoryItem item) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentList = await getHistory();
      // Tambahkan item terbaru di awal
      currentList.removeWhere((existing) => existing.id == item.id);
      currentList.insert(0, item);

      // Simpan maksimal 100 riwayat
      if (currentList.length > 100) {
        currentList.removeRange(100, currentList.length);
      }

      final stringList = currentList.map((i) => jsonEncode(i.toJson())).toList();
      await prefs.setStringList(_keyHistory, stringList);
    } catch (e) {
      // Tangani error penyimpanan lokal
    }
  }

  static Future<void> deleteItem(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentList = await getHistory();
      currentList.removeWhere((item) => item.id == id);
      final stringList = currentList.map((i) => jsonEncode(i.toJson())).toList();
      await prefs.setStringList(_keyHistory, stringList);
    } catch (e) {
      // Tangani error
    }
  }

  static Future<void> clearHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyHistory);
    } catch (e) {
      // Tangani error
    }
  }
}
