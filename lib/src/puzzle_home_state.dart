// Copyright 2020, the Flutter project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'core/puzzle.dart';
import 'core/puzzle_animator.dart';
import 'core/puzzle_proxy.dart';
import 'puzzle_controls.dart';
import 'puzzle_flow_delegate.dart';
import 'shared_theme.dart';
import 'solver/puzzle_solver.dart';
import 'sound/foley_sound.dart';
import 'sound/puzzle_sound_controller.dart';
import 'themes.dart';
import 'value_tab_controller.dart';
import 'widgets/build_info_badge.dart';

class _PuzzleViewModel extends ChangeNotifier
    implements AppState, PuzzleControls {
  @override
  final PuzzleAnimator puzzle;

  @override
  final _AnimationNotifier animationNotifier = _AnimationNotifier();

  Duration _tickerTimeSinceLastEvent = Duration.zero;
  Ticker? _ticker;
  late Duration _lastElapsed;
  late StreamSubscription<PuzzleEvent> _puzzleEventSubscription;
  StreamSubscription<PuzzleAction>? _puzzleActionSubscription;
  final PuzzleSoundController _sound;

  bool _autoPlay = false;
  bool _isSolving = false;
  StreamSubscription<SolveResult>? _solverSubscription;
  List<Puzzle>? _solutionPath;
  int _solutionStepIndex = 0;
  Duration _timeSinceLastMove = Duration.zero;
  Duration? _lastSolveTime;
  int? _lastSolveSteps;
  bool _isHintMode = false;
  bool _isAutomatedMove = false;

  _PuzzleViewModel(this.puzzle, {SoundEffectSink? soundSink})
    : _sound = PuzzleSoundController(
        sink: soundSink ?? createDefaultSoundSink(),
        boardWidth: puzzle.width,
      ) {
    _puzzleEventSubscription = puzzle.onEvent.listen(_onPuzzleEvent);
    if (_sound.isSupported) {
      _sound.syncTheme(themes.first.foleyTheme, playSwitchCue: false);
      _puzzleActionSubscription = puzzle.onAction.listen(_onPuzzleAction);
    }
  }

  void initTicker(TickerProvider vsync) {
    _ticker = vsync.createTicker(_onTick);
    _lastElapsed = Duration.zero;
    _ensureTicking();
  }

  @override
  bool get autoPlay => _autoPlay;

  @override
  void Function(bool? newValue)? get setAutoPlayFunction {
    if (puzzle.solved) {
      return null;
    }
    return setAutoPlay;
  }

  @override
  int get clickCount => puzzle.clickCount;

  @override
  int get incorrectTiles => puzzle.incorrectTiles;

  @override
  bool get isSolving => _isSolving;

  @override
  Duration? get lastSolveTime => _lastSolveTime;

  @override
  int? get lastSolveSteps => _lastSolveSteps;

  @override
  bool get soundSupported => _sound.isSupported;

  @override
  bool get soundMuted => _sound.muted;

  @override
  void toggleSoundMuted() {
    _sound.toggleMuted();
    notifyListeners();
  }

  void onThemeSelected(SharedTheme theme) {
    _sound.syncTheme(theme.foleyTheme, playSwitchCue: true);
  }

  @override
  void reset() {
    _cancelSolveCore(clearStats: true);
    puzzle.reset();
    notifyListeners();
  }

  void setAutoPlay(bool? newValue) {
    if (newValue != _autoPlay && newValue != null) {
      final nextAutoPlay = newValue && !puzzle.solved;
      if (nextAutoPlay != _autoPlay) {
        _autoPlay = nextAutoPlay;
        _sound.onAutoPlayChanged(enabled: _autoPlay);
        if (_autoPlay) {
          if (_isSolving) {
            _cancelSolveCore(clearStats: false);
          }
          _ensureTicking();
        }
        notifyListeners();
      }
    }
  }

  @override
  void hint() {
    if (puzzle.solved || _isSolving) {
      return;
    }
    if (_autoPlay) {
      _autoPlay = false;
    }
    _isSolving = true;
    _isHintMode = true;
    _solutionPath = null;
    _lastSolveTime = null;
    _lastSolveSteps = null;
    _ensureTicking();
    notifyListeners();

    _startSolverStream();
  }

  @override
  VoidCallback? get hintFunction {
    if (puzzle.solved || _isSolving) {
      return null;
    }
    return hint;
  }

  @override
  void solveOrCancel() {
    if (puzzle.solved) {
      return;
    }
    if (_isSolving) {
      _cancelSolveCore(clearStats: false);
      _sound.onSolveCancelled();
      notifyListeners();
      return;
    }
    if (_autoPlay) {
      _autoPlay = false;
    }
    _isSolving = true;
    _isHintMode = false;
    _solutionPath = null;
    _solutionStepIndex = 0;
    _timeSinceLastMove = Duration.zero;
    _lastSolveTime = null;
    _lastSolveSteps = null;
    _sound.onSolveStarted();
    _ensureTicking();
    notifyListeners();

    _startSolverStream();
  }

  @override
  VoidCallback? get solveFunction {
    if (puzzle.solved) {
      return null;
    }
    return solveOrCancel;
  }

  @override
  VoidCallback? get solveOrCancelFunction => solveFunction;

  void _startSolverStream() {
    _solverSubscription?.cancel();
    _solverSubscription =
        PuzzleSolver.solveStream(
          puzzle.currentPuzzle,
          frameBudget: const Duration(milliseconds: 5),
          batchSize: 100,
        ).listen(
          _onSolveProgress,
          onDone: _onSolveDone,
          onError: (Object error, StackTrace stack) {
            _cancelSolveCore(clearStats: false);
            notifyListeners();
          },
        );
  }

  void _onSolveProgress(SolveResult result) {
    _lastSolveTime = result.solverTime;
    _lastSolveSteps = result.steps;
    _solutionPath = result.path;
    if (_isHintMode) {
      if (_solutionPath!.length > 1) {
        _performAutomatedMove(_solutionPath![0], _solutionPath![1]);
      }
      _cancelSolveCore(clearStats: false);
      notifyListeners();
    } else {
      _solverSubscription?.cancel();
      _solverSubscription = null;
      _solutionStepIndex = 0;
      _timeSinceLastMove = const Duration(milliseconds: 250);
      _ensureTicking();
      notifyListeners();
    }
  }

  void _onSolveDone() {
    _solverSubscription = null;
    if (_solutionPath == null || _solutionPath!.isEmpty || puzzle.solved) {
      _isSolving = false;
      _isHintMode = false;
      notifyListeners();
      return;
    }

    if (_isHintMode) {
      if (_solutionPath!.length > 1) {
        _performAutomatedMove(_solutionPath![0], _solutionPath![1]);
      }
      _isSolving = false;
      _isHintMode = false;
      notifyListeners();
    } else {
      _solutionStepIndex = 0;
      _timeSinceLastMove = const Duration(milliseconds: 250);
      _ensureTicking();
      notifyListeners();
    }
  }

  void _cancelSolveCore({bool clearStats = false}) {
    _solverSubscription?.cancel();
    _solverSubscription = null;
    _isSolving = false;
    _solutionPath = null;
    _solutionStepIndex = 0;
    _isHintMode = false;
    if (clearStats) {
      _lastSolveTime = null;
      _lastSolveSteps = null;
    }
  }

  @override
  void dispose() {
    _cancelSolveCore();
    animationNotifier.dispose();
    _ticker?.dispose();
    _puzzleEventSubscription.cancel();
    _puzzleActionSubscription?.cancel();
    super.dispose();
  }

  void _onPuzzleAction(PuzzleAction action) {
    final automatedKind = !_isAutomatedMove
        ? AutomatedMoveKind.none
        : (_isHintMode ? AutomatedMoveKind.hint : AutomatedMoveKind.autoSolve);
    final totalSteps = (_solutionPath?.length ?? 1) - 1;
    final solveProgress = totalSteps > 0
        ? _solutionStepIndex / totalSteps
        : 1.0;
    _sound.onPuzzleAction(
      action,
      automatedKind: automatedKind,
      solveProgress: solveProgress,
    );
  }

  void _onPuzzleEvent(PuzzleEvent e) {
    if (e != PuzzleEvent.random) {
      _autoPlay = false;
    }
    if (!_isAutomatedMove &&
        (e == PuzzleEvent.click ||
            e == PuzzleEvent.reset ||
            e == PuzzleEvent.random)) {
      _cancelSolveCore(
        clearStats: e == PuzzleEvent.reset || e == PuzzleEvent.random,
      );
    }
    _tickerTimeSinceLastEvent = Duration.zero;
    _ensureTicking();
    notifyListeners();
  }

  void _ensureTicking() {
    if (_ticker != null && !_ticker!.isTicking) {
      _ticker!.start();
    }
  }

  void _performAutomatedMove(Puzzle current, Puzzle next) {
    final newOpen = next.openPosition();
    final tileValue = current.valueAt(newOpen.x, newOpen.y);
    if (tileValue != puzzle.tileCount) {
      _isAutomatedMove = true;
      try {
        puzzle.clickOrShake(tileValue);
      } finally {
        _isAutomatedMove = false;
      }
    }
  }

  void _onTick(Duration elapsed) {
    if (elapsed == Duration.zero) {
      _lastElapsed = elapsed;
    }
    final delta = elapsed - _lastElapsed;
    _lastElapsed = elapsed;

    if (delta.inMilliseconds <= 0) {
      return;
    }

    _tickerTimeSinceLastEvent += delta;
    _tickAnimation(delta);
    _tickAutoPlay();
    _tickAutoSolver(delta);
  }

  void _tickAnimation(Duration delta) {
    puzzle.update(delta > _maxFrameDuration ? _maxFrameDuration : delta);

    if (!puzzle.stable) {
      animationNotifier.animate();
    } else if (!_autoPlay && !_isSolving) {
      _ticker?.stop();
      _lastElapsed = Duration.zero;
    }
  }

  void _tickAutoPlay() {
    if (_autoPlay &&
        _tickerTimeSinceLastEvent > const Duration(milliseconds: 200)) {
      puzzle.playRandom();

      if (puzzle.solved) {
        _autoPlay = false;
      }
      notifyListeners();
    }
  }

  void _tickAutoSolver(Duration delta) {
    if (!_isSolving ||
        _solverSubscription != null ||
        _isHintMode ||
        _solutionPath == null) {
      return;
    }

    _timeSinceLastMove += delta;
    if (_timeSinceLastMove < const Duration(milliseconds: 250)) {
      return;
    }

    _timeSinceLastMove = Duration.zero;
    if (_solutionStepIndex < _solutionPath!.length - 1 && !puzzle.solved) {
      final current = _solutionPath![_solutionStepIndex];
      final next = _solutionPath![_solutionStepIndex + 1];
      _solutionStepIndex++;
      _performAutomatedMove(current, next);
      if (puzzle.solved || _solutionStepIndex >= _solutionPath!.length - 1) {
        _isSolving = false;
        _solutionPath = null;
      }
    } else {
      _isSolving = false;
      _solutionPath = null;
    }
    notifyListeners();
  }
}

