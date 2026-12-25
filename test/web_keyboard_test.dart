import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';

void main() {
  testWidgets('los botones compartidos se usan con Tab, Enter y Espacio',
      (tester) async {
    final pressed = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          WebButton(label: 'a', onPressed: () => pressed.add('a')),
          WebButton(
              label: 'x', enabled: false, onPressed: () => pressed.add('x')),
          WebPrimaryButton(label: 'b', onPressed: () => pressed.add('b')),
          WebIconButton(
              icon: Icons.add, tooltip: 'c', onPressed: () => pressed.add('c')),
          WebSegmentedControl<int>(
            segments: const [
              WebSegment(value: 1, label: 'uno'),
              WebSegment(value: 2, label: 'dos'),
            ],
            selected: 1,
            onChanged: (value) => pressed.add('$value'),
          ),
        ]),
      ),
    ));
    for (final key in [
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.space,
    ]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(key);
      await tester.pump();
    }
    // El desactivado se saltea, y el segmento ya elegido no cambia nada.
    expect(pressed, ['a', 'b', 'c', '2']);
  });
}
