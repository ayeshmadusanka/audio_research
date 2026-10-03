import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// The on-disk format used by the app.
///
/// Audio is treated as bytes, padded into a matrix, XORed with a key-derived
/// stream, then rotated by rows and columns. Every operation has an exact
/// inverse, so the original bytes (including the file header) are restored.
class AudioCipher {
  static const int _version = 2;
  static const int _legacyVersion = 1;
  static const int _columns = 64;
  static const int _nonceLength = 16;
  static const int _digestLength = 32;
  static const List<int> _magic = <int>[0x41, 0x45, 0x4e, 0x43]; // AENC

  static Uint8List encrypt({
    required Uint8List input,
    required String key,
    required String originalName,
  }) {
    _validateKey(key);

    final nonce = Uint8List.fromList(
      List<int>.generate(
        _nonceLength,
        (_) => math.Random.secure().nextInt(256),
      ),
    );
    final keyBytes = Uint8List.fromList(utf8.encode(key));
    final seed = _deriveSeed(keyBytes, nonce);
    final rows = math.max(1, (input.length + _columns - 1) ~/ _columns);
    final matrix = Uint8List(rows * _columns);
    matrix.setRange(0, input.length, input);

    _xorWithStream(matrix, seed);
    _rotateRowsRight(matrix, rows, seed);
    _rotateColumnsDown(matrix, rows, seed);

    final nameBytes = Uint8List.fromList(utf8.encode(_safeName(originalName)));
    if (nameBytes.length > 0xffff) {
      throw const AudioCipherException('The file name is too long.');
    }
    _xorWithStream(nameBytes, _deriveNameSeed(keyBytes, nonce));

    final headerLength = 4 + 1 + 2 + 4 + 8 + 2 + _nonceLength + _digestLength;
    final result =
        BytesBuilder(copy: false)
          ..add(_magic)
          ..addByte(_version)
          ..add(_u16(_columns))
          ..add(_u32(rows))
          ..add(_u64(input.length))
          ..add(_u16(nameBytes.length))
          ..add(nonce)
          ..add(sha256.convert(input).bytes)
          ..add(nameBytes)
          ..add(matrix);

    assert(result.length == headerLength + nameBytes.length + matrix.length);
    return result.takeBytes();
  }

  static DecryptedAudio decrypt({
    required Uint8List encrypted,
    required String key,
  }) {
    _validateKey(key);
    final reader = _ByteReader(encrypted);

    if (!_sameBytes(reader.read(4), _magic)) {
      throw const AudioCipherException(
        'This is not a valid encrypted audio file.',
      );
    }
    final version = reader.readByte();
    if (version != _version && version != _legacyVersion) {
      throw const AudioCipherException(
        'This file uses an unsupported version.',
      );
    }

    final columns = reader.readU16();
    final rows = reader.readU32();
    final originalLength = reader.readU64();
    final nameLength = reader.readU16();
    final nonce = reader.read(_nonceLength);
    final expectedDigest = reader.read(_digestLength);
    final nameBytes = reader.read(nameLength);
    final matrix = reader.readRemaining();

    if (columns != _columns || rows == 0 || originalLength > 0x1fffffffffffff) {
      throw const AudioCipherException('The file metadata is invalid.');
    }
    if (matrix.length != rows * columns || originalLength > matrix.length) {
      throw const AudioCipherException('The encrypted data is incomplete.');
    }

    final keyBytes = Uint8List.fromList(utf8.encode(key));
    if (version == _version) {
      _xorWithStream(nameBytes, _deriveNameSeed(keyBytes, nonce));
    }
    final name = utf8.decode(nameBytes, allowMalformed: true);
    final seed = _deriveSeed(keyBytes, nonce);
    _rotateColumnsUp(matrix, rows, columns, seed);
    _rotateRowsLeft(matrix, rows, columns, seed);
    _xorWithStream(matrix, seed);

    final plain = Uint8List.fromList(matrix.sublist(0, originalLength));
    if (!_sameBytes(sha256.convert(plain).bytes, expectedDigest)) {
      throw const AudioCipherException(
        'The key is incorrect or the encrypted file is damaged.',
      );
    }
    return DecryptedAudio(bytes: plain, originalName: _safeName(name));
  }

  /// Returns a random-looking filename for an encrypted payload.
  ///
  /// The nonce is public by design and does not reveal the original filename.
  static String encryptedFileName(Uint8List encrypted) {
    const nonceOffset = 4 + 1 + 2 + 4 + 8 + 2;
    if (encrypted.length < nonceOffset + _nonceLength) {
      throw const AudioCipherException('The encrypted file is incomplete.');
    }
    final nonce = encrypted.sublist(nonceOffset, nonceOffset + _nonceLength);
    final token =
        nonce.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '$token.aenc';
  }

  static void _validateKey(String key) {
    if (key.trim().length < 4) {
      throw const AudioCipherException('Use a key with at least 4 characters.');
    }
  }

  static String _safeName(String name) {
    final normalized = name.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    return normalized.isEmpty ? 'audio-file' : normalized;
  }

  static Uint8List _deriveSeed(Uint8List key, Uint8List nonce) {
    return Uint8List.fromList(sha256.convert(<int>[...key, ...nonce]).bytes);
  }

