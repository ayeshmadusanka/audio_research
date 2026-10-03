import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'audio_cipher.dart';
import 'file_storage.dart';

void main() => runApp(const AudioVaultApp());

class AudioVaultApp extends StatelessWidget {
  const AudioVaultApp({super.key});

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xfff4f8fb);
    const cyan = Color(0xff006b66);
    final textTheme = GoogleFonts.loraTextTheme(
      const TextTheme(
        headlineMedium: TextStyle(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.8,
        ),
        titleLarge: TextStyle(fontWeight: FontWeight.w700),
        titleMedium: TextStyle(fontWeight: FontWeight.w700),
        bodyMedium: TextStyle(color: Color(0xff4d626e), height: 1.4),
      ),
    );
    return MaterialApp(
      title: 'Audio Encryption',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: ink,
        colorScheme: ColorScheme.fromSeed(
          seedColor: cyan,
          brightness: Brightness.light,
          surface: Colors.white,
        ),
        cardTheme: const CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
        ),
        inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: Color(0xfff4f8fa),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
            borderSide: BorderSide(color: Color(0xffc9d7de)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
            borderSide: BorderSide(color: Color(0xffc9d7de)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
            borderSide: BorderSide(color: cyan, width: 1.4),
          ),
          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Color(0xff263a4b),
        ),
        textTheme: textTheme,
      ),
      home: const VaultHomePage(),
    );
  }
}

enum VaultMode { encrypt, decrypt }

class VaultHomePage extends StatefulWidget {
  const VaultHomePage({super.key});

  @override
  State<VaultHomePage> createState() => _VaultHomePageState();
}

