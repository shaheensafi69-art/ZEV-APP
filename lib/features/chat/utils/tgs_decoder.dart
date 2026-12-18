import 'dart:convert';
import 'dart:io' as io;
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';

/// High-performance Telegram Animated (.tgs) Decompression & Cache Engine.
///
/// A Telegram animated sticker (.tgs) is a GZIP-compressed Lottie JSON file.
/// This engine decompresses .tgs files to raw UTF-8 Lottie JSON bytes and
/// caches the result in-memory (and on disk for network URLs) for buttery
/// smooth 60 FPS playback with 0ms stall time.
class TgsDecoder {
  TgsDecoder._();

  // In-memory cache for instant frame retrieval across all platforms
  static final Map<String, Uint8List> _memoryCache = {};

  /// Synchronously returns cached bytes if already decompressed
  static Uint8List? getCached(String key) => _memoryCache[key];

  /// Loads and decompresses a .tgs source (asset path or http/https URL).
  /// Returns raw Lottie JSON bytes ready for Lottie.memory().
  static Future<Uint8List?> decode(String source) async {
    if (source.isEmpty) return null;

    final cacheKey = source.trim();
    if (_memoryCache.containsKey(cacheKey)) {
      return _memoryCache[cacheKey];
    }

    try {
      Uint8List? decompressed;

      if (source.startsWith('http://') || source.startsWith('https://')) {
        decompressed = await _decodeNetwork(source, cacheKey);
      } else {
        // Strip custom scheme if present (e.g., 'asset://')
        final cleanPath = source.startsWith('asset://')
            ? source.substring('asset://'.length)
            : source;
        decompressed = await _decodeAsset(cleanPath, cacheKey);
      }

      if (decompressed != null) {
        _memoryCache[cacheKey] = decompressed;
      }
      return decompressed;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[TgsDecoder] Error decoding $source: $e');
      }
      return null;
    }
  }

  /// Loads an asset, checks if it's GZIP compressed, and decompresses it.
  static Future<Uint8List?> _decodeAsset(String assetPath, String cacheKey) async {
    final byteData = await rootBundle.load(assetPath);
    final rawBytes = byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );

    return _decompressIfNeeded(rawBytes);
  }

  /// Downloads a remote .tgs file with disk caching, then decompresses it.
  static Future<Uint8List?> _decodeNetwork(String url, String cacheKey) async {
    // Attempt local disk cache first on non-web platforms
    if (!kIsWeb) {
      final diskBytes = await _readFromDiskCache(url);
      if (diskBytes != null) {
        return _decompressIfNeeded(diskBytes);
      }
    }

    final response = await http.get(Uri.parse(url));
    if (response.statusCode != 200) {
      throw Exception('Failed to fetch $url: HTTP ${response.statusCode}');
    }

    final responseBytes = response.bodyBytes;

    if (!kIsWeb) {
      _saveToDiskCache(url, responseBytes).ignore();
    }

    return _decompressIfNeeded(responseBytes);
  }

  /// Checks magic bytes for GZIP (0x1F, 0x8B) and decompresses if needed.
  /// If already plain JSON, returns rawBytes directly.
  static Uint8List _decompressIfNeeded(Uint8List rawBytes) {
    if (rawBytes.length >= 2 && rawBytes[0] == 0x1F && rawBytes[1] == 0x8B) {
      final decompressedList = GZipDecoder().decodeBytes(rawBytes);
      return Uint8List.fromList(decompressedList);
    }
    return rawBytes;
  }

  /// Unique hash for file name in disk cache
  static String _urlHash(String url) {
    return md5.convert(utf8.encode(url)).toString();
  }

  static Future<Uint8List?> _readFromDiskCache(String url) async {
    try {
      final dir = await getTemporaryDirectory();
      final cacheDir = io.Directory('${dir.path}/tgs_cache');
      final file = io.File('${cacheDir.path}/${_urlHash(url)}.tgs');
      if (await file.exists()) {
        return await file.readAsBytes();
      }
    } catch (_) {}
    return null;
  }

  static Future<void> _saveToDiskCache(String url, Uint8List bytes) async {
    try {
      final dir = await getTemporaryDirectory();
      final cacheDir = io.Directory('${dir.path}/tgs_cache');
      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
      }
      final file = io.File('${cacheDir.path}/${_urlHash(url)}.tgs');
      await file.writeAsBytes(bytes, flush: true);
    } catch (_) {}
  }
}
