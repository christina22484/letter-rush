import 'package:flutter/material.dart';

import '../constants/app_constants.dart';

/// Material 3 window width size classes.
enum WindowSizeClass {
  compact,
  medium,
  expanded,
}

/// Computes [WindowSizeClass] from available layout constraints or screen width.
WindowSizeClass windowSizeClassForWidth(double width) {
  if (width < AppConstants.compactMaxWidth) {
    return WindowSizeClass.compact;
  }
  if (width <= AppConstants.mediumMaxWidth) {
    return WindowSizeClass.medium;
  }
  return WindowSizeClass.expanded;
}

/// Centers content cleanly on tablets and landscape screens while allowing
/// full-width fluidity down to 320dp phones.
class ResponsiveBody extends StatelessWidget {
  const ResponsiveBody({
    super.key,
    required this.child,
    this.maxWidth = AppConstants.maxReadableContentWidth,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final sizeClass = windowSizeClassForWidth(constraints.maxWidth);
        final horizontal = switch (sizeClass) {
          WindowSizeClass.compact => 16.0,
          WindowSizeClass.medium => 24.0,
          WindowSizeClass.expanded => 32.0,
        };

        return SafeArea(
          child: Align(
            alignment: AlignmentDirectional.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Padding(
                padding: padding ??
                    EdgeInsetsDirectional.symmetric(
                      horizontal: horizontal,
                      vertical: 16,
                    ),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
