import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'krc.dart';

void main() {
  runApp(const KrcToolsApp());
}

class KrcToolsApp extends StatelessWidget {
  const KrcToolsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KRC Tools',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF5B8DEF),
          brightness: Brightness.dark,
        ),
        fontFamily: 'Microsoft YaHei',
      ),
      home: const EditorPage(),
    );
  }
}

class EditorPage extends StatefulWidget {
  const EditorPage({super.key});

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  KrcDocument? _doc;
  String? _filePath;
  bool _dirty = false;
  bool _dragging = false;
  final Map<int, TextEditingController> _lineControllers = {};
  final Map<String, TextEditingController> _metaControllers = {};

  @override
  void dispose() {
    for (final c in _lineControllers.values) {
      c.dispose();
    }
    for (final c in _metaControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openFile() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: '选择 KRC 文件',
      type: FileType.custom,
      allowedExtensions: ['krc'],
    );
    final path = files.isEmpty ? null : files.first.path;
    if (path != null) await _loadPath(path);
  }

  Future<void> _loadPath(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      final text = KrcCodec.decode(bytes);
      final doc = KrcDocument.parse(text);
      for (final c in _lineControllers.values) {
        c.dispose();
      }
      for (final c in _metaControllers.values) {
        c.dispose();
      }
      _lineControllers.clear();
      _metaControllers.clear();
      final lines = doc.lyricLines;
      for (var i = 0; i < lines.length; i++) {
        _lineControllers[i] =
            TextEditingController(text: lines[i].plainText);
      }
      for (final (key, value) in doc.metadata) {
        _metaControllers[key] = TextEditingController(text: value);
      }
      setState(() {
        _doc = doc;
        _filePath = path;
        _dirty = false;
      });
      _showMessage('已打开 ${path.split(Platform.pathSeparator).last}，'
          '共 ${lines.length} 行歌词');
    } catch (e) {
      _showMessage('打开失败：$e');
    }
  }

  void _applyEdits() {
    final doc = _doc;
    if (doc == null) return;
    final lines = doc.lyricLines;
    for (var i = 0; i < lines.length; i++) {
      final c = _lineControllers[i];
      if (c != null) lines[i].setPlainText(c.text);
    }
    for (final entry in _metaControllers.entries) {
      doc.setMetadata(entry.key, entry.value.text);
    }
  }

  String get _baseName {
    final p = _filePath;
    if (p == null) return 'lyrics';
    final name = p.split(Platform.pathSeparator).last;
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  Future<void> _saveKrc() async {
    final doc = _doc;
    if (doc == null) return;
    _applyEdits();
    try {
      final uri = await FilePicker.saveFile(
        dialogTitle: '保存为 KRC',
        fileName: '$_baseName.krc',
        bytes: KrcCodec.encode(doc.toKrcText()),
      );
      if (uri == null) return;
      setState(() {
        _filePath = uri.toFilePath();
        _dirty = false;
      });
      _showMessage('已保存 ${uri.toFilePath()}');
    } catch (e) {
      _showMessage('保存失败：$e');
    }
  }

  Future<void> _export(String ext, String content) async {
    try {
      final uri = await FilePicker.saveFile(
        dialogTitle: '导出 ${ext.toUpperCase()}',
        fileName: '$_baseName.$ext',
        bytes: Uint8List.fromList(utf8.encode(content)),
      );
      if (uri == null) return;
      _showMessage('已导出 ${uri.toFilePath()}');
    } catch (e) {
      _showMessage('导出失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1B2A4A), Color(0xFF2E1F47), Color(0xFF12333B)],
          ),
        ),
        child: DropTarget(
          onDragEntered: (_) => setState(() => _dragging = true),
          onDragExited: (_) => setState(() => _dragging = false),
          onDragDone: (detail) {
            setState(() => _dragging = false);
            if (detail.files.isNotEmpty) {
              _loadPath(detail.files.first.path);
            }
          },
          child: Stack(
            children: [
              SafeArea(
                child: Column(
                  children: [
                    _buildTopBar(),
                    Expanded(
                      child: _doc == null
                          ? _buildEmptyState()
                          : _buildEditor(),
                    ),
                  ],
                ),
              ),
              if (_dragging)
                Positioned.fill(
                  child: Container(
                    color: Colors.blueAccent.withValues(alpha: 0.18),
                    child: const Center(
                      child: Text(
                        '松开打开 KRC 文件',
                        style: TextStyle(fontSize: 22, color: Colors.white),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _glass({required Widget child, EdgeInsets? padding}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding ?? const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.16),
            ),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    final hasDoc = _doc != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: _glass(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.lyrics_outlined, color: Colors.white, size: 26),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'KRC Tools',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  _filePath == null
                      ? '酷狗歌词修改工具'
                      : '${_filePath!.split(Platform.pathSeparator).last}'
                          '${_dirty ? '  ·  未保存' : ''}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: _openFile,
              icon: const Icon(Icons.folder_open, size: 18),
              label: const Text('打开 KRC'),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              onPressed: hasDoc ? _saveKrc : null,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text('保存为 KRC'),
            ),
            const SizedBox(width: 10),
            OutlinedButton(
              onPressed: hasDoc
                  ? () {
                      _applyEdits();
                      _export('lrc', _doc!.toLrcText());
                    }
                  : null,
              child: const Text('导出 LRC'),
            ),
            const SizedBox(width: 10),
            OutlinedButton(
              onPressed: hasDoc
                  ? () {
                      _applyEdits();
                      _export('txt', _doc!.toPlainText());
                    }
                  : null,
              child: const Text('导出 TXT'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: _glass(
        padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.music_note_outlined,
              size: 56,
              color: Colors.white.withValues(alpha: 0.8),
            ),
            const SizedBox(height: 16),
            const Text(
              '把 .krc 文件拖进来，或点「打开 KRC」',
              style: TextStyle(color: Colors.white, fontSize: 17),
            ),
            const SizedBox(height: 8),
            Text(
              '逐行修改歌词文字，时间戳自动保留，保存时原封回 KRC',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditor() {
    final doc = _doc!;
    final lines = doc.lyricLines;
    final meta = doc.metadata;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: _glass(
        padding: const EdgeInsets.all(0),
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 10),
          itemCount: lines.length + (meta.isEmpty ? 0 : 1),
          itemBuilder: (context, index) {
            if (meta.isNotEmpty && index == 0) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 10,
                  children: [
                    for (final (key, _) in meta)
                      SizedBox(
                        width: 230,
                        child: TextField(
                          controller: _metaControllers[key],
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            labelText: _metaLabel(key),
                            labelStyle: TextStyle(
                              color: Colors.white.withValues(alpha: 0.6),
                            ),
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: 0.06),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onChanged: (_) =>
                              setState(() => _dirty = true),
                        ),
                      ),
                  ],
                ),
              );
            }
            final i = meta.isEmpty ? index : index - 1;
            final line = lines[i];
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 74,
                    child: Text(
                      line.timeLabel,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.55),
                        fontSize: 13,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _lineControllers[i],
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.05),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                      onChanged: (_) => setState(() => _dirty = true),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  String _metaLabel(String key) {
    switch (key.toLowerCase()) {
      case 'ar':
        return '歌手 (ar)';
      case 'ti':
        return '歌名 (ti)';
      case 'al':
        return '专辑 (al)';
      case 'by':
        return '歌词作者 (by)';
      default:
        return key;
    }
  }
}