class PuzzleHomeState extends State with SingleTickerProviderStateMixin {
  final PuzzleAnimator puzzleAnimator;
  final SoundEffectSink? soundSink;
  late final _PuzzleViewModel _viewModel;

  PuzzleHomeState(this.puzzleAnimator, {this.soundSink});

  @override
  void initState() {
    super.initState();
    _viewModel = _PuzzleViewModel(puzzleAnimator, soundSink: soundSink);
    _viewModel.initTicker(this);
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ListenableProvider<AppState>.value(value: _viewModel),
      ListenableProvider<PuzzleControls>.value(value: _viewModel),
    ],
    child: Material(
      child: ValueTabController<SharedTheme>(
        values: themes,
        onChanged: _viewModel.onThemeSelected,
        child: Stack(
          children: <Widget>[
            const _ThemeBackground(),
            LayoutBuilder(
              builder: (context, constraints) =>
                  _updateConstraints(context, constraints, _doBuildCore),
            ),
            const Positioned(bottom: 8, right: 8, child: BuildInfoBadge()),
          ],
        ),
      ),
    ),
  );
}

class _ThemeBackground extends StatefulWidget {
  const _ThemeBackground();

  @override
  State<_ThemeBackground> createState() => _ThemeBackgroundState();
}

class _ThemeBackgroundState extends State<_ThemeBackground> {
  ImageProvider? _activeImage;

