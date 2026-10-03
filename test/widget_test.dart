import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:audio_research/main.dart';

void main() {
  testWidgets('shows the audio encryption workflow', (tester) async {
    await tester.pumpWidget(const AudioVaultApp());

    expect(
      Theme.of(
        tester.element(find.text('Encrypt')),
      ).textTheme.bodyMedium?.fontFamily,
      startsWith('Lora'),
    );
    expect(find.text('Private audio, kept local.'), findsNothing);
    expect(find.text('AUDIO VAULT'), findsNothing);
    expect(find.byIcon(Icons.graphic_eq_rounded), findsNothing);
    expect(find.byIcon(Icons.cloud_off_rounded), findsNothing);
    expect(find.text('HOW IT WORKS'), findsNothing);
    expect(find.text('Choose an Audio Vault file'), findsNothing);
    expect(find.text('Encrypt and save'), findsOneWidget);
    expect(
      find.text('The key is used only in memory and is never saved.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Decrypt'));
    await tester.pump();
    expect(find.text('Decrypt and save'), findsOneWidget);
    expect(find.text('Select an .aenc file'), findsOneWidget);
  });
}
