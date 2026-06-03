import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HistoryItem {
  final String id;
  final String imagePath;
  final String detectedClass;
  final double confidence;
  final DateTime dateTime;
  final Map<String, double> scores;

  HistoryItem({
    required this.id,
    required this.imagePath,
    required this.detectedClass,
    required this.confidence,
    required this.dateTime,
    required this.scores,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'imagePath': imagePath,
    'detectedClass': detectedClass,
    'confidence': confidence,
    'dateTime': dateTime.toIso8601String(),
    'scores': scores,
  };

  factory HistoryItem.fromJson(Map<String, dynamic> json) => HistoryItem(
    id: json['id'],
    imagePath: json['imagePath'],
    detectedClass: json['detectedClass'],
    confidence: (json['confidence'] as num).toDouble(),
    dateTime: DateTime.parse(json['dateTime']),
    scores: Map<String, double>.from(
      (json['scores'] as Map).map((k, v) => MapEntry(k.toString(), (v as num).toDouble())),
    ),
  );
}

class HistoryService {
  static const String _keyHistory = 'scan_history';

  Future<List<HistoryItem>> getHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final String? jsonString = prefs.getString(_keyHistory);
    if (jsonString == null) return [];

    try {
      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList.map((item) => HistoryItem.fromJson(item)).toList();
    } catch (e) {
      print("Error decoding history: $e");
      return [];
    }
  }

  Future<void> saveHistory(List<HistoryItem> history) async {
    final prefs = await SharedPreferences.getInstance();
    final String jsonString = jsonEncode(history.map((item) => item.toJson()).toList());
    await prefs.setString(_keyHistory, jsonString);
  }

  Future<HistoryItem> addRecord({
    required String originalImagePath,
    required String detectedClass,
    required double confidence,
    required Map<String, double> scores,
  }) async {
    // 1. Copy image to application documents directory
    final appDir = await getApplicationDocumentsDirectory();
    final String extension = p.extension(originalImagePath);
    final String fileName = 'scan_${DateTime.now().millisecondsSinceEpoch}$extension';
    final String targetPath = p.join(appDir.path, fileName);
    
    final File originalFile = File(originalImagePath);
    final File copiedFile = await originalFile.copy(targetPath);

    // 2. Create history item
    final newItem = HistoryItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      imagePath: copiedFile.path,
      detectedClass: detectedClass,
      confidence: confidence,
      dateTime: DateTime.now(),
      scores: scores,
    );

    // 3. Save to prefs
    final List<HistoryItem> history = await getHistory();
    history.insert(0, newItem); // Put new item at the top
    await saveHistory(history);

    return newItem;
  }

  Future<void> deleteRecord(String id) async {
    final List<HistoryItem> history = await getHistory();
    final index = history.indexWhere((item) => item.id == id);
    if (index != -1) {
      final item = history[index];
      // Try to delete file
      try {
        final file = File(item.imagePath);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (e) {
        print("Error deleting image file: $e");
      }
      history.removeAt(index);
      await saveHistory(history);
    }
  }

  Future<void> clearHistory() async {
    final List<HistoryItem> history = await getHistory();
    for (var item in history) {
      try {
        final file = File(item.imagePath);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (e) {
        print("Error deleting file: $e");
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyHistory);
  }
}
