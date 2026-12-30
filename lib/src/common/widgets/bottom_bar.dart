import 'package:flutter/material.dart';

import 'page_width.dart';

/// Actions pinned under a scrolling page, for [Scaffold.bottomNavigationBar].
///
/// The bar's surface runs to the bottom edge of the screen and keeps [child]
/// clear of the home indicator. With the SafeArea on the outside instead, the
/// bar stops short and its shadow hangs over a bare strip.
///
/// It never takes more than 60% of the screen: past that, at the largest text
/// sizes, it scrolls.
class BottomBar extends StatelessWidget {
  const BottomBar({
    super.key,
    this.maxWidth = kFormWidth,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 8),
    required this.child,
  });

  final double maxWidth;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      child: SafeArea(
        top: false,
        child: PageWidth(
          maxWidth: maxWidth,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.6,
            ),
            child: SingleChildScrollView(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}
