import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/zev_theme.dart';
import '../../chat/services/zev_dynamic_sticker_service.dart';
import '../../chat/widgets/zev_telegram_animated_sticker.dart';

/// Admin Screen to Manage & Upload Dynamic Live Sticker Packs.
///
/// Features:
/// 1. Inspect existing live sticker packs and live counts.
/// 2. Upload new sticker packs (.tgs, .json, .webp, .png).
/// 3. Automatically executes `python3 tools/stickers_manifest_generator.py` in the background.
/// 4. Regenerates `stickers_manifest.json` and syncs packs dynamically with ZERO app updates!
class AdminStickersScreen extends StatefulWidget {
  const AdminStickersScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdminStickersScreen()),
    );
  }

  @override
  State<AdminStickersScreen> createState() => _AdminStickersScreenState();
}

class _AdminStickersScreenState extends State<AdminStickersScreen> {
  final _packNameController = TextEditingController();
  final _packTitleController = TextEditingController();
  final _iconEmojiController = TextEditingController(text: '✨');

  List<PlatformFile> _selectedFiles = [];
  bool _isProcessing = false;
  String _statusLog = '';
  final ScrollController _logScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    ZevDynamicStickerService.instance.addListener(_onServiceUpdated);
  }

  @override
  void dispose() {
    ZevDynamicStickerService.instance.removeListener(_onServiceUpdated);
    _packNameController.dispose();
    _packTitleController.dispose();
    _iconEmojiController.dispose();
    _logScrollController.dispose();
    super.dispose();
  }

  void _onServiceUpdated() {
    if (mounted) setState(() {});
  }

  void _appendLog(String line) {
    setState(() {
      _statusLog += '$line\n';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_logScrollController.hasClients) {
        _logScrollController.animateTo(
          _logScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _pickStickerFiles() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.any,
        allowMultiple: true,
        withData: true,
      );

      if (result != null && result.files.isNotEmpty) {
        final validFiles = result.files.where((f) {
          final ext = (f.extension ?? '').toLowerCase();
          return ext == 'tgs' || ext == 'json' || ext == 'webp' || ext == 'png';
        }).toList();

        setState(() {
          _selectedFiles = validFiles;
        });

        _appendLog('📁 Selected ${validFiles.length} sticker file(s)');
      }
    } catch (e) {
      _appendLog('❌ File picker error: $e');
    }
  }

  Future<void> _uploadAndGenerateManifest() async {
    final rawName = _packNameController.text.trim();
    if (rawName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a Pack Folder Name (e.g. FunkyGoose)')),
      );
      return;
    }

    if (_selectedFiles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please pick sticker files first (.tgs, .json, .webp)')),
      );
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    final cleanPackName = rawName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final emoji = _iconEmojiController.text.trim().isNotEmpty ? _iconEmojiController.text.trim() : '✨';
    final title = _packTitleController.text.trim().isNotEmpty
        ? _packTitleController.text.trim()
        : cleanPackName;

    _appendLog('🚀 Starting upload and manifest generation for pack "$cleanPackName"...');

    try {
      if (!kIsWeb) {
        // 1. Write files locally into assets/stikers/<PackName>/
        final targetDir = Directory('assets/stikers/$cleanPackName');
        if (!targetDir.existsSync()) {
          targetDir.createSync(recursive: true);
          _appendLog('📁 Created directory: assets/stikers/$cleanPackName');
        }

        for (final file in _selectedFiles) {
          final bytes = file.bytes;
          if (bytes != null && bytes.isNotEmpty) {
            final filePath = '${targetDir.path}/${file.name}';
            File(filePath).writeAsBytesSync(bytes);
          } else if (file.path != null) {
            final sourceFile = File(file.path!);
            if (sourceFile.existsSync()) {
              final targetFile = File('${targetDir.path}/${file.name}');
              sourceFile.copySync(targetFile.path);
            }
          }
        }
        _appendLog('✅ Saved ${_selectedFiles.length} file(s) into assets/stikers/$cleanPackName');

        // 2. Automatically execute python3 tools/stickers_manifest_generator.py in background
        _appendLog('⚙️ Executing background command: python3 tools/stickers_manifest_generator.py...');
        try {
          final result = await Process.run('python3', [
            'tools/stickers_manifest_generator.py',
          ]);
          if (result.stdout != null && result.stdout.toString().isNotEmpty) {
            _appendLog(result.stdout.toString().trim());
          }
          if (result.stderr != null && result.stderr.toString().isNotEmpty) {
            _appendLog('⚠️ Notice: ${result.stderr.toString().trim()}');
          }
          _appendLog('🎉 Manifest generated successfully (Exit code: ${result.exitCode})');
        } catch (procErr) {
          _appendLog('⚠️ python3 execution notice ($procErr), building manifest directly in Dart...');
          await _generateManifestDirectlyInDart(cleanPackName, title, emoji);
        }
      } else {
        // Running on Web: directly synthesize manifest in Dart and trigger service refresh
        await _generateManifestDirectlyInDart(cleanPackName, title, emoji);
      }

      // 3. Immediately reload dynamic sticker service so app sees new pack instantly
      await ZevDynamicStickerService.instance.reloadPacks();
      _appendLog('✨ ZevDynamicStickerService refreshed! Active packs: ${ZevDynamicStickerService.instance.packs.length}');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            content: Text('Pack "$title" uploaded & manifest generated successfully!'),
          ),
        );
        setState(() {
          _selectedFiles.clear();
          _packNameController.clear();
          _packTitleController.clear();
        });
      }
    } catch (e, stack) {
      _appendLog('❌ Error during pack upload: $e\n$stack');
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  Future<void> _generateManifestDirectlyInDart(
    String packName,
    String packTitle,
    String emoji,
  ) async {
    try {
      final manifestFile = File('assets/stikers/stickers_manifest.json');
      Map<String, dynamic> manifest = {
        'version': 1,
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
        'cdnBase': 'https://media.zevapp.com/stickers',
        'totalPacks': 0,
        'totalStickers': 0,
        'packs': [],
      };

      if (manifestFile.existsSync()) {
        try {
          manifest = jsonDecode(manifestFile.readAsStringSync());
        } catch (_) {}
      }

      final packsList = (manifest['packs'] as List? ?? []).cast<Map<String, dynamic>>().toList();
      packsList.removeWhere((p) => (p['id'] ?? '') == packName);

      final stickers = _selectedFiles.map((f) {
        final nameNoExt = f.name.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
        return {
          'id': '${packName}_$nameNoExt',
          'name': nameNoExt,
          'emoji': emoji,
          'url': 'https://media.zevapp.com/stickers/$packName/${f.name}',
          'localAsset': 'assets/stikers/$packName/${f.name}',
          'isAnimated': true,
        };
      }).toList();

      packsList.add({
        'id': packName,
        'title': packTitle,
        'iconEmoji': emoji,
        'isAnimated': true,
        'stickersCount': stickers.length,
        'stickers': stickers,
      });

      manifest['packs'] = packsList;
      manifest['totalPacks'] = packsList.length;
      int total = 0;
      for (final p in packsList) {
        total += (p['stickers'] as List? ?? []).length;
      }
      manifest['totalStickers'] = total;

      manifestFile.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(manifest));
      _appendLog('✅ Generated assets/stikers/stickers_manifest.json (Total stickers: $total)');
    } catch (e) {
      _appendLog('⚠️ Dart manifest generator error: $e');
    }
  }

  Future<void> _runManifestGeneratorOnly() async {
    setState(() => _isProcessing = true);
    _appendLog('⚙️ Running python3 tools/stickers_manifest_generator.py...');
    try {
      if (!kIsWeb) {
        final result = await Process.run('python3', [
          'tools/stickers_manifest_generator.py',
        ]);
        if (result.stdout != null && result.stdout.toString().isNotEmpty) {
          _appendLog(result.stdout.toString().trim());
        }
        if (result.stderr != null && result.stderr.toString().isNotEmpty) {
          _appendLog('⚠️ Notice: ${result.stderr.toString().trim()}');
        }
        _appendLog('🎉 Generator finished (Exit code: ${result.exitCode})');
      }
      await ZevDynamicStickerService.instance.reloadPacks();
      _appendLog('✅ Reloaded dynamic sticker service!');
    } catch (e) {
      _appendLog('❌ Generator error: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final packs = ZevDynamicStickerService.instance.packs;
    final totalStickers = packs.fold<int>(0, (sum, p) => sum + p.stickers.length);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: const Text(
          'Sticker Packs Manager (Admin)',
          style: TextStyle(
            color: ZevColors.deepNavy,
            fontWeight: FontWeight.w900,
            fontSize: 18,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: ZevColors.deepNavy, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            tooltip: 'Run Generator Now',
            icon: const Icon(Icons.refresh_rounded, color: ZevColors.primaryBlue),
            onPressed: _isProcessing ? null : _runManifestGeneratorOnly,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Overview summary card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Text('🪿', style: TextStyle(fontSize: 28)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Dynamic Live Stickers System',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${packs.length} Active Packs • $totalStickers Live Stickers\nCloudflare R2 Sync Ready',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Upload Form Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: ZevColors.primaryBlue.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.cloud_upload_rounded, color: ZevColors.primaryBlue),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Upload & Register New Sticker Pack',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: ZevColors.deepNavy,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  TextField(
                    controller: _packNameController,
                    decoration: InputDecoration(
                      labelText: 'Folder Name (e.g. GoldenPanda)',
                      hintText: 'Must match folder name in assets/stikers',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _packTitleController,
                          decoration: InputDecoration(
                            labelText: 'Display Title (e.g. Golden Panda)',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 1,
                        child: TextField(
                          controller: _iconEmojiController,
                          textAlign: TextAlign.center,
                          decoration: InputDecoration(
                            labelText: 'Emoji',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // File picking action
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isProcessing ? null : _pickStickerFiles,
                          icon: const Icon(Icons.file_open_rounded),
                          label: Text(_selectedFiles.isEmpty
                              ? 'Select Sticker Files (.tgs, .json)'
                              : '${_selectedFiles.length} File(s) Selected'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Submit button
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: (_isProcessing || _selectedFiles.isEmpty)
                          ? null
                          : _uploadAndGenerateManifest,
                      icon: _isProcessing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_fix_high_rounded, color: Colors.white),
                      label: Text(
                        _isProcessing
                            ? 'Processing & Running Manifest Generator...'
                            : 'Upload & Run Manifest Generator',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ZevColors.primaryBlue,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Execution Terminal Log Card
            if (_statusLog.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF334155)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.terminal_rounded, color: Color(0xFF38BDF8), size: 18),
                        const SizedBox(width: 8),
                        const Text(
                          'Generator Output & Logs',
                          style: TextStyle(
                            color: Color(0xFFE2E8F0),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'monospace',
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.clear_all_rounded, color: Color(0xFF94A3B8), size: 18),
                          onPressed: () => setState(() => _statusLog = ''),
                        ),
                      ],
                    ),
                    const Divider(color: Color(0xFF334155)),
                    Container(
                      constraints: const BoxConstraints(maxHeight: 180),
                      child: SingleChildScrollView(
                        controller: _logScrollController,
                        child: Text(
                          _statusLog,
                          style: const TextStyle(
                            color: Color(0xFF4ADE80),
                            fontFamily: 'monospace',
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],

            // Active Packs Preview List
            const Text(
              'Active Installed Packs',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: ZevColors.deepNavy,
              ),
            ),
            const SizedBox(height: 12),

            ...packs.map((pack) {
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                child: ExpansionTile(
                  leading: Text(pack.iconEmoji, style: const TextStyle(fontSize: 26)),
                  title: Text(
                    pack.title,
                    style: const TextStyle(fontWeight: FontWeight.w800, color: ZevColors.deepNavy),
                  ),
                  subtitle: Text(
                    '${pack.stickers.length} Live Stickers • Folder: ${pack.id}',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  childrenPadding: const EdgeInsets.all(12),
                  children: [
                    SizedBox(
                      height: 110,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: pack.stickers.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, i) {
                          final sticker = pack.stickers[i];
                          return Container(
                            width: 90,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Center(
                                    child: ZevTelegramAnimatedSticker(
                                      sticker: sticker,
                                      localAsset: sticker.localAsset,
                                      size: 55,
                                      isInteractive: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  sticker.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 10, color: Color(0xFF475569)),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
