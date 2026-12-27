import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/api.dart';
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/block/modes/cbc.dart';
import 'package:pointycastle/block/modes/ecb.dart';
import 'package:pointycastle/digests/sha1.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/digests/sha384.dart';
import 'package:pointycastle/digests/sha512.dart';
import 'package:xml/xml.dart';

import 'tables.dart' show StatementProblem;

// Opens Excel files with a password, as described in Microsoft's [MS-OFFCRYPTO]: the way of Excel 2010 and later (agile) and that of 2007 (standard).

const _asks = StatementProblem('', locked: true), _wrong = StatementProblem('That password does not open the file. Check capitals and spaces.', locked: true);

/// The zip inside a locked Excel file. [info] and [package] are the two parts that it is stored as.
Uint8List unlockSheet(Uint8List info, Uint8List package, String password) {
  if (password.isEmpty) throw _asks;
  final d = ByteData.sublistView(info), major = d.getUint16(0, Endian.little), minor = d.getUint16(2, Endian.little);
  final size = ByteData.sublistView(package).getUint32(0, Endian.little), body = Uint8List.sublistView(package, 8);
  final open = major == 4 && minor == 4 ? _agile(utf8.decode(Uint8List.sublistView(info, 8)), body, password) : minor == 2 ? _standard(info, body, password) : throw StatementProblem.lockedSheet;
  return Uint8List.sublistView(open, 0, size < open.length ? size : open.length);
}

Uint8List _utf16(String s) {
  final b = ByteData(s.length * 2);
  for (var i = 0; i < s.length; i++) {
    b.setUint16(i * 2, s.codeUnitAt(i), Endian.little);
  }
  return b.buffer.asUint8List();
}

Uint8List _number(int n) => (ByteData(4)..setUint32(0, n, Endian.little)).buffer.asUint8List();
Uint8List _join(Uint8List a, Uint8List b) => Uint8List(a.length + b.length)..setAll(0, a)..setAll(a.length, b);
Uint8List _fit(Uint8List b, int n, int fill) => b.length >= n ? Uint8List.sublistView(b, 0, n) : (Uint8List(n)..fillRange(0, n, fill)..setAll(0, b));
bool _same(Uint8List a, Uint8List b, int n) {
  for (var i = 0; i < n; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// The password, hashed over and over to make guessing slow.
Uint8List _spin(Digest h, Uint8List salt, String password, int times) {
  var x = h.process(_join(salt, _utf16(password)));
  final round = Uint8List(4 + x.length), n = ByteData.sublistView(round);
  for (var i = 0; i < times; i++) {
    n.setUint32(0, i, Endian.little);
    round.setAll(4, x);
    x = h.process(round);
  }
  return x;
}

Uint8List _blocks(BlockCipher c, Uint8List b) {
  final out = Uint8List(b.length ~/ 16 * 16);
  for (var i = 0; i + 16 <= b.length; i += 16) {
    c.processBlock(b, i, out, i);
  }
  return out;
}

Uint8List _agile(String xml, Uint8List body, String password) {
  final all = XmlDocument.parse(xml).descendantElements, data = all.firstWhere((e) => e.localName == 'keyData'), lock = all.where((e) => e.localName == 'encryptedKey').firstOrNull;
  if (lock == null || data.getAttribute('cipherAlgorithm') != 'AES' || data.getAttribute('cipherChaining') != 'ChainingModeCBC') throw StatementProblem.lockedSheet;
  Digest hash(XmlElement e) => switch (e.getAttribute('hashAlgorithm')) { 'SHA1' => SHA1Digest(), 'SHA256' => SHA256Digest(), 'SHA384' => SHA384Digest(), 'SHA512' => SHA512Digest(), _ => throw StatementProblem.lockedSheet };
  Uint8List part(XmlElement e, String k) => base64.decode(e.getAttribute(k)!);
  int count(XmlElement e, String k) => int.parse(e.getAttribute(k)!);
  Uint8List cbc(Uint8List key, Uint8List iv, Uint8List b) => _blocks(CBCBlockCipher(AESEngine())..init(false, ParametersWithIV(KeyParameter(key), _fit(iv, 16, 0x36))), b);
  final h = hash(lock), salt = part(lock, 'saltValue'), base = _spin(h, salt, password, count(lock, 'spinCount'));
  Uint8List key(List<int> use) => _fit(h.process(_join(base, Uint8List.fromList(use))), count(lock, 'keyBits') ~/ 8, 0x36);
  final test = cbc(key(const [0xfe, 0xa7, 0xd2, 0x76, 0x3b, 0x4b, 0x9e, 0x79]), salt, part(lock, 'encryptedVerifierHashInput')), want = cbc(key(const [0xd7, 0xaa, 0x0f, 0x6d, 0x30, 0x61, 0x34, 0x4e]), salt, part(lock, 'encryptedVerifierHashValue'));
  final got = h.process(Uint8List.sublistView(test, 0, count(lock, 'saltSize')));
  if (!_same(got, want, got.length)) throw _wrong;
  final secret = _fit(cbc(key(const [0x14, 0x6e, 0x0b, 0xe7, 0xab, 0xac, 0xd0, 0xd6]), salt, part(lock, 'encryptedKeyValue')), count(data, 'keyBits') ~/ 8, 0x36), h2 = hash(data), salt2 = part(data, 'saltValue');
  final out = BytesBuilder(copy: false);
  for (var i = 0; i * 4096 < body.length; i++) {
    final to = (i + 1) * 4096;
    out.add(cbc(secret, h2.process(_join(salt2, _number(i))), Uint8List.sublistView(body, i * 4096, to < body.length ? to : body.length)));
  }
  return out.takeBytes();
}

Uint8List _standard(Uint8List info, Uint8List body, String password) {
  final d = ByteData.sublistView(info), head = d.getUint32(8, Endian.little), bits = d.getUint32(12 + 16, Endian.little), at = 12 + head, algorithm = d.getUint32(12 + 8, Endian.little);
  // AES with 128, 192 or 256 bits.
  if (algorithm < 0x660e || algorithm > 0x6610) throw StatementProblem.lockedSheet;
  final salt = Uint8List.sublistView(info, at + 4, at + 20), test = Uint8List.sublistView(info, at + 20, at + 36), want = Uint8List.sublistView(info, at + 40, at + 72), h = SHA1Digest();
  final base = h.process(_join(_spin(h, salt, password, 50000), _number(0)));
  Uint8List mixed(int fill) {
    final b = Uint8List(64)..fillRange(0, 64, fill);
    for (var i = 0; i < base.length; i++) {
      b[i] ^= base[i];
    }
    return h.process(b);
  }

  final key = Uint8List.sublistView(_join(mixed(0x36), mixed(0x5c)), 0, bits ~/ 8), c = ECBBlockCipher(AESEngine())..init(false, KeyParameter(key));
  if (!_same(h.process(_blocks(c, test)), _blocks(c, want), 20)) throw _wrong;
  return _blocks(c, body);
}
