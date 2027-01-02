import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/api.dart';
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/key_derivators/api.dart';
import 'package:pointycastle/key_derivators/scrypt.dart';
import 'package:pointycastle/macs/hmac.dart';

// A file that only its password opens: the words below, a salt, how hard the key is to work out (scrypt), a mark to tell a wrong password
// from a damaged file, a start for the counter, the data under AES-256 in counter mode, and an HMAC-SHA-256 over all of it.
const _words = 'SORTED BACKUP 1\n', _mark = 8, _iv = 12, _mac = 32;

/// The first words of the file that two phones of one home share. As long as those of a backup.
const homeWords = 'SORTED HOME   1\n';
final _head = _words.length + 16 + 3 + _mark + _iv;

/// It is not such a file, or it was changed or cut off.
class NotABackup implements Exception {
  const NotABackup();
}

class WrongPassword implements Exception {
  const WrongPassword();
}

/// What a password turns into. This is kept instead of the password.
class LockKey {
  LockKey._(this.salt, this.cost, this._key);

  /// Takes about a second, on purpose: every guess takes as long.
  factory LockKey.of(String password, Uint8List salt, [List<int> cost = const [15, 8, 3]]) =>
      LockKey._(salt, cost, (Scrypt()..init(ScryptParameters(1 << cost[0], cost[1], cost[2], 64, salt))).process(utf8.encode(password)));
  factory LockKey.fromText(String s) {
    final b = base64Decode(s);
    return LockKey._(b.sublist(0, 16), b.sublist(16, 19), b.sublist(19));
  }
  final Uint8List salt, _key;
  final List<int> cost;
  String toText() => base64Encode([...salt, ...cost, ..._key]);

  Uint8List _sum(List<Uint8List> parts) {
    final h = HMac(SHA256Digest(), 64)..init(KeyParameter(_key.sublist(32))), out = Uint8List(_mac);
    for (final p in parts) {
      h.update(p, 0, p.length);
    }
    h.doFinal(out, 0);
    return out;
  }

  Uint8List get _check => _sum([utf8.encode('is this the key')]).sublist(0, _mark);

  /// The same for locking and opening.
  void _turn(Uint8List data, int from, int to, Uint8List iv) {
    final aes = AESEngine()..init(true, KeyParameter(_key.sublist(0, 32))), count = Uint8List(16)..setAll(0, iv), pad = Uint8List(16), at = ByteData.sublistView(count);
    for (var i = from, n = 0; i < to; i += 16, n++) {
      at.setUint32(_iv, n);
      aes.processBlock(count, 0, pad, 0);
      final end = min(16, to - i);
      for (var k = 0; k < end; k++) {
        data[i + k] ^= pad[k];
      }
    }
  }
}

Uint8List randomBytes(int n) {
  final r = Random.secure();
  return Uint8List.fromList([for (var i = 0; i < n; i++) r.nextInt(256)]);
}

Uint8List lockUp(Uint8List data, LockKey key, {String words = _words}) {
  assert(words.length == _words.length);
  final iv = randomBytes(_iv), out = Uint8List(_head + data.length + _mac), to = _head + data.length;
  out
    ..setAll(0, [...ascii.encode(words), ...key.salt, ...key.cost, ...key._check, ...iv])
    ..setAll(_head, data);
  key._turn(out, _head, to, iv);
  return out..setAll(to, key._sum([Uint8List.sublistView(out, 0, to)]));
}

bool isLocked(Uint8List b, {String words = _words}) => b.length >= _head + _mac && ascii.decode(b.sublist(0, _words.length), allowInvalid: true) == words;

Uint8List openUp(Uint8List b, String password, {String words = _words}) => openWith(b, keyFor(b, password, words: words), words: words);

/// What [password] turns into for this file.
LockKey keyFor(Uint8List b, String password, {String words = _words}) {
  if (!isLocked(b, words: words)) throw const NotABackup();
  final n = _words.length, cost = b.sublist(n + 16, n + 19);
  // A made-up file could ask for more memory than a phone has.
  if (cost[0] < 1 || cost[0] > 17 || cost[1] < 1 || cost[1] > 8 || cost[2] < 1 || cost[2] > 8) throw const NotABackup();
  return LockKey.of(password, b.sublist(n, n + 16), cost);
}

/// Opens a file with a key that was kept. Another password has been set since then when it throws [WrongPassword].
Uint8List openWith(Uint8List b, LockKey key, {String words = _words}) {
  if (!isLocked(b, words: words)) throw const NotABackup();
  final n = _words.length, to = b.length - _mac;
  if (!_same(key.salt, b.sublist(n, n + 16)) || !_same(key._check, b.sublist(n + 19, n + 19 + _mark))) throw const WrongPassword();
  if (!_same(key._sum([Uint8List.sublistView(b, 0, to)]), b.sublist(to))) throw const NotABackup();
  final out = b.sublist(_head, to);
  key._turn(out, 0, out.length, b.sublist(_head - _iv, _head));
  return out;
}

bool _same(List<int> a, List<int> b) {
  var d = a.length ^ b.length;
  for (var i = 0; i < min(a.length, b.length); i++) {
    d |= a[i] ^ b[i];
  }
  return d == 0;
}
