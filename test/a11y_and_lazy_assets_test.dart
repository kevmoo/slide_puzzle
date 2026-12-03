// Copyright 2026, the Flutter project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:slide_puzzle/main.dart';
import 'package:slide_puzzle/src/shared_theme.dart';
import 'package:slide_puzzle/src/sound/foley_sound.dart';
import 'package:slide_puzzle/src/version_info.dart';
import 'package:slide_puzzle/src/widgets/build_info_badge.dart';
import 'package:slide_puzzle/src/widgets/decoration_image_plus.dart';

final class _SupportedSoundSink implements SoundEffectSink {
  @override
  bool get isSupported => true;

  @override
  void play(
    FoleyCue cue, {
    double pitch = 0,
    double volume = 1,
    double pan = 0,
  }) {}

  @override
  void setMuted(bool muted) {}

  @override
  void setTheme(FoleyTheme theme) {}
}

double _srgbChannelToLinear(double channel) => channel <= 0.04045
    ? channel / 12.92
    : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

double _relativeLuminance(Color color) =>
    0.2126 * _srgbChannelToLinear(color.r) +
    0.7152 * _srgbChannelToLinear(color.g) +
    0.0722 * _srgbChannelToLinear(color.b);

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

List<SemanticsNode> _collectSemanticsNodes(SemanticsNode root) {
  final nodes = <SemanticsNode>[];
  void visit(SemanticsNode node) {
    nodes.add(node);
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(root);
  return nodes;
}

void main() {
  group('Toolbar IconButton and Checkbox semantics (PR-A11Y-10)', () {
    testWidgets(
      '4 toolbar IconButtons pass tooltip directly and expose button names',
      (WidgetTester tester) async {
        final semantics = tester.ensureSemantics();
        try {
          await tester.pumpWidget(PuzzleApp(soundSink: _SupportedSoundSink()));
          await tester.pumpAndSettle();

          final expectedButtons = <(IconData, String)>[
            (Icons.refresh, 'Reset'),
            (Icons.lightbulb_outline, 'Hint'),
            (Icons.auto_fix_high, 'Solve'),
            (Icons.volume_up, 'Mute sounds'),
          ];

          for (final (icon, expectedTooltip) in expectedButtons) {
            final buttonFinder = find.ancestor(
              of: find.byIcon(icon),
              matching: find.byType(IconButton),
            );
            expect(buttonFinder, findsOneWidget);

            final button = tester.widget<IconButton>(buttonFinder);
            expect(button.tooltip, expectedTooltip);

            // Ensure there is no redundant outer Tooltip wrapping IconButton.
            expect(
              find.ancestor(of: buttonFinder, matching: find.byType(Tooltip)),
              findsNothing,
              reason:
                  '$expectedTooltip IconButton should not have an outer '
                  'Tooltip',
            );

            final data = tester.getSemantics(buttonFinder).getSemanticsData();
            expect(data.flagsCollection.isButton, isTrue);
            expect(
              data.tooltip.isNotEmpty ? data.tooltip : data.label,
              expectedTooltip,
            );
          }

          // Toggle mute and verify dynamic accessible tooltip updates.
          await tester.tap(find.byIcon(Icons.volume_up), warnIfMissed: false);
          await tester.pump();
          final unmuteFinder = find.ancestor(
            of: find.byIcon(Icons.volume_off),
            matching: find.byType(IconButton),
          );
          expect(
            tester.widget<IconButton>(unmuteFinder).tooltip,
            'Unmute sounds',
          );
          expect(
            tester.getSemantics(unmuteFinder).getSemanticsData().tooltip,
            'Unmute sounds',
          );

          // Auto play Checkbox also exposes a clean semantic label.
          final checkboxFinder = find.byType(Checkbox);
          final checkboxData = tester
              .getSemantics(checkboxFinder)
              .getSemanticsData();
          expect(checkboxData.label, 'Auto play');
          expect(checkboxData.tooltip, isEmpty);
        } finally {
          semantics.dispose();
        }
      },
    );
  });

  group('Semantic heading (PR-A11Y-04)', () {
    testWidgets('exposes level-1 Slide Puzzle heading in semantics tree', (
      WidgetTester tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(const PuzzleApp());
        await tester.pumpAndSettle();

        final root = tester.getSemantics(find.byType(PuzzleApp));
        final headings = _collectSemanticsNodes(root).where((node) {
          final data = node.getSemanticsData();
          return data.flagsCollection.isHeader && data.headingLevel == 1;
        }).toList();

        expect(headings, hasLength(1));
        final headingData = headings.single.getSemanticsData();
        expect(headingData.label, 'Slide Puzzle');
        expect(headings.single.rect.isEmpty, isFalse);
      } finally {
        semantics.dispose();
      }
    });
  });

  group('Lazy Seattle image mounting (PR-NET-03)', () {
    testWidgets(
      'does not mount seattle.jpg until user selects the SEATTLE theme',
      (WidgetTester tester) async {
        await tester.pumpWidget(const PuzzleApp());
        await tester.pumpAndSettle();

        // Cold boot on SIMPLE: neither background Image nor tile images exist.
        expect(find.byType(Image), findsNothing);
        expect(
          tester.widgetList<Ink>(find.byType(Ink)).any((ink) {
            final box = ink.decoration as BoxDecoration?;
            return box?.image is DecorationImagePlus;
          }),
          isFalse,
        );

        // Switching to PLASTER still avoids mounting Seattle's image.
        await tester.tap(find.text('PLASTER'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.byType(Image), findsNothing);

        // Switching to SEATTLE mounts the background image on demand.
        await tester.tap(find.text('SEATTLE'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.byType(Image), findsOneWidget);

        final bgImage = tester.widget<Image>(find.byType(Image));
        expect(bgImage.image, const AssetImage(ThemeSeattle.backgroundAsset));
        expect(bgImage.excludeFromSemantics, isTrue);
      },
    );
  });

  group('ThemePlaster WCAG AA contrast', () {
    test('accent terracotta meets WCAG AA contrast on cream and white', () {
      const plaster = ThemePlaster();

      final accentOnCream = _contrastRatio(
        plaster.puzzleAccentColor,
        plaster.puzzleBackgroundColor,
      );
      expect(
        accentOnCream,
        greaterThanOrEqualTo(4.5),
        reason:
            'Plaster accent must reach >= 4.5:1 for text (>= 3.0:1 UI) '
            'against #F8F4E9, got ${accentOnCream.toStringAsFixed(2)}:1',
      );

      final whiteOnAccent = _contrastRatio(
        Colors.white,
        plaster.puzzleAccentColor,
      );
      expect(
        whiteOnAccent,
        greaterThanOrEqualTo(4.5),
        reason:
            'White text on Plaster terracotta must reach >= 4.5:1, '
            'got ${whiteOnAccent.toStringAsFixed(2)}:1',
      );
    });
  });

  group('BuildInfoBadge accessibility (PR-A11Y-11)', () {
    const sampleInfo = VersionInfo(
      flutterVersion: '3.44.0',
      commitSha: 'abcdef1234567890',
      shortSha: 'abcdef1',
      commitUrl:
          'https://github.com/kevmoo/slide_puzzle/commit/abcdef1234567890',
    );

    testWidgets(
      'meets >= 24x24 hit target, >= 4.5:1 contrast, link role, and focus ring',
      (WidgetTester tester) async {
        final semantics = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                backgroundColor: Colors.white,
                body: Center(
                  child: BuildInfoBadge(
                    versionInfoFuture: Future<VersionInfo?>.value(sampleInfo),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final linkFinder = find.byType(InkWell);
          expect(linkFinder, findsOneWidget);

          // WCAG 2.5.8 minimum hit target size >= 24x24 CSS px.
          final linkSize = tester.getSize(linkFinder);
          expect(linkSize.width, greaterThanOrEqualTo(24));
          expect(linkSize.height, greaterThanOrEqualTo(24));

          // Semantics exposes link role, URL, and accessible label.
          final linkSemantics = tester
              .getSemantics(linkFinder)
              .getSemanticsData();
          expect(linkSemantics.flagsCollection.isLink, isTrue);
          expect(linkSemantics.linkUrl, Uri.parse(sampleInfo.commitUrl));
          expect(linkSemantics.label, sampleInfo.shortSha);

          // WCAG 1.4.3 text contrast >= 4.5:1 over worst-case white backdrop.
          final badgeMaterial = tester.widget<Material>(
            find
                .descendant(
                  of: find.byType(BuildInfoBadge),
                  matching: find.byType(Material),
                )
                .first,
          );
          final effectiveBg = Color.alphaBlend(
            badgeMaterial.color!,
            Colors.white,
          );
          final versionText = tester.widget<Text>(find.text('3.44.0 • '));
          final versionFg = Color.alphaBlend(
            versionText.style!.color!,
            effectiveBg,
          );
          expect(
            _contrastRatio(versionFg, effectiveBg),
            greaterThanOrEqualTo(4.5),
          );

          // Keyboard focus paints an immediate high-contrast white focus ring.
          final linkDecoratedBoxFinder = find.descendant(
            of: linkFinder,
            matching: find.byType(DecoratedBox),
          );
          final unfocusedBox = tester.widget<DecoratedBox>(
            linkDecoratedBoxFinder,
          );
          expect((unfocusedBox.decoration as BoxDecoration).border, isNull);

          final focusNode = Focus.of(
            tester.element(find.text(sampleInfo.shortSha)),
          );
          focusNode.requestFocus();
          await tester.pump();
          await tester.pump();

          final focusedBox = tester.widget<DecoratedBox>(
            linkDecoratedBoxFinder,
          );
          final focusBorder = (focusedBox.decoration as BoxDecoration).border;
          expect(focusBorder, isNotNull);
          expect(
            _contrastRatio(Colors.white, effectiveBg),
            greaterThanOrEqualTo(3.0),
          );
        } finally {
          semantics.dispose();
        }
      },
    );
  });

  group('Keyboard focus indicators (PR-A11Y-07 / PR-A11Y-08)', () {
    testWidgets(
      'focusing tabs, tiles, and toolbar controls renders focus rings',
      (WidgetTester tester) async {
        await tester.pumpWidget(PuzzleApp(soundSink: _SupportedSoundSink()));
        await tester.pumpAndSettle();

        // 1. Theme tab focus ring.
        final simpleTabText = find.text('SIMPLE');
        final tabDecoratedFinder = find.ancestor(
          of: simpleTabText,
          matching: find.byType(DecoratedBox),
        );
        final unfocusedTabDecor =
            tester.widget<DecoratedBox>(tabDecoratedFinder.first).decoration
                as BoxDecoration;
        expect(unfocusedTabDecor.border, isNull);

        Focus.of(tester.element(simpleTabText)).requestFocus();
        await tester.pump();
        await tester.pump();

        final focusedTabDecor =
            tester.widget<DecoratedBox>(tabDecoratedFinder.first).decoration
                as BoxDecoration;
        expect(focusedTabDecor.border, isNotNull);

        // 2. Puzzle tile focus ring (dual-ring CustomPaint foregroundPainter).
        final firstTileFinder = find.byType(ElevatedButton).first;
        final tileCustomPaintBefore = find.descendant(
          of: firstTileFinder,
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.foregroundPainter != null,
          ),
        );
        expect(tileCustomPaintBefore, findsNothing);

        Focus.of(
          tester.element(
            find.descendant(of: firstTileFinder, matching: find.byType(Text)),
          ),
        ).requestFocus();
        await tester.pump();
        await tester.pump();

        final tileCustomPaintAfter = find.descendant(
          of: firstTileFinder,
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.foregroundPainter != null,
          ),
        );
        expect(tileCustomPaintAfter, findsOneWidget);

        // 3. Toolbar IconButton focus ring.
        final resetButtonFinder = find.ancestor(
          of: find.byIcon(Icons.refresh),
          matching: find.byType(IconButton),
        );
        Focus.of(tester.element(find.byIcon(Icons.refresh))).requestFocus();
        await tester.pump();
        await tester.pump();

        final resetFocusRing = find.descendant(
          of: resetButtonFinder,
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.position == DecorationPosition.foreground &&
                w.decoration is ShapeDecoration,
          ),
        );
        expect(resetFocusRing, findsOneWidget);

        // 4. Auto play Checkbox focus ring.
        final checkboxFinder = find.byType(Checkbox);
        final checkboxDecorFinder = find.ancestor(
          of: checkboxFinder,
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.position == DecorationPosition.foreground,
          ),
        );
        expect(
          tester.widget<DecoratedBox>(checkboxDecorFinder.first).decoration,
          isA<BoxDecoration>(),
        );

        final checkboxNode = Focus.of(
          tester.element(
            find
                .descendant(
                  of: checkboxFinder,
                  matching: find.byType(GestureDetector),
                )
                .first,
          ),
        );
        checkboxNode.requestFocus();
        await tester.pump();
        await tester.pump();

        expect(
          tester.widget<DecoratedBox>(checkboxDecorFinder.first).decoration,
          isA<ShapeDecoration>(),
        );

        // 5. Verify tile focus rings render cleanly on SEATTLE and PLASTER.
        for (final tabName in ['SEATTLE', 'PLASTER']) {
          await tester.tap(find.text(tabName), warnIfMissed: false);
          await tester.pumpAndSettle();

          final tile = find.byType(ElevatedButton).first;
          Focus.of(
            tester.element(
              find.descendant(of: tile, matching: find.byType(Text)).first,
            ),
          ).requestFocus();
          await tester.pump();
          await tester.pump();

          expect(
            find.descendant(
              of: tile,
              matching: find.byWidgetPredicate(
                (w) => w is CustomPaint && w.foregroundPainter != null,
              ),
            ),
            findsOneWidget,
            reason: 'Expected focus ring painter on $tabName tile',
          );
        }
      },
    );
  });
}
