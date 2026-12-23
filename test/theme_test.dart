import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/core/theme.dart';
import 'package:mnemo_app/ui/widgets/common.dart';

void main() {
  testWidgets('les filtres restent lisibles, sélectionnés ou non', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildMnemoTheme(),
        home: Scaffold(
          body: Column(
            children: [
              ChoiceChip(
                label: const Text('Toutes'),
                selected: true,
                onSelected: (_) {},
              ),
              ChoiceChip(
                label: const Text('Cartes'),
                selected: false,
                onSelected: (_) {},
              ),
            ],
          ),
        ),
      ),
    );

    Color? colorOf(String label) => tester
        .renderObject<RenderParagraph>(find.text(label))
        .text
        .style
        ?.color;

    expect(colorOf('Toutes'), MnemoColors.primaryDark);
    expect(colorOf('Cartes'), MnemoColors.text);
  });

  testWidgets('le mode sombre garde un texte lisible sur son fond', (tester) async {
    addTearDown(() => MnemoColors.apply(Brightness.light));

    final theme = buildMnemoTheme(Brightness.dark);
    expect(theme.brightness, Brightness.dark);
    expect(MnemoColors.isDark, isTrue);
    expect(theme.scaffoldBackgroundColor, MnemoPalette.dark.background);
    expect(
      MnemoColors.text.computeLuminance(),
      greaterThan(MnemoColors.background.computeLuminance()),
    );
    expect(
      MnemoColors.onPrimary.computeLuminance(),
      lessThan(MnemoColors.primary.computeLuminance()),
    );
  });

  testWidgets('un widget const se redessine quand on bascule clair/sombre', (tester) async {
    addTearDown(() => MnemoColors.apply(Brightness.light));

    Widget app(Brightness brightness) => MaterialApp(
          theme: buildMnemoTheme(brightness),
          home: const Scaffold(body: Center(child: MnemoMark())),
        );

    Color? markColor() {
      final container = tester.widget<Container>(
        find.descendant(of: find.byType(MnemoMark), matching: find.byType(Container)),
      );
      return (container.decoration! as BoxDecoration).color;
    }

    await tester.pumpWidget(app(Brightness.light));
    expect(markColor(), MnemoPalette.light.brandStart);

    await tester.pumpWidget(app(Brightness.dark));
    await tester.pumpAndSettle();
    expect(markColor(), MnemoPalette.dark.brandStart);
  });
}
