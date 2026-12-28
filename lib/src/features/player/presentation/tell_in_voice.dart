import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/presentation/verify_email_sheet.dart';
import '../../stories/data/story_repository.dart';
import '../../stories/domain/story.dart';
import '../../subscription/presentation/paywall_screen.dart';
import '../../voices/data/voice_repository.dart';
import '../../voices/domain/voice_profile.dart';
import 'player_screen.dart';
import '../../../common/errors.dart';
import '../../../common/widgets/option_sheet.dart';

/// How long a fresh narration takes. Measured over real synthesis calls:
/// 15-32s, p90 ~31s.
const kNarrationPace = Duration(seconds: 30);

/// A progress bar waits this long before appearing. Narration is usually a
/// cache hit returning in well under a second, so showing one unconditionally
/// would flash it for a frame on the common path. Nothing measured lands near
/// this threshold: cached replays come back around 0.1s, fresh synthesis takes
/// 15s or more.
const kNarrationBarReveal = Duration(milliseconds: 600);

/// Long enough for a completed bar to read as finished rather than cut off.
const _barFinish = Duration(milliseconds: 280);

/// Shown one after another while a narration is synthesized. Pacing copy, not
/// backend stages — see PacedProgress.
const kNarratingMessages = [
  'Warming up the voice…',
  'Reading the story through…',
  'Adding gentle pauses…',
  'Settling it into a bedtime pace…',
];

/// How far a request to hear a story has got.
enum NarrationStage {
  /// Nothing under way.
  idle,

  /// Finding the voices, or waiting for one to be picked.
  choosing,

  /// The chosen voice is reading the story. This is the long part.
  narrating,

  /// The audio is here and the player is about to open.
  ready;

  /// Whether a progress bar has anything to show. Not while [choosing]: the
  /// wait there is for the user.
  bool get showsBar => this == narrating || this == ready;
}

/// Shared flow: pick a ready cloned voice (prompting to record one if there are
/// none), synthesize [story] in it, and open the bedtime player. Used by both
/// the generated-story and community-story detail screens.
///
/// [onStage] reports progress, and always ends on [NarrationStage.idle]. A
/// caller showing a progress bar can run it out to 100% on
/// [NarrationStage.ready]. That stage is deliberately skipped when synthesis
/// came back faster than [kNarrationBarReveal]: no bar was ever on screen, so
/// there is nothing to finish and no reason to make a cached replay wait for an
/// animation nobody saw.
Future<void> tellStoryInVoice(
  BuildContext context,
  WidgetRef ref,
  Story story,
  String title, {
  required ValueChanged<NarrationStage> onStage,
}) async {
  onStage(NarrationStage.choosing);
  try {
    final voice = await _chooseVoice(context, ref);
    if (voice == null || !context.mounted) return;

    onStage(NarrationStage.narrating);
    final elapsed = Stopwatch()..start();
    final url = await ref
        .read(storyRepositoryProvider)
        .synthesize(story: story, voiceId: voice.id);
    if (!context.mounted) return;
    if (elapsed.elapsed > kNarrationBarReveal) {
      onStage(NarrationStage.ready);
      await Future<void>.delayed(_barFinish);
    }
    if (context.mounted) {
      context.push(
        '/player',
        extra: PlayerArgs(url: url, title: title, voiceName: voice.name),
      );
    }
  } catch (error) {
    if (!context.mounted) return;
    // Stop the bar first, or it keeps climbing behind the sheet.
    onStage(NarrationStage.idle);
    // An unverified email surfaces the verify sheet, a free-tier limit the
    // paywall — either way, not a bare error.
    if (await showVerifyEmailIfNeeded(context, error)) return;
    if (!context.mounted) return;
    if (await showPaywallIfQuota(context, error)) return;
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not play the story: ${friendlyError(error)}')),
      );
    }
  } finally {
    onStage(NarrationStage.idle);
  }
}

/// The voice to use, asking only when there is a choice. Null when there is
/// none to use or the user backed out; either way they have been told.
Future<VoiceProfile?> _chooseVoice(BuildContext context, WidgetRef ref) async {
  final List<VoiceProfile> voices;
  try {
    voices = await ref.read(voiceRepositoryProvider).fetchVoices();
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load your voices: ${friendlyError(error)}')),
      );
    }
    return null;
  }
  if (!context.mounted) return null;
  final ready = voices.where((v) => v.isReady).toList();

  if (ready.isEmpty) {
    final goCreate = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('No ready voices'),
        content: const Text(
          'Record a family voice first, then you can hear stories read in it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Add a voice'),
          ),
        ],
      ),
    );
    if (goCreate == true && context.mounted) context.push('/voices/consent');
    return null;
  }

  if (ready.length == 1) return ready.first;
  return showOptionSheet<VoiceProfile>(
    context,
    title: 'Whose voice should tell it?',
    options: ready,
    label: (v) => v.name,
    icon: Icons.record_voice_over_outlined,
  );
}
