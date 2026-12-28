import 'package:flutter/material.dart';

/// A story's tags, to read rather than to tap.
class TagWrap extends StatelessWidget {
  const TagWrap({super.key, required this.tags});

  final Iterable<String> tags;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final tag in tags)
        Chip(
          label: Text(tag),
          visualDensity: VisualDensity.compact,
          // Chips reserve an invisible 48pt touch area by default. Cancelling
          // that out with negative spacing made the rows overlap as soon as
          // large text outgrew it; with nothing to tap, it can simply go.
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
    ],
  );
}
