// Copyright 2020, the Flutter project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:material_ui/material_ui.dart';

import 'core/puzzle_proxy.dart';
import 'puzzle_controls.dart';
import 'sound/foley_sound.dart';
import 'widgets/decoration_image_plus.dart';
import 'widgets/material_interior_alt.dart';

part 'theme_plaster.dart';
part 'theme_seattle.dart';
part 'theme_simple.dart';

final puzzleAnimationDuration = kThemeAnimationDuration * 3;

sealed class SharedTheme {
  const SharedTheme();

  String get name;

  FoleyTheme get foleyTheme;

  Color get puzzleThemeBackground;

  RoundedRectangleBorder puzzleBorder(bool small);

  Color get puzzleBackgroundColor;

  Color get puzzleAccentColor;

  ImageProvider? get backgroundImage => null;

  EdgeInsetsGeometry tilePadding(PuzzleProxy puzzle) => const EdgeInsets.all(6);

  Widget tileButton(int i, PuzzleProxy puzzle, bool small);

  Ink createInk(
    Widget child, {
    DecorationImage? image,
    EdgeInsetsGeometry? padding,
  }) => Ink(
    padding: padding,
    decoration: BoxDecoration(image: image),
    child: child,
  );

  Widget createButton(
    PuzzleProxy puzzle,
    bool small,
    int tileValue,
    Widget content, {
    Color? color,
    RoundedRectangleBorder? shape,
  }) {
    final effectiveShape = shape ?? puzzleBorder(small);
    final isLightTile = color != null && color.computeLuminance() > 0.4;
    final primaryFocusColor = isLightTile ? Colors.black : Colors.white;
    final secondaryFocusColor = isLightTile ? Colors.white : Colors.black;
    final hoverTint = isLightTile
        ? Colors.black.withValues(alpha: 0.06)
        : Colors.white.withValues(alpha: 0.08);
    final pressTint = isLightTile
        ? Colors.black.withValues(alpha: 0.12)
        : Colors.white.withValues(alpha: 0.16);

    return AnimatedContainer(
      duration: puzzleAnimationDuration,
      padding: tilePadding(puzzle),
      child: ElevatedButton(
        style:
            ElevatedButton.styleFrom(
              elevation: 4,
              animationDuration: puzzleAnimationDuration,
              shape: effectiveShape,
              padding: const EdgeInsets.symmetric(),
              backgroundColor: color,
            ).copyWith(
              overlayColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) return pressTint;
                if (states.contains(WidgetState.hovered)) return hoverTint;
                if (states.contains(WidgetState.focused)) {
                  return Colors.transparent;
                }
                return null;
              }),
              backgroundBuilder: (context, states, child) {
                if (!states.contains(WidgetState.focused)) {
                  return child ?? const SizedBox.shrink();
                }
                return CustomPaint(
                  foregroundPainter: _DualFocusRingPainter(
                    borderRadius: effectiveShape.borderRadius,
                    textDirection: Directionality.of(context),
                    outerColor: secondaryFocusColor,
                    innerColor: primaryFocusColor,
                    outerWidth: 2.5,
                    innerWidth: 4.0,
                  ),
                  child: child,
                );
              },
            ),
        clipBehavior: Clip.hardEdge,
        onPressed: () => puzzle.clickOrShake(tileValue),
        child: content,
      ),
    );
  }

  // Thought about using AnimatedContainer here, but it causes some weird
  // resizing behavior
  Widget styledWrapper(bool small, Widget child) => MaterialInterior(
    duration: puzzleAnimationDuration,
    shape: puzzleBorder(small),
    color: puzzleBackgroundColor,
    child: child,
  );

  TextStyle get _infoStyle =>
      TextStyle(color: puzzleAccentColor, fontWeight: .bold);

  ButtonStyle get _toolbarButtonStyle => ButtonStyle(
    overlayColor: _focusTransparentOverlay(puzzleAccentColor),
    backgroundBuilder: (context, states, child) {
      final content = child ?? const SizedBox.shrink();
      if (!states.contains(WidgetState.focused)) {
        return content;
      }
      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          shape: CircleBorder(
            side: BorderSide(color: puzzleAccentColor, width: 2.5),
          ),
        ),
        child: content,
      );
    },
  );

  List<Widget> bottomControls(PuzzleControls controls) => <Widget>[
    IconButton(
      tooltip: 'Reset',
      onPressed: controls.reset,
      color: puzzleAccentColor,
      style: _toolbarButtonStyle,
      icon: const Icon(Icons.refresh),
    ),
    Tooltip(
      message: 'Auto play',
      excludeFromSemantics: true,
      child: _FocusRing(
        shape: CircleBorder(
          side: BorderSide(color: puzzleAccentColor, width: 2.5),
        ),
        child: Checkbox(
          semanticLabel: 'Auto play',
          value: controls.autoPlay,
          onChanged: controls.setAutoPlayFunction,
          activeColor: puzzleAccentColor,
          overlayColor: _focusTransparentOverlay(puzzleAccentColor),
        ),
      ),
    ),
    IconButton(
      tooltip: 'Hint',
      onPressed: controls.hintFunction,
      color: puzzleAccentColor,
      style: _toolbarButtonStyle,
      icon: const Icon(Icons.lightbulb_outline),
    ),
    IconButton(
      tooltip: controls.isSolving ? 'Cancel solving' : 'Solve',
      onPressed: controls.solveFunction,
      color: puzzleAccentColor,
      style: _toolbarButtonStyle,
      icon: Icon(
        controls.isSolving ? Icons.stop_circle_outlined : Icons.auto_fix_high,
      ),
    ),
    if (controls.soundSupported)
      IconButton(
        tooltip: controls.soundMuted ? 'Unmute sounds' : 'Mute sounds',
        onPressed: controls.toggleSoundMuted,
        color: puzzleAccentColor,
        style: _toolbarButtonStyle,
        icon: Icon(controls.soundMuted ? Icons.volume_off : Icons.volume_up),
      ),
    if (controls.lastSolveSteps != null && controls.lastSolveTime != null) ...[
      Flexible(
        flex: 4,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            _formatSolveStats(
              controls.lastSolveSteps!,
              controls.lastSolveTime!,
            ),
            style: _infoStyle.copyWith(fontSize: 12),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    ],
    const Spacer(),
    Flexible(
      flex: 2,
      child: RichText(
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          style: _infoStyle,
          children: [
            TextSpan(text: controls.clickCount.toString()),
            const TextSpan(text: ' Moves'),
          ],
        ),
      ),
    ),
    SizedBox(
      width: 90,
      child: RichText(
        textAlign: .right,
        text: TextSpan(
          style: _infoStyle,
          children: [
            TextSpan(text: controls.incorrectTiles.toString()),
            const TextSpan(text: ' Tiles left'),
          ],
        ),
      ),
    ),
  ];

  Widget tileButtonCore(int i, PuzzleProxy puzzle, bool small) {
    if (i == puzzle.tileCount && !puzzle.solved) {
      return const Center();
    }

    return tileButton(i, puzzle, small);
  }
}