  @override
  Widget build(BuildContext context) {
    final image = context.select<SharedTheme, ImageProvider?>(
      (theme) => theme.backgroundImage,
    );
    if (image != null) {
      _activeImage = image;
    }
    if (_activeImage == null) {
      return const SizedBox.shrink();
    }
    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: Image(
          image: _activeImage!,
          excludeFromSemantics: true,
          gaplessPlayback: true,
        ),
      ),
    );
  }
}

class _AnimationNotifier extends ChangeNotifier {
  void animate() {
    notifyListeners();
  }
}

const _maxFrameDuration = Duration(milliseconds: 34);

Widget _updateConstraints(
  BuildContext context,
  BoxConstraints constraints,
  Widget Function(bool small) builder,
) {
  const smallWidth = 580;

  final constraintWidth = constraints.hasBoundedWidth
      ? constraints.maxWidth
      : MediaQuery.sizeOf(context).width;

  final constraintHeight = constraints.hasBoundedHeight
      ? constraints.maxHeight
      : MediaQuery.sizeOf(context).height;

  return builder(constraintWidth < smallWidth || constraintHeight < 690);
}

Widget _doBuildCore(bool small) => Consumer<SharedTheme>(
  builder: (_, theme, _) => AnimatedContainer(
    duration: puzzleAnimationDuration,
    color: theme.puzzleThemeBackground,
    child: Center(
      child: theme.styledWrapper(
        small,
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Consumer<AppState>(
            builder: (context, appState, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Semantics(
                  container: true,
                  header: true,
                  headingLevel: 1,
                  label: 'Slide Puzzle',
                  child: const SizedBox(width: 1, height: 1),
                ),
                Container(
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Colors.black26, width: 1),
                    ),
                  ),
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  child: _ThemeTabBar(theme: theme),
                ),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    child: Flow(
                      delegate: PuzzleFlowDelegate(
                        small ? const Size(90, 90) : const Size(140, 140),
                        appState.puzzle,
                        appState.animationNotifier,
                      ),
                      children: [
                        for (var i = 0; i < appState.puzzle.length; i++)
                          theme.tileButtonCore(i, appState.puzzle, small),
                      ],
                    ),
                  ),
                ),
                Container(
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: Colors.black26, width: 1),
                    ),
                  ),
                  padding: const EdgeInsets.only(
                    left: 10,
                    bottom: 6,
                    top: 2,
                    right: 10,
                  ),
                  child: Consumer<PuzzleControls>(
                    builder: (_, controls, _) =>
                        Row(children: theme.bottomControls(controls)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  ),
);

