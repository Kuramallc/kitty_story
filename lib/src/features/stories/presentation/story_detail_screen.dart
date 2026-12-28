import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../common/widgets/parental_gate.dart';
import '../../player/presentation/tell_in_voice.dart';
import '../domain/story.dart';
import 'story_actions.dart';
import '../../../common/widgets/bottom_bar.dart';
import '../../../common/widgets/paced_progress.dart';
import '../../../common/widgets/page_width.dart';

/// Reads a story and lets the user hear it narrated in a chosen cloned voice.
/// Synthesizing hands off to the full bedtime player ([PlayerScreen]).
class StoryDetailScreen extends ConsumerStatefulWidget {
  const StoryDetailScreen({super.key, required this.story});

  final Story story;

  @override
  ConsumerState<StoryDetailScreen> createState() => _StoryDetailScreenState();
}

class _StoryDetailScreenState extends ConsumerState<StoryDetailScreen> {
  NarrationStage _stage = NarrationStage.idle;

  Future<void> _tellInVoice() => tellStoryInVoice(
    context,
    ref,
    widget.story,
    widget.story.title,
    onStage: (stage) {
      if (mounted) setState(() => _stage = stage);
    },
  );

  /// Deletes this story, then closes the screen — there is nothing left to
  /// read once it is gone.
  Future<void> _delete() async {
    final deleted = await confirmDeleteStory(context, ref, widget.story);
    if (deleted && mounted && context.canPop()) context.pop();
  }

  /// Publishing makes the story visible to other families' children, so it's
  /// gated behind a grown-up check.
  Future<void> _share(Story story) async {
    if (!await showParentalGate(context)) return;
    if (mounted) context.push('/stories/publish', extra: story);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final story = widget.story;
    final busy = _stage != NarrationStage.idle;
    return Scaffold(
      // No title up here: the headline just below says it, and in full.
      appBar: AppBar(
        actions: [
          if (story.source == StorySource.generated)
            TextButton.icon(
              icon: const Icon(Icons.ios_share),
              label: const Text('Share'),
              onPressed: () => _share(story),
            ),
        ],
      ),
      body: SafeArea(
        child: PageWidth(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            children: [
              Semantics(
                header: true,
                child: Text(story.title, style: theme.textTheme.headlineSmall),
              ),
              if (story.ageRange != null) ...[
                const SizedBox(height: 4),
                Text(
                  'For ${story.ageRange}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                story.text,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: busy ? null : _tellInVoice,
                icon: busy
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow),
                label: Text(busy ? 'Preparing…' : 'Tell it in a voice'),
              ),
            ),
            if (_stage.showsBar) ...[
              const SizedBox(height: 16),
              PacedProgress(
                done: _stage == NarrationStage.ready,
                duration: kNarrationPace,
                revealAfter: kNarrationBarReveal,
                messages: kNarratingMessages,
              ),
            ],
            // Only the user's own stories: the samples and anything
            // saved from the community aren't theirs to delete.
            if (story.source == StorySource.generated)
              TextButton.icon(
                onPressed: busy ? null : _delete,
                icon: const Icon(Icons.delete_outline, size: 20),
                label: const Text('Delete this story'),
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
