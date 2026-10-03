import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:audio_research/audio_cipher.dart';

void main() {
  test('encrypts and decrypts exact bytes, including empty files', () {
    final input = Uint8List.fromList(
      List<int>.generate(5003, (index) => (index * 37) % 256),
    );
    final encrypted = AudioCipher.encrypt(
      input: input,
      key: 'correct horse',
      originalName: 'recording.wav',
    );

    expect(encrypted, isNot(containsAll(input)));
    expect(AudioCipher.encryptedFileName(encrypted), endsWith('.aenc'));
    expect(
      AudioCipher.encryptedFileName(encrypted),
      isNot(contains('recording')),
    );
    final result = AudioCipher.decrypt(
      encrypted: encrypted,
      key: 'correct horse',
    );

    expect(result.bytes, orderedEquals(input));
    expect(result.originalName, 'recording.wav');

    final empty = AudioCipher.encrypt(
      input: Uint8List(0),
      key: 'four keys',
      originalName: 'silence.mp3',
    );
    final emptyResult = AudioCipher.decrypt(encrypted: empty, key: 'four keys');
    expect(emptyResult.bytes, isEmpty);
  });

  test('rejects a wrong key and damaged data', () {
    final encrypted = AudioCipher.encrypt(
      input: Uint8List.fromList(<int>[1, 2, 3, 4, 5]),
      key: 'secret-key',
      originalName: 'clip.m4a',
    );

    expect(
      () => AudioCipher.decrypt(encrypted: encrypted, key: 'another-key'),
      throwsA(isA<AudioCipherException>()),
    );
    // Change the stored integrity digest.
    encrypted[37] ^= 0xff;
    expect(
      () => AudioCipher.decrypt(encrypted: encrypted, key: 'secret-key'),
      throwsA(isA<AudioCipherException>()),
    );
  });
}