String _formatSolveStats(int steps, Duration time) {
  final String timeStr;
  if (time.inMilliseconds >= 10) {
    timeStr = '${time.inMilliseconds}ms';
  } else if (time.inMicroseconds >= 1000) {
    timeStr = '${(time.inMicroseconds / 1000).toStringAsFixed(1)}ms';
  } else {
    timeStr = '${time.inMicroseconds}µs';
  }
  return '$steps steps ($timeStr)';
}

WidgetStateProperty<Color?> _focusTransparentOverlay(Color accentColor) =>
    WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.pressed)) {
        return accentColor.withValues(alpha: 0.12);
      }
      if (states.contains(WidgetState.hovered)) {
        return accentColor.withValues(alpha: 0.08);
      }
      if (states.contains(WidgetState.focused)) {
        return Colors.transparent;
      }
      return null;
    });

class _FocusRing extends StatefulWidget {
  final ShapeBorder shape;
  final Widget child;

  const _FocusRing({required this.shape, required this.child});

  @override
  State<_FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<_FocusRing> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onFocusChange: (focused) {
      if (_focused != focused) {
        setState(() => _focused = focused);
      }
    },
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: _focused
          ? ShapeDecoration(shape: widget.shape)
          : const BoxDecoration(),
      child: widget.child,
    ),
  );
}

class _DualFocusRingPainter extends CustomPainter {
  final BorderRadiusGeometry borderRadius;
  final TextDirection textDirection;
  final Color outerColor;
  final Color innerColor;
  final double outerWidth;
  final double innerWidth;

  const _DualFocusRingPainter({
    required this.borderRadius,
    required this.textDirection,
    required this.outerColor,
    required this.innerColor,
    required this.outerWidth,
    required this.innerWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final resolved = borderRadius.resolve(textDirection);

    final outerPaint = Paint()
      ..color = outerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = outerWidth;
    canvas.drawRRect(
      resolved.toRRect(rect).deflate(outerWidth / 2),
      outerPaint,
    );

    final innerPaint = Paint()
      ..color = innerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = innerWidth;
    canvas.drawRRect(
      resolved.toRRect(rect).deflate(outerWidth + innerWidth / 2),
      innerPaint,
    );
  }

  @override
  bool shouldRepaint(_DualFocusRingPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.textDirection != textDirection ||
      oldDelegate.outerColor != outerColor ||
      oldDelegate.innerColor != innerColor ||
      oldDelegate.outerWidth != outerWidth ||
      oldDelegate.innerWidth != innerWidth;
}
