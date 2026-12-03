import 'dart:convert';
import 'dart:io';

final _buildConfigAssign = RegExp(r'_flutter\.buildConfig\s*=\s*\{');
final _htmlComment = RegExp(r'<!--[\s\S]*?-->');
final _useLocalCanvasKitTrue = RegExp(
  r'''["']?useLocalCanvasKit["']?\s*:\s*true\b''',
);
final _canvasKitBaseUrl = RegExp(
  r'''["']?canvasKitBaseUrl["']?\s*:\s*["']([^"']+)["']''',
);

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    print('No arguments passed to script.');
    exit(1);
  }

  final stagingDir = Directory(args[0]);
  if (!stagingDir.existsSync()) {
    print('Staging directory ${stagingDir.path} does not exist.');
    exit(1);
  }

  final isClean = _isWorkingTreeClean();
  if (!isClean) {
    print('WARNING: Working tree is dirty. Generating build info anyway.');
  }

  final currentBranch = _runGit(['branch', '--show-current']);
  if (currentBranch != 'main') {
    print(
      'WARNING: Current branch is "$currentBranch" (expected "main"). '
      'Generating build info anyway.',
    );
  }

  // Extract concise Flutter version (e.g. "Flutter 3.46.0-1.0.pre-530")
  final flutterVersion = _getFlutterVersion();
  final gitInfo = _runGit(['rev-parse', 'HEAD']);

  // Shorten SHA for display
  final shortSha = gitInfo.substring(0, 7);
  final displaySha = isClean ? shortSha : '$shortSha-dirty';
  final commitUrl = 'https://github.com/kevmoo/slide_puzzle/commit/$gitInfo';

  final buildInfoFile = File.fromUri(
    stagingDir.uri.resolve('assets/build_info.json'),
  );
  final jsonContent =
      '''{
  "flutter_version": "$flutterVersion",
  "commit_sha": "$gitInfo",
  "short_sha": "$displaySha",
  "commit_url": "$commitUrl"
}
''';

  buildInfoFile.parent.createSync(recursive: true);
  buildInfoFile.writeAsStringSync(jsonContent);
  print('Wrote build_info.json to ${buildInfoFile.path}');

  _removeUnusedCanvasKit(stagingDir);
  _removeTopLevelSourceMaps(stagingDir);
}

/// Removes the local `canvaskit/` directory from [stagingDir] when
/// `flutter_bootstrap.js` confirms CanvasKit/Skwasm loads from the CDN.
void _removeUnusedCanvasKit(Directory stagingDir) {
  final canvasKitDir = Directory.fromUri(stagingDir.uri.resolve('canvaskit'));
  if (!canvasKitDir.existsSync()) return;

  if (!_usesCdnCanvasKit(stagingDir)) {
    print(
      'Keeping local canvaskit/ directory (CDN CanvasKit loading not '
      'confirmed).',
    );
    return;
  }

  var fileCount = 0;
  var totalBytes = 0;
  for (final entity in canvasKitDir.listSync(recursive: true)) {
    if (entity is File) {
      fileCount++;
      totalBytes += entity.lengthSync();
    }
  }
  canvasKitDir.deleteSync(recursive: true);
  print(
    'Removed unused local canvaskit/ directory ($fileCount files, '
    '$totalBytes bytes; CDN loading confirmed).',
  );
}

bool _usesCdnCanvasKit(Directory stagingDir) {
  final bootstrapFile = File.fromUri(
    stagingDir.uri.resolve('flutter_bootstrap.js'),
  );
  if (!bootstrapFile.existsSync()) return false;

  final bootstrapContent = bootstrapFile.readAsStringSync();
  final buildConfig = _extractBuildConfigJson(bootstrapContent);
  if (buildConfig == null) return false;

  final engineRevision = buildConfig['engineRevision'];
  if (engineRevision is! String || engineRevision.trim().isEmpty) {
    return false;
  }

  if (buildConfig['useLocalCanvasKit'] == true) return false;

  final configBaseUrl = buildConfig['canvasKitBaseUrl'];
  if (configBaseUrl is String && !_isRemoteUrl(configBaseUrl)) {
    return false;
  }

  final indexHtmlFile = File.fromUri(stagingDir.uri.resolve('index.html'));
  final indexHtml = indexHtmlFile.existsSync()
      ? indexHtmlFile.readAsStringSync().replaceAll(_htmlComment, '')
      : '';

  if (_useLocalCanvasKitTrue.hasMatch(bootstrapContent) ||
      _useLocalCanvasKitTrue.hasMatch(indexHtml)) {
    return false;
  }

  for (final match in [
    ..._canvasKitBaseUrl.allMatches(bootstrapContent),
    ..._canvasKitBaseUrl.allMatches(indexHtml),
  ]) {
    final baseUrl = match.group(1);
    if (baseUrl != null && !_isRemoteUrl(baseUrl)) {
      return false;
    }
  }

  return true;
}

bool _isRemoteUrl(String url) {
  final trimmed = url.trim().toLowerCase();
  return trimmed.startsWith('https://') || trimmed.startsWith('http://');
}

Map<String, Object?>? _extractBuildConfigJson(String bootstrapContent) {
  final match = _buildConfigAssign.firstMatch(bootstrapContent);
  if (match == null) return null;

  final rawObject = _sliceBalancedObject(bootstrapContent, match.end - 1);
  if (rawObject == null) return null;

  try {
    final decoded = jsonDecode(rawObject);
    return decoded is Map<String, Object?> ? decoded : null;
  } on FormatException {
    return null;
  }
}

String? _sliceBalancedObject(String input, int start) {
  var depth = 0;
  var i = start;
  while (i < input.length) {
    final code = input.codeUnitAt(i);
    if (code == 0x22) {
      i = _skipJsonString(input, i + 1);
      continue;
    }
    if (code == 0x7b) {
      depth++;
    } else if (code == 0x7d) {
      depth--;
      if (depth == 0) return input.substring(start, i + 1);
    }
    i++;
  }
  return null;
}

int _skipJsonString(String input, int start) {
  var i = start;
  while (i < input.length) {
    final code = input.codeUnitAt(i);
    if (code == 0x5c) {
      i += 2;
      continue;
    }
    if (code == 0x22) return i + 1;
    i++;
  }
  return input.length;
}

/// Removes top-level `.map` files (such as `flutter.js.map`) so source maps
/// are not published to GitHub Pages.
void _removeTopLevelSourceMaps(Directory stagingDir) {
  for (final entity in stagingDir.listSync()) {
    if (entity is File && entity.path.endsWith('.map')) {
      final bytes = entity.lengthSync();
      entity.deleteSync();
      print(
        'Removed source map ${entity.uri.pathSegments.last} ($bytes bytes)',
      );
    }
  }
}

String _getFlutterVersion() {
  final result = Process.runSync('flutter', ['--version']);
  if (result.exitCode != 0) {
    throw ProcessException(
      'flutter',
      ['--version'],
      result.stderr as String,
      result.exitCode,
    );
  }
  final firstLine = (result.stdout as String).trim().split('\n').first.trim();
  return firstLine.split('•').first.trim();
}

String _runGit(List<String> args) {
  final result = Process.runSync('git', args);

  if (result.exitCode != 0) {
    throw ProcessException(
      'git',
      args,
      result.stderr as String,
      result.exitCode,
    );
  }

  return (result.stdout as String).trim();
}

bool _isWorkingTreeClean() => _runGit(['status', '--porcelain']).isEmpty;
