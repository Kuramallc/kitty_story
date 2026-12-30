import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Renders an [AsyncValue]: a spinner while loading, a friendly error on
/// failure, and [data] when available. Reused across feature screens.
class AsyncValueWidget<T> extends StatelessWidget {
  const AsyncValueWidget({super.key, required this.value, required this.data});

  final AsyncValue<T> value;
  final Widget Function(T data) data;

  @override
  Widget build(BuildContext context) {
    return value.when(
      data: data,
      loading: () => const Center(child: CircularProgressIndicator()),
      // Never the error itself: it is Dart and Firebase internals, which tell a
      // parent nothing they can use.
      error: (_, _) => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Couldn\'t load this. Check your connection and try again.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
