// Copyright 2026, the Flutter project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:slide_puzzle/src/widgets/decoration_image_plus.dart';

final class _RecordingCompleter extends ImageStreamCompleter {
  int addCount = 0;
  int removeCount = 0;
  final List<ImageStreamListener> activeListeners = [];
  ImageStreamListener? lastAddedListener;
  ImageStreamListener? lastRemovedListener;

  @override
  void addListener(ImageStreamListener listener) {
    addCount++;
    lastAddedListener = listener;
    activeListeners.add(listener);
    super.addListener(listener);
  }

  @override
  void removeListener(ImageStreamListener listener) {
    removeCount++;
    lastRemovedListener = listener;
    final idx = activeListeners.indexOf(listener);
    if (idx != -1) {
      activeListeners.removeAt(idx);
    }
    super.removeListener(listener);
  }

  void emitImage(ImageInfo info) => setImage(info);

  void emitError(Object error, StackTrace stackTrace) =>
      reportError(exception: error, stack: stackTrace);
}

final class _SwitchableImageProvider extends ImageProvider<int> {
  final Map<int, _RecordingCompleter> completers;

  const _SwitchableImageProvider(this.completers);

  @override
  Future<int> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<int>((configuration.devicePixelRatio ?? 1.0).round());

  @override
  void resolveStreamForKey(
    ImageConfiguration configuration,
    ImageStream stream,
    int key,
    ImageErrorListener handleError,
  ) {
    stream.setCompleter(completers[key]!);
  }
}