class _ThemeTabBar extends StatefulWidget {
  final SharedTheme theme;

  const _ThemeTabBar({required this.theme});

  @override
  State<_ThemeTabBar> createState() => _ThemeTabBarState();
}

class _ThemeTabBarState extends State<_ThemeTabBar> {
  int? _focusedIndex;

  @override
  Widget build(BuildContext context) {
    final accentColor = widget.theme.puzzleAccentColor;
    return TabBar(
      controller: ValueTabController.of(context),
      labelPadding: EdgeInsets.zero,
      labelColor: accentColor,
      indicatorColor: accentColor,
      indicatorWeight: 1.5,
      unselectedLabelColor: Colors.black.withValues(alpha: 0.6),
      overlayColor: WidgetStateProperty.resolveWith((states) {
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
      }),
      onFocusChange: (focused, index) {
        setState(() {
          if (focused) {
            _focusedIndex = index;
          } else if (_focusedIndex == index) {
            _focusedIndex = null;
          }
        });
      },
      tabs: [
        for (var i = 0; i < themes.length; i++)
          Padding(
            padding: const EdgeInsets.all(2),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: _focusedIndex == i
                  ? BoxDecoration(
                      border: Border.all(color: accentColor, width: 2.5),
                      borderRadius: BorderRadius.circular(4),
                    )
                  : const BoxDecoration(),
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 17, 0, 10),
                  child: Text(
                    themes[i].name.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(letterSpacing: 0.5),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
