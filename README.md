# Audio Vault

A local-only Flutter app for reversible audio-file encryption.

## What it does

- Picks an audio file from the device in **Encrypt** mode.
- Arranges its bytes into a 64-column matrix.
- Derives row and column rotations plus a byte stream from the user key.
- Saves a random-looking `.aenc` file locally and stores the encrypted original filename and integrity digest inside it.
- Reverses the exact byte transformation in **Decrypt** mode with the same key.
- Works on native Flutter targets and the web target; no upload, account, or server is used.

The key is never written to disk. A wrong key or damaged vault file is rejected.

## Run it

```bash
flutter pub get
flutter run
```

## Verify it

```bash
flutter analyze
flutter test
flutter build web
```

This is a custom reversible byte transformation designed around the requested matrix row/column operations. For high-security production use, replace the cipher core with a standard audited authenticated-encryption implementation while retaining the matrix layer as a separate format step.