void _paintOnce(
  DecorationImagePainter painter,
  ImageConfiguration configuration, {
  Path? clipPath,
}) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(
    canvas,
    const Rect.fromLTWH(0, 0, 100, 100),
    clipPath,
    configuration,
  );
  recorder.endRecording().dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const testImage = AssetImage('asset/seattle.jpg');

  group('DecorationImagePlus constructor assertions', () {
    test('asserts puzzleWidth > 1', () {
      expect(
        () => DecorationImagePlus(
          image: testImage,
          puzzleWidth: 1,
          puzzleHeight: 4,
          pieceIndex: 0,
        ),
        throwsAssertionError,
      );
      expect(
        () => DecorationImagePlus(
          image: testImage,
          puzzleWidth: 0,
          puzzleHeight: 4,
          pieceIndex: 0,
        ),
        throwsAssertionError,
      );
    });

    test('asserts puzzleHeight > 1', () {
      expect(
        () => DecorationImagePlus(
          image: testImage,
          puzzleWidth: 4,
          puzzleHeight: 1,
          pieceIndex: 0,
        ),
        throwsAssertionError,
      );
      expect(
        () => DecorationImagePlus(
          image: testImage,
          puzzleWidth: 4,
          puzzleHeight: 0,
          pieceIndex: 0,
        ),
        throwsAssertionError,
      );
    });

    test('asserts pieceIndex is within [0, puzzleWidth * puzzleHeight)', () {
      expect(
        () => DecorationImagePlus(
          image: testImage,
          puzzleWidth: 2,
          puzzleHeight: 2,
          pieceIndex: -1,
        ),
        throwsAssertionError,
      );
      expect(
        () => DecorationImagePlus(
          image: testImage,
          puzzleWidth: 2,
          puzzleHeight: 2,
          pieceIndex: 4,
        ),
        throwsAssertionError,
      );

      // Valid boundaries succeed.
      expect(
        const DecorationImagePlus(
          image: testImage,
          puzzleWidth: 2,
          puzzleHeight: 2,
          pieceIndex: 0,
        ).pieceIndex,
        0,
      );
      expect(
        const DecorationImagePlus(
          image: testImage,
          puzzleWidth: 2,
          puzzleHeight: 2,
          pieceIndex: 3,
        ).pieceIndex,
        3,
      );
    });
  });

  group('DecorationImagePlus equality, hashCode, and toString', () {
    test('matches when all puzzle and decoration properties match', () {
      const a = DecorationImagePlus(
        image: testImage,
        puzzleWidth: 4,
        puzzleHeight: 4,
        pieceIndex: 5,
        fit: BoxFit.cover,
      );
      const b = DecorationImagePlus(
        image: testImage,
        puzzleWidth: 4,
        puzzleHeight: 4,
        pieceIndex: 5,
        fit: BoxFit.cover,
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a.onError, isNotNull);
      expect(a.onError, equals(b.onError));
    });

    test('distinguishes puzzleWidth, puzzleHeight, and pieceIndex', () {
      const base = DecorationImagePlus(
        image: testImage,
        puzzleWidth: 4,
        puzzleHeight: 4,
        pieceIndex: 2,
        fit: BoxFit.cover,
      );
      const differentPiece = DecorationImagePlus(
        image: testImage,
        puzzleWidth: 4,
        puzzleHeight: 4,
        pieceIndex: 3,
        fit: BoxFit.cover,
      );
      const differentWidth = DecorationImagePlus(
        image: testImage,
        puzzleWidth: 5,
        puzzleHeight: 4,
        pieceIndex: 2,
        fit: BoxFit.cover,
      );
      const differentHeight = DecorationImagePlus(
        image: testImage,
        puzzleWidth: 4,
        puzzleHeight: 5,
        pieceIndex: 2,
        fit: BoxFit.cover,
      );

      expect(base, isNot(equals(differentPiece)));
      expect(base, isNot(equals(differentWidth)));
      expect(base, isNot(equals(differentHeight)));
      expect({
        base,
        differentPiece,
        differentWidth,
        differentHeight,
      }, hasLength(4));
    });

    test('toString includes puzzleWidth, puzzleHeight, and pieceIndex', () {
      const decoration = DecorationImagePlus(
        image: testImage,
        puzzleWidth: 4,
        puzzleHeight: 3,
        pieceIndex: 7,
      );
      final description = decoration.toString();
      expect(description, contains('puzzleWidth: 4'));
      expect(description, contains('puzzleHeight: 3'));
      expect(description, contains('pieceIndex: 7'));
    });
  });

  group('DecorationImagePlus painter lifecycle', () {
    test('detaches prior stream listener on stream swap and dispose', () async {
      final completer1 = _RecordingCompleter();
      final completer2 = _RecordingCompleter();
      // Simulate ImageCache keeping completer1 alive across stream swap so we
      // can assert stale notifications after swap do not reach the painter.
      final keepAlive1 = completer1.keepAlive();
      addTearDown(keepAlive1.dispose);
      var completer1LastRemovedFired = false;
      completer1.addOnLastListenerRemovedCallback(
        () => completer1LastRemovedFired = true,
      );

      final provider = _SwitchableImageProvider({1: completer1, 2: completer2});

      var changeCount = 0;
      final decoration = DecorationImagePlus(
        image: provider,
        puzzleWidth: 2,
        puzzleHeight: 2,
        pieceIndex: 1,
        fit: BoxFit.cover,
      );
      final painter = decoration.createPainter(() => changeCount++);

      const config1 = ImageConfiguration(devicePixelRatio: 1.0);
      const config2 = ImageConfiguration(devicePixelRatio: 2.0);

      // Initial paint attaches a single listener to completer1.
      _paintOnce(painter, config1);
      expect(completer1.addCount, 1);
      expect(completer1.activeListeners, hasLength(1));

      // Re-painting with the same stream key does not add duplicate listeners.
      _paintOnce(painter, config1);
      expect(completer1.addCount, 1);
      expect(completer1.removeCount, 0);
      expect(completer1.activeListeners, hasLength(1));

      // Swapping to completer2 detaches the exact listener from completer1.
      _paintOnce(painter, config2);
      expect(completer1.removeCount, 1);
      expect(completer1.activeListeners, isEmpty);
      expect(completer1LastRemovedFired, isTrue);
      expect(
        identical(completer1.lastRemovedListener, completer1.lastAddedListener),
        isTrue,
      );
      expect(completer2.addCount, 1);
      expect(completer2.activeListeners, hasLength(1));

      // Stale image delivered on completer1 does not trigger onChanged.
      final staleImage = await createTestImage(
        width: 8,
        height: 8,
        cache: false,
      );
      completer1.emitImage(ImageInfo(image: staleImage));
      expect(changeCount, 0);

      // Active image delivered on completer2 triggers onChanged and paints.
      final activeImage = await createTestImage(
        width: 16,
        height: 16,
        cache: false,
      );
      final activeInfo = ImageInfo(image: activeImage);
      completer2.emitImage(activeInfo);
      expect(changeCount, 1);

      // Painting with the resolved image and a clipPath succeeds.
      _paintOnce(
        painter,
        config2,
        clipPath: Path()..addRect(const Rect.fromLTWH(0, 0, 100, 100)),
      );

      // Re-emitting a clone does not trigger onChanged and does not leak.
      final handlesBeforeClone = activeImage
          .debugGetOpenHandleStackTraces()
          ?.length;
      completer2.emitImage(activeInfo.clone());
      expect(changeCount, 1);
      if (handlesBeforeClone != null) {
        expect(
          activeImage.debugGetOpenHandleStackTraces()!.length,
          handlesBeforeClone,
        );
      }

      // Replacing with a new image disposes the old image's handle.
      final replacementImage = await createTestImage(
        width: 32,
        height: 32,
        cache: false,
      );
      completer2.emitImage(ImageInfo(image: replacementImage));
      expect(changeCount, 2);
      expect(activeImage.debugDisposed, isTrue);

      // Dispose detaches from completer2 and releases the painter's image ref.
      final handlesBeforeDispose = replacementImage
          .debugGetOpenHandleStackTraces()
          ?.length;
      painter.dispose();
      expect(completer2.removeCount, 1);
      expect(completer2.activeListeners, isEmpty);
      expect(
        identical(completer2.lastRemovedListener, completer2.lastAddedListener),
        isTrue,
      );
      if (handlesBeforeDispose != null) {
        expect(
          replacementImage.debugGetOpenHandleStackTraces()!.length,
          lessThan(handlesBeforeDispose),
        );
      }

      // Disposing twice is idempotent and does not remove listeners again.
      painter.dispose();
      expect(completer2.removeCount, 1);
    });

    test('forwards stream errors to onError without throwing', () {
      final completer = _RecordingCompleter();
      final provider = _SwitchableImageProvider({1: completer});

      Object? capturedError;
      StackTrace? capturedStack;
      final decoration = DecorationImagePlus(
        image: provider,
        puzzleWidth: 2,
        puzzleHeight: 2,
        pieceIndex: 0,
        onError: (error, stackTrace) {
          capturedError = error;
          capturedStack = stackTrace;
        },
      );
      final painter = decoration.createPainter(() {});
      addTearDown(painter.dispose);

      _paintOnce(painter, const ImageConfiguration(devicePixelRatio: 1.0));

      final expectedError = StateError('boom');
      final expectedStack = StackTrace.current;
      completer.emitError(expectedError, expectedStack);

      expect(capturedError, same(expectedError));
      expect(capturedStack, same(expectedStack));
    });

    test('dispose before paint is a safe no-op', () {
      const decoration = DecorationImagePlus(
        image: testImage,
        puzzleWidth: 2,
        puzzleHeight: 2,
        pieceIndex: 0,
      );
      final painter = decoration.createPainter(() {});
      expect(painter.dispose, returnsNormally);
    });
  });
}
