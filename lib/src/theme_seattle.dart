// Copyright 2020, the Flutter project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

part of 'shared_theme.dart';

final class ThemeSeattle extends SharedTheme {
  static const backgroundAsset = 'asset/seattle.jpg';
  static const _backgroundImage = AssetImage(backgroundAsset);

  @override
  String get name => 'Seattle';

  @override
  FoleyTheme get foleyTheme => FoleyTheme.glass;

  const ThemeSeattle();

  @override
  ImageProvider get backgroundImage => _backgroundImage;

  @override
  Color get puzzleThemeBackground => const Color.fromARGB(153, 90, 135, 170);

  @override
  Color get puzzleBackgroundColor => Colors.white70;

  @override
  Color get puzzleAccentColor => const Color(0xFF000579);

  @override
  RoundedRectangleBorder puzzleBorder(bool small) =>
      const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(1)),
      );

  @override
  EdgeInsetsGeometry tilePadding(PuzzleProxy puzzle) =>
      puzzle.solved ? const EdgeInsets.all(1) : const EdgeInsets.all(4);

  @override
  Widget tileButton(int i, PuzzleProxy puzzle, bool small) {
    if (i == puzzle.tileCount && !puzzle.solved) {
      assert(puzzle.solved);
    }

    final decorationImage = DecorationImagePlus(
      puzzleWidth: puzzle.width,
      puzzleHeight: puzzle.height,
      pieceIndex: i,
      fit: .cover,
      image: _backgroundImage,
    );

    final correctPosition = puzzle.isCorrectPosition(i);
    final content = createInk(
      puzzle.solved
          ? const Center()
          : Container(
              decoration: ShapeDecoration(
                shape: const CircleBorder(),
                color: correctPosition ? Colors.black38 : Colors.white54,
              ),
              alignment: .center,
              child: Text(
                (i + 1).toString(),
                style: TextStyle(
                  fontWeight: .normal,
                  color: correctPosition ? Colors.white : Colors.black,
                  fontSize: small ? 25 : 42,
                ),
              ),
            ),
      image: decorationImage,
      padding: EdgeInsets.all(small ? 20 : 32),
    );

    return createButton(puzzle, small, i, content);
  }
}
