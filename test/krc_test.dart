import 'package:flutter_test/flutter_test.dart';
import 'package:krc_tools/krc.dart';

const sample = '[id:\$00000000]\n'
    '[ar:测试歌手]\n'
    '[ti:测试歌曲]\n'
    '[hash:0123456789abcdef0123456789abcdef]\n'
    '[total:180000]\n'
    '[1000,2000]<0,500,0>你<500,500,0>好<1000,500,0>世<1500,500,0>界\n'
    '[3500,2000]<0,1000,0>Hello <1000,1000,0>world\n';

void main() {
  test('封→解往返逐字一致', () {
    final bytes = KrcCodec.encode(sample);
    expect(KrcCodec.isKrc(bytes), isTrue);
    expect(KrcCodec.decode(bytes), sample);
  });

  test('改字数不变：时间戳逐字保留', () {
    final doc = KrcDocument.parse(sample);
    doc.lyricLines[0].setPlainText('你好明天');
    final out = doc.toKrcText();
    expect(out, contains('[1000,2000]<0,500,0>你<500,500,0>好'
        '<1000,500,0>明<1500,500,0>天'));
    // 再封再解仍一致
    expect(KrcCodec.decode(KrcCodec.encode(out)), out);
  });

  test('改字数变化：时间重新均匀分配且往返一致', () {
    final doc = KrcDocument.parse(sample);
    doc.lyricLines[0].setPlainText('你好呀新世界');
    final out = doc.toKrcText();
    final reparsed = KrcDocument.parse(KrcCodec.decode(KrcCodec.encode(out)));
    expect(reparsed.lyricLines[0].plainText, '你好呀新世界');
    expect(reparsed.lyricLines[0].startMs, 1000);
    expect(reparsed.lyricLines[0].durationMs, 2000);
  });

  test('元信息可改，hash/total 原样保留', () {
    final doc = KrcDocument.parse(sample);
    doc.setMetadata('ar', '新歌手');
    final out = doc.toKrcText();
    expect(out, contains('[ar:新歌手]'));
    expect(out, contains('[hash:0123456789abcdef0123456789abcdef]'));
    expect(out, contains('[total:180000]'));
    expect(out, contains('[id:\$00000000]'));
  });

  test('导出 LRC/TXT', () {
    final doc = KrcDocument.parse(sample);
    expect(doc.toLrcText(), contains('[00:01.00]你好世界'));
    expect(doc.toPlainText(), contains('Hello world'));
  });

  test('CRLF 原样保留，manualoffset/sign/qq 不可编辑原样保留', () {
    // 真实酷狗 KRC 为 CRLF 换行（2026-12-16 用 4 个真实样本核对）
    const crlf = '[ar:伍佰]\r\n[manualoffset:0]\r\n[sign:]\r\n[qq:]\r\n'
        '[0,1000]<0,500,0>你<500,500,0>好\r\n';
    final doc = KrcDocument.parse(crlf);
    expect(doc.toKrcText(), crlf);
    expect(doc.metadata.map((e) => e.$1), ['ar']);
    doc.lyricLines[0].setPlainText('明天');
    expect(doc.toKrcText(), contains('[manualoffset:0]\r\n'));
    expect(KrcCodec.decode(KrcCodec.encode(doc.toKrcText())),
        doc.toKrcText());
  });

  test('非 KRC 文件报错', () {
    expect(() => KrcCodec.decode([1, 2, 3, 4, 5]),
        throwsA(isA<FormatException>()));
  });
}
