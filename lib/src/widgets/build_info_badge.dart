import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../version_info.dart';

class BuildInfoBadge extends StatefulWidget {
  final Future<VersionInfo?>? versionInfoFuture;

  const BuildInfoBadge({super.key, this.versionInfoFuture});

  @override
  State<BuildInfoBadge> createState() => _BuildInfoBadgeState();
}

class _BuildInfoBadgeState extends State<BuildInfoBadge> {
  late Future<VersionInfo?> _versionInfoFuture;
  bool _linkFocused = false;

  @override
  void initState() {
    super.initState();
    _versionInfoFuture = widget.versionInfoFuture ?? VersionInfo.load();
  }

  @override
  void didUpdateWidget(BuildInfoBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.versionInfoFuture != oldWidget.versionInfoFuture) {
      _versionInfoFuture = widget.versionInfoFuture ?? VersionInfo.load();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<VersionInfo?>(
    future: _versionInfoFuture,
    builder: (context, snapshot) {
      final info = snapshot.data;
      if (info == null || info.shortSha.isEmpty) {
        return const SizedBox.shrink();
      }

      final commitUri = info.commitUrl.isNotEmpty
          ? Uri.tryParse(info.commitUrl)
          : null;

      return ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Material(
            color: Colors.black.withValues(alpha: 0.78),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: Colors.white.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${info.flutterVersion} • ',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Semantics(
                    container: true,
                    link: true,
                    linkUrl: commitUri,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      overlayColor: WidgetStateProperty.resolveWith((states) {
                        if (states.contains(WidgetState.pressed)) {
                          return Colors.white.withValues(alpha: 0.2);
                        }
                        if (states.contains(WidgetState.hovered)) {
                          return Colors.white.withValues(alpha: 0.12);
                        }
                        if (states.contains(WidgetState.focused)) {
                          return Colors.transparent;
                        }
                        return null;
                      }),
                      onFocusChange: (focused) {
                        if (_linkFocused != focused) {
                          setState(() => _linkFocused = focused);
                        }
                      },
                      onTap: () async {
                        if (commitUri != null) {
                          await launchUrl(
                            commitUri,
                            mode: LaunchMode.externalApplication,
                          );
                        }
                      },
                      child: DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: _linkFocused
                            ? BoxDecoration(
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              )
                            : const BoxDecoration(),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          child: Center(
                            widthFactor: 1,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              child: Text(
                                info.shortSha,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  decoration: TextDecoration.underline,
                                  decorationColor: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
