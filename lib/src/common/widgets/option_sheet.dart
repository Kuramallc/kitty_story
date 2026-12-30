import 'package:flutter/material.dart';

import 'page_width.dart';

/// A bottom sheet asking the user to pick one of [options].
///
/// It scrolls, because a long list of voices, or any list at a large text size,
/// is taller than the sheet.
Future<T?> showOptionSheet<T>(
  BuildContext context, {
  required String title,
  required List<T> options,
  required String Function(T option) label,
  IconData? icon,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SingleChildScrollView(
      padding: EdgeInsets.only(bottom: bottomInset(context, 8)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ),
          for (final option in options)
            ListTile(
              leading: icon == null ? null : Icon(icon),
              title: Text(label(option)),
              onTap: () => Navigator.pop(context, option),
            ),
        ],
      ),
    ),
  );
}