class _VaultHomePageState extends State<VaultHomePage> {
  final _keyController = TextEditingController();
  VaultMode _mode = VaultMode.encrypt;
  PlatformFile? _selectedFile;
  bool _busy = false;
  bool _obscureKey = true;
  String? _status;
  bool _statusIsError = false;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: _mode == VaultMode.encrypt ? FileType.audio : FileType.any,
        allowMultiple: false,
        withData: kIsWeb,
      );
      if (!mounted || result == null || result.files.isEmpty) return;
      final file = result.files.single;
      if (file.path == null && file.bytes == null) {
        _showMessage(
          'This file could not be accessed on this device.',
          error: true,
        );
        return;
      }
      setState(() {
        _selectedFile = file;
        _status = null;
        _statusIsError = false;
      });
    } catch (error) {
      _showMessage('Could not open the file picker: $error', error: true);
    }
  }

  Future<void> _processFile() async {
    final selected = _selectedFile;
    final key = _keyController.text;
    if (selected == null || (selected.path == null && selected.bytes == null)) {
      _showMessage('Choose a file first.', error: true);
      return;
    }
    if (key.trim().length < 4) {
      _showMessage('Use a key with at least 4 characters.', error: true);
      return;
    }

    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });

    try {
      final input = await vaultFileStore.read(selected);
      late Uint8List output;
      late String outputName;
      if (_mode == VaultMode.encrypt) {
        output = AudioCipher.encrypt(
          input: input,
          key: key,
          originalName: selected.name,
        );
        outputName = AudioCipher.encryptedFileName(output);
      } else {
        final decrypted = AudioCipher.decrypt(encrypted: input, key: key);
        output = decrypted.bytes;
        outputName = decrypted.originalName;
      }

      final savedPath = await vaultFileStore.save(
        output,
        outputName,
        encrypted: _mode == VaultMode.encrypt,
      );
      if (!mounted) return;
      setState(() {
        _status =
            savedPath == null
                ? 'Save cancelled. Nothing was changed.'
                : _mode == VaultMode.encrypt
                ? 'Encrypted and saved locally as $outputName.'
                : 'Decrypted and saved locally as $outputName.';
        _statusIsError = false;
      });
    } on AudioCipherException catch (error) {
      _showMessage(error.message, error: true);
    } catch (error) {
      _showMessage('The operation could not be completed: $error', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message, {required bool error}) {
    if (!mounted) return;
    setState(() {
      _status = message;
      _statusIsError = error;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _changeMode(VaultMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _selectedFile = null;
      _status = null;
      _statusIsError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontal = constraints.maxWidth < 600 ? 20.0 : 32.0;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(horizontal, 28, horizontal, 36),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildModeSelector(),
                      const SizedBox(height: 18),
                      _buildFileCard(theme),
                      const SizedBox(height: 14),
                      _buildKeyCard(theme),
                      const SizedBox(height: 18),
                      _buildAction(),
                      if (_status != null) ...[
                        const SizedBox(height: 18),
                        _StatusBanner(message: _status!, error: _statusIsError),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildModeSelector() {
    return SegmentedButton<VaultMode>(
      expandedInsets: EdgeInsets.zero,
      segments: const [
        ButtonSegment<VaultMode>(
          value: VaultMode.encrypt,
          icon: Icon(Icons.lock_outline_rounded),
          label: Text('Encrypt'),
        ),
        ButtonSegment<VaultMode>(
          value: VaultMode.decrypt,
          icon: Icon(Icons.lock_open_rounded),
          label: Text('Decrypt'),
        ),
      ],
      selected: <VaultMode>{_mode},
      onSelectionChanged: (selection) => _changeMode(selection.first),
    );
  }

  Widget _buildFileCard(ThemeData theme) {
    final selected = _selectedFile;
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepLabel(number: '01', title: 'Choose a file'),
          const SizedBox(height: 14),
          InkWell(
            onTap: _busy ? null : _pickFile,
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xfff4f8fa),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color:
                      selected == null
                          ? const Color(0xffc9d7de)
                          : theme.colorScheme.primary.withValues(alpha: 0.65),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      selected == null
                          ? Icons.upload_file_rounded
                          : Icons.audio_file_rounded,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child:
                        selected == null
                            ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _mode == VaultMode.encrypt
                                      ? 'Select an audio file'
                                      : 'Select an .aenc file',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _mode == VaultMode.encrypt
                                      ? 'MP3, WAV, M4A, FLAC and more'
                                      : 'Choose an encrypted file',
                                ),
                              ],
                            )
                            : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  selected.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(_formatBytes(selected.size)),
                              ],
                            ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.black38,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKeyCard(ThemeData theme) {
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepLabel(number: '02', title: 'Enter your key'),
          const SizedBox(height: 14),
          TextField(
            controller: _keyController,
            enabled: !_busy,
            obscureText: _obscureKey,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              hintText: 'A key you will remember',
              prefixIcon: const Icon(Icons.key_rounded),
              suffixIcon: IconButton(
                tooltip: _obscureKey ? 'Show key' : 'Hide key',
                onPressed: () => setState(() => _obscureKey = !_obscureKey),
                icon: Icon(
                  _obscureKey
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 15,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'The key is used only in memory and is never saved.',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAction() {
    final label =
        _mode == VaultMode.encrypt ? 'Encrypt and save' : 'Decrypt and save';
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: FilledButton.icon(
        onPressed: _busy ? null : _processFile,
        icon:
            _busy
                ? const SizedBox(
                  width: 19,
                  height: 19,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                )
                : Icon(
                  _mode == VaultMode.encrypt
                      ? Icons.lock_rounded
                      : Icons.lock_open_rounded,
                ),
        label: Text(_busy ? 'Working locally…' : label),
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xffd8e2e8)),
      ),
      child: Padding(padding: const EdgeInsets.all(18), child: child),
    );
  }
}

class _StepLabel extends StatelessWidget {
  const _StepLabel({required this.number, required this.title});

  final String number;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          number,
          style: const TextStyle(
            color: Color(0xff006b66),
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(width: 10),
        Text(title, style: Theme.of(context).textTheme.titleMedium),
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.message, required this.error});

  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final color = error ? const Color(0xffba1a1a) : const Color(0xff006b66);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            error
                ? Icons.error_outline_rounded
                : Icons.check_circle_outline_rounded,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: TextStyle(color: color, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
