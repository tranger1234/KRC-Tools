import zlib, hashlib
KEY = bytes([0x40,0x47,0x61,0x77,0x5e,0x32,0x74,0x47,0x51,0x36,0x31,0x2d,0xce,0xd2,0x6e,0x69])
def encode(text: str) -> bytes:
    raw = b'\xef\xbb\xbf' + text.encode('utf-8')
    comp = zlib.compress(raw)
    return b'krc1' + bytes(b ^ KEY[i % 16] for i, b in enumerate(comp))
def decode(data: bytes) -> str:
    assert data[:4] == b'krc1', data[:4]
    comp = bytes(b ^ KEY[i % 16] for i, b in enumerate(data[4:]))
    raw = zlib.decompress(comp)
    if raw.startswith(b'\xef\xbb\xbf'): raw = raw[3:]
    return raw.decode('utf-8')

original = "[id:$00000000]\n[ar:测试歌手]\n[ti:测试歌曲]\n[hash:0123456789abcdef0123456789abcdef]\n[total:180000]\n[1000,2000]<0,500,0>你<500,500,0>好<1000,1000,0>世<1500,500,0>界\n[3500,2000]<0,1000,0>Hello <1000,1000,0>world\n"
krc = encode(original)
open('/tmp/sample.krc','wb').write(krc)
print('sample size', len(krc), 'sha256', hashlib.sha256(krc).hexdigest())
back = decode(krc)
print('roundtrip identical:', back == original)
edited = back.replace('>世<','>明<').replace('>界','>天').replace('Hello','Goodbye')
krc2 = encode(edited)
back2 = decode(krc2)
print('edited roundtrip identical:', back2 == edited)
print('edited contains new text:', '明' in back2 and '天' in back2 and 'Goodbye' in back2)  # 逐字标签隔开汉字
print('timestamps preserved:', '[1000,2000]<0,500,0>' in back2)
# byte-level: re-encode decoded original equals first encode (deterministic zlib same level)
print('re-encode byte identical:', encode(back) == krc)
