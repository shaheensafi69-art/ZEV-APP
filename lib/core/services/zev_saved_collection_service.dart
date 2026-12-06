import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SavedCollection {
  final String id;
  final String name;
  final List<String> itemIds;
  final DateTime createdAt;

  SavedCollection({
    required this.id,
    required this.name,
    required this.itemIds,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'item_ids': itemIds,
        'created_at': createdAt.toIso8601String(),
      };

  factory SavedCollection.fromJson(Map<String, dynamic> json) {
    return SavedCollection(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Collection',
      itemIds: json['item_ids'] is List
          ? List<String>.from(json['item_ids'] as List)
          : <String>[],
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// Service managing custom saved collections/folders for posts & reels.
class ZevSavedCollectionService {
  static final ZevSavedCollectionService instance =
      ZevSavedCollectionService._internal();

  ZevSavedCollectionService._internal();

  static const String _storageKey = 'zev_saved_collections_v1';
  final ValueNotifier<int> changeNotifier = ValueNotifier<int>(0);
  final List<SavedCollection> _collections = [];

  bool _initialized = false;

  List<SavedCollection> get collections => List.unmodifiable(_collections);

  Future<void> init() async {
    if (_initialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _collections.clear();
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              _collections.add(SavedCollection.fromJson(item));
            } else if (item is Map) {
              _collections.add(
                SavedCollection.fromJson(Map<String, dynamic>.from(item)),
              );
            }
          }
        }
      }
      _initialized = true;
    } catch (e) {
      debugPrint('[ZevSavedCollectionService] init error: $e');
    }
  }

  Future<SavedCollection> createCollection(String name) async {
    await init();
    final newCol = SavedCollection(
      id: 'col_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      itemIds: [],
      createdAt: DateTime.now(),
    );
    _collections.add(newCol);
    await _save();
    return newCol;
  }

  Future<void> deleteCollection(String id) async {
    await init();
    _collections.removeWhere((c) => c.id == id);
    await _save();
  }

  Future<void> toggleItemInCollection(String collectionId, String itemId) async {
    await init();
    final idx = _collections.indexWhere((c) => c.id == collectionId);
    if (idx == -1) return;

    final col = _collections[idx];
    final items = List<String>.from(col.itemIds);
    if (items.contains(itemId)) {
      items.remove(itemId);
    } else {
      items.add(itemId);
    }

    _collections[idx] = SavedCollection(
      id: col.id,
      name: col.name,
      itemIds: items,
      createdAt: col.createdAt,
    );
    await _save();
  }

  bool isItemInCollection(String collectionId, String itemId) {
    final col = _collections.where((c) => c.id == collectionId).firstOrNull;
    if (col == null) return false;
    return col.itemIds.contains(itemId);
  }

  List<String> getCollectionItemIds(String collectionId) {
    final col = _collections.where((c) => c.id == collectionId).firstOrNull;
    return col?.itemIds ?? [];
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _collections.map((c) => c.toJson()).toList();
      await prefs.setString(_storageKey, jsonEncode(list));
      changeNotifier.value++;
    } catch (e) {
      debugPrint('[ZevSavedCollectionService] save error: $e');
    }
  }
}