  static Uint8List _deriveNameSeed(Uint8List key, Uint8List nonce) {
    return Uint8List.fromList(
      sha256.convert(<int>[...key, ...nonce, 0x6e, 0x61, 0x6d, 0x65]).bytes,
    );
  }

  static void _xorWithStream(Uint8List data, Uint8List seed) {
    for (
      var offset = 0, counter = 0;
      offset < data.length;
      offset += 32, counter++
    ) {
      final stream = sha256.convert(<int>[...seed, ..._u64(counter)]).bytes;
      final length = math.min(32, data.length - offset);
      for (var index = 0; index < length; index++) {
        data[offset + index] ^= stream[index];
      }
    }
  }

  static int _rowShift(Uint8List seed, int row, int columns) =>
      (seed[(row + 2) % seed.length] +
          seed[(row * 7 + 13) % seed.length] +
          row * 11) %
      columns;

  static int _columnShift(Uint8List seed, int column, int rows) =>
      (seed[(column + 17) % seed.length] +
          seed[(column * 5 + 3) % seed.length] +
          column * 19) %
      rows;

  static void _rotateRowsRight(Uint8List data, int rows, Uint8List seed) {
    _rotateRowsRightWithColumns(data, rows, _columns, seed);
  }

  static void _rotateRowsRightWithColumns(
    Uint8List data,
    int rows,
    int columns,
    Uint8List seed,
  ) {
    for (var row = 0; row < rows; row++) {
      final shift = _rowShift(seed, row, columns);
      if (shift == 0) continue;
      final start = row * columns;
      final copy = Uint8List(columns);
      for (var column = 0; column < columns; column++) {
        copy[(column + shift) % columns] = data[start + column];
      }
      data.setRange(start, start + columns, copy);
    }
  }

  static void _rotateRowsLeft(
    Uint8List data,
    int rows,
    int columns,
    Uint8List seed,
  ) {
    for (var row = 0; row < rows; row++) {
      final shift = _rowShift(seed, row, columns);
      if (shift == 0) continue;
      final start = row * columns;
      final copy = Uint8List(columns);
      for (var column = 0; column < columns; column++) {
        copy[column] = data[start + (column + shift) % columns];
      }
      data.setRange(start, start + columns, copy);
    }
  }

  static void _rotateColumnsDown(Uint8List data, int rows, Uint8List seed) {
    for (var column = 0; column < _columns; column++) {
      final shift = _columnShift(seed, column, rows);
      if (shift == 0) continue;
      final copy = Uint8List(rows);
      for (var row = 0; row < rows; row++) {
        copy[(row + shift) % rows] = data[row * _columns + column];
      }
      for (var row = 0; row < rows; row++) {
        data[row * _columns + column] = copy[row];
      }
    }
  }

  static void _rotateColumnsUp(
    Uint8List data,
    int rows,
    int columns,
    Uint8List seed,
  ) {
    for (var column = 0; column < columns; column++) {
      final shift = _columnShift(seed, column, rows);
      if (shift == 0) continue;
      final copy = Uint8List(rows);
      for (var row = 0; row < rows; row++) {
        copy[row] = data[((row + shift) % rows) * columns + column];
      }
      for (var row = 0; row < rows; row++) {
        data[row * columns + column] = copy[row];
      }
    }
  }

  static List<int> _u16(int value) => <int>[(value >> 8) & 0xff, value & 0xff];

  static List<int> _u32(int value) => <int>[
    (value >> 24) & 0xff,
    (value >> 16) & 0xff,
    (value >> 8) & 0xff,
    value & 0xff,
  ];

  static List<int> _u64(int value) => <int>[
    (value >> 56) & 0xff,
    (value >> 48) & 0xff,
    (value >> 40) & 0xff,
    (value >> 32) & 0xff,
    (value >> 24) & 0xff,
    (value >> 16) & 0xff,
    (value >> 8) & 0xff,
    value & 0xff,
  ];

  static bool _sameBytes(List<int> first, List<int> second) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      if (first[index] != second[index]) return false;
    }
    return true;
  }
}

class DecryptedAudio {
  const DecryptedAudio({required this.bytes, required this.originalName});

  final Uint8List bytes;
  final String originalName;
}

class AudioCipherException implements Exception {
  const AudioCipherException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _ByteReader {
  _ByteReader(this.bytes);

  final Uint8List bytes;
  int offset = 0;

  int readByte() {
    _require(1);
    return bytes[offset++];
  }

  Uint8List read(int length) {
    _require(length);
    final value = Uint8List.fromList(bytes.sublist(offset, offset + length));
    offset += length;
    return value;
  }

  int readU16() => _readNumber(2);
  int readU32() => _readNumber(4);
  int readU64() => _readNumber(8);

  Uint8List readRemaining() => read(bytes.length - offset);

  int _readNumber(int length) {
    var value = 0;
    for (final byte in read(length)) {
      value = (value << 8) | byte;
    }
    return value;
  }

  void _require(int length) {
    if (length < 0 || offset + length > bytes.length) {
      throw const AudioCipherException('The encrypted file is incomplete.');
    }
  }
}
