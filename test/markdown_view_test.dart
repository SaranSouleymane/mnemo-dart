import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/core/theme.dart';
import 'package:mnemo_app/ui/widgets/markdown_view.dart';

void main() {
  testWidgets('MarkdownView rend listes, gras, italique et retours à la ligne', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildMnemoTheme(),
        home: const Scaffold(
          body: MarkdownView(
            markdown:
                '1. Calculez **le débit**\n2. Expliquez la méthode\n\n'
                'Ligne une\nLigne deux avec *italique* et 2 * 3 * 4.',
            compact: true,
            baseStyle: TextStyle(fontSize: 13.5, height: 1.45),
          ),
        ),
      ),
    );

    final rich = tester.widgetList<RichText>(find.byType(RichText)).toList();
    final textes = rich.map((widget) => widget.text.toPlainText()).toList();
    expect(textes, contains('1.'));
    expect(textes, contains('Calculez le débit'));
    expect(textes, contains('2.'));
    expect(textes, contains('Expliquez la méthode'));
    expect(textes, contains('Ligne une\nLigne deux avec italique et 2 * 3 * 4.'));

    final spans = rich
        .expand((widget) => _flatten(widget.text))
        .where((span) => span.text != null)
        .toList();
    final gras = spans.firstWhere((span) => span.text == 'le débit');
    expect(gras.style?.fontWeight, FontWeight.w700);
    final italique = spans.firstWhere((span) => span.text == 'italique');
    expect(italique.style?.fontStyle, FontStyle.italic);
  });
}

Iterable<TextSpan> _flatten(InlineSpan span) sync* {
  if (span is! TextSpan) return;
  yield span;
  for (final child in span.children ?? const <InlineSpan>[]) {
    yield* _flatten(child);
  }
}
