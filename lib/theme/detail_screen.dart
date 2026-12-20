import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_background.dart';
import 'screen_header.dart';

/// The frame of a screen that shows details: a title, a back button and the
/// wallpaper, with [body] filling the rest.
class DetailScreen extends StatelessWidget {
  const DetailScreen({
    super.key,
    required this.title,
    required this.body,
    this.action,
  });

  final String title;
  final Widget body;

  /// Shown at the end of the title.
  final Widget? action;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: AppBackground(
      showPulse: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ScreenHeader(
                    title: title,
                    onBack: () => Navigator.of(context).pop(),
                    action: action,
                  ),
                  Expanded(child: body),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Scrolls [child], with the usual space around it.
class DetailScroll extends StatelessWidget {
  const DetailScroll({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      24,
      16,
      24,
      24 + MediaQuery.paddingOf(context).bottom,
    ),
    child: child,
  );
}
