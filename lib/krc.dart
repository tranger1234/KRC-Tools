import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// KRC（酷狗歌词）编解码。
/// 格式：文件头 "krc1" + 正文。正文 = zlib 压缩后的歌词文本，
/// 再用固定 16 字节密钥循环 XOR。解压后文本通常带 UTF-8 BOM。
class KrcCodec {
  static const List<int> xorKey = [
    0x40, 0x47, 0x61, 0x77, 0x5e, 0x32, 0x74, 0x47,
    0x51, 0x36, 0x31, 0x2d, 0xce, 0xd2, 0x6e, 0x69,
  ];
  static const List<int> header = [0x6b, 0x72, 0x63, 0x31]; // krc1
  static const List<int> bom = [0xef, 0xbb, 0xbf];

  static bool isKrc(List<int> bytes) =>
      bytes.length > 4 &&
      bytes[0] == header[0] &&
      bytes[1] == header[1] &&
      bytes[2] == header[2] &&
      bytes[3] == header[3];

  static String decode(List<int> bytes) {
    if (!isKrc(bytes)) {
      throw const FormatException('不是 KRC 文件：缺少 krc1 文件头');
    }
    final body = bytes.sublist(4);
    final xored = Uint8List(body.length);
    for (var i = 0; i < body.length; i++) {
      xored[i] = body[i] ^ xorKey[i % xorKey.length];
    }
    List<int> raw;
    try {
      raw = ZLibCodec().decode(xored);
    } catch (e) {
      throw FormatException('KRC 解压失败，文件可能损坏：$e');
    }
    if (raw.length >= 3 &&
        raw[0] == bom[0] &&
        raw[1] == bom[1] &&
        raw[2] == bom[2]) {
      raw = raw.sublist(3);
    }
    return utf8.decode(raw);
  }

  static Uint8List encode(String text) {
    final raw = <int>[...bom, ...utf8.encode(text)];
    final compressed = ZLibCodec().encode(raw);
    final out = Uint8List(4 + compressed.length);
    out.setAll(0, header);
    for (var i = 0; i < compressed.length; i++) {
      out[4 + i] = compressed[i] ^ xorKey[i % xorKey.length];
    }
    return out;
  }
}

class KrcSegment {
  KrcSegment(this.offsetMs, this.durationMs, this.text);
  int offsetMs;
  int durationMs;
  String text;
}

class KrcLine {
  KrcLine(this.startMs, this.durationMs, this.segments);
  int startMs;
  int durationMs;
  List<KrcSegment> segments;

  String get plainText => segments.map((s) => s.text).join();

  /// 用新文本替换本行。字数不变时逐字保留原时间戳；
  /// 字数变化时按行时长均匀重新分配逐字时间。
  void setPlainText(String newText) {
    if (newText == plainText) return;
    final oldRunes = plainText.runes.toList();
    final newRunes = newText.runes.toList();
    if (newRunes.isEmpty) {
      segments = [KrcSegment(0, durationMs, '')];
      return;
    }
    if (newRunes.length == oldRunes.length && segments.isNotEmpty) {
      // 逐字映射到原 segment 的时间
      final charTimes = <(int, int)>[];
      for (final seg in segments) {
        final segRunes = seg.text.runes.toList();
        if (segRunes.isEmpty) continue;
        final each = seg.durationMs / segRunes.length;
        for (var i = 0; i < segRunes.length; i++) {
          charTimes.add((
            seg.offsetMs + (each * i).round(),
            each.round(),
          ));
        }
      }
      if (charTimes.length == newRunes.length) {
        segments = [
          for (var i = 0; i < newRunes.length; i++)
            KrcSegment(
              charTimes[i].$1,
              charTimes[i].$2,
              String.fromCharCode(newRunes[i]),
            ),
        ];
        _mergeAdjacent();
        return;
      }
    }
    final each = durationMs / newRunes.length;
    segments = [
      for (var i = 0; i < newRunes.length; i++)
        KrcSegment(
          (each * i).round(),
          each.round(),
          String.fromCharCode(newRunes[i]),
        ),
    ];
  }

  void _mergeAdjacent() {
    final merged = <KrcSegment>[];
    for (final seg in segments) {
      if (merged.isNotEmpty &&
          merged.last.offsetMs + merged.last.durationMs == seg.offsetMs &&
          seg.durationMs == 0) {
        merged.last.text += seg.text;
      } else {
        merged.add(KrcSegment(seg.offsetMs, seg.durationMs, seg.text));
      }
    }
    segments = merged;
  }

  String toKrcLine() {
    final buf = StringBuffer('[$startMs,$durationMs]');
    for (final seg in segments) {
      buf.write('<${seg.offsetMs},${seg.durationMs},0>${seg.text}');
    }
    return buf.toString();
  }

  String get timeLabel {
    final totalSeconds = startMs ~/ 1000;
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    final ms = ((startMs % 1000) ~/ 10).toString().padLeft(2, '0');
    return '$m:$s.$ms';
  }
}

/// 一份 KRC 文档：元信息行、歌词行、以及原样保留的其他行
/// （如 [hash:]、[total:]、[language:]，酷狗靠它们匹配歌曲，不可乱改）。
class KrcDocument {
  KrcDocument._(this._entries, this.lineEnding);

  final List<_Entry> _entries;

  /// 原文件的换行符。真实酷狗 KRC 为 CRLF，保存时原样保留，
  /// 做到除改动行外与原文件逐字一致。
  final String lineEnding;

  static final _lyricRe = RegExp(r'^\[(\d+),(\d+)\](.*)$');
  static final _segRe = RegExp(r'<(\d+),(\d+),(\d+)>');
  static final _metaRe = RegExp(r'^\[([A-Za-z#]+):(.*)\]$');

  /// 不可编辑、原样保留的元信息键（酷狗匹配/偏移字段，改了可能对不上歌）
  static const preservedKeys = {
    'id', 'hash', 'total', 'language', 'offset', 'manualoffset', 'sign', 'qq',
  };

  factory KrcDocument.parse(String text) {
    final entries = <_Entry>[];
    for (final rawLine in text.split('\n')) {
      final line = rawLine.replaceAll('\r', '');
      if (line.isEmpty) continue;
      final lyricMatch = _lyricRe.firstMatch(line);
      if (lyricMatch != null) {
        final start = int.parse(lyricMatch.group(1)!);
        final dur = int.parse(lyricMatch.group(2)!);
        final rest = lyricMatch.group(3)!;
        final segments = <KrcSegment>[];
        final matches = _segRe.allMatches(rest).toList();
        if (matches.isEmpty) {
          segments.add(KrcSegment(0, dur, rest));
        } else {
          for (var i = 0; i < matches.length; i++) {
            final m = matches[i];
            final textStart = m.end;
            final textEnd =
                i + 1 < matches.length ? matches[i + 1].start : rest.length;
            segments.add(KrcSegment(
              int.parse(m.group(1)!),
              int.parse(m.group(2)!),
              rest.substring(textStart, textEnd),
            ));
          }
        }
        entries.add(_Entry.lyric(KrcLine(start, dur, segments)));
        continue;
      }
      final metaMatch = _metaRe.firstMatch(line);
      if (metaMatch != null &&
          !preservedKeys.contains(metaMatch.group(1)!.toLowerCase())) {
        entries.add(_Entry.meta(metaMatch.group(1)!, metaMatch.group(2)!));
      } else {
        entries.add(_Entry.raw(line));
      }
    }
    return KrcDocument._(entries, text.contains('\r\n') ? '\r\n' : '\n');
  }

  List<KrcLine> get lyricLines => [
        for (final e in _entries)
          if (e.line != null) e.line!,
      ];

  List<(String, String)> get metadata => [
        for (final e in _entries)
          if (e.metaKey != null) (e.metaKey!, e.metaValue!),
      ];

  void setMetadata(String key, String value) {
    for (final e in _entries) {
      if (e.metaKey == key) {
        e.metaValue = value;
        return;
      }
    }
  }

  String toKrcText() {
    final buf = StringBuffer();
    for (final e in _entries) {
      if (e.line != null) {
        buf.write(e.line!.toKrcLine());
      } else if (e.metaKey != null) {
        buf.write('[${e.metaKey}:${e.metaValue}]');
      } else {
        buf.write(e.raw!);
      }
      buf.write(lineEnding);
    }
    return buf.toString();
  }

  String toLrcText() {
    final buf = StringBuffer();
    for (final e in _entries) {
      if (e.metaKey != null) {
        buf.writeln('[${e.metaKey}:${e.metaValue}]');
      } else if (e.line != null) {
        buf.writeln('[${e.line!.timeLabel}]${e.line!.plainText}');
      }
    }
    return buf.toString();
  }

  String toPlainText() =>
      lyricLines.map((l) => l.plainText).join('\n');
}

class _Entry {
  _Entry.lyric(this.line)
      : metaKey = null,
        metaValue = null,
        raw = null;
  _Entry.meta(this.metaKey, this.metaValue)
      : line = null,
        raw = null;
  _Entry.raw(this.raw)
      : line = null,
        metaKey = null,
        metaValue = null;

  final KrcLine? line;
  final String? metaKey;
  String? metaValue;
  final String? raw;
}
