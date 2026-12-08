import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models.dart';
import '../../state/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/scan.dart';
import '../scan/scan_providers.dart';

/// A scan's state, in words, with an icon and a colour (§4, §11).
StatusPill scanStatusPill(String status) => switch (status) {
      'confirmed' => const StatusPill(label: 'Added to fridge', icon: Icons.check_circle_outline_rounded, color: StatusColors.success),
      'awaiting_review' => const StatusPill(label: 'Not checked yet', icon: Icons.pending_actions_rounded, color: StatusColors.attention),
      'failed' => const StatusPill(label: "Couldn't be read", icon: Icons.error_outline_rounded, color: StatusColors.error),
      _ => const StatusPill(label: 'Processing', icon: Icons.hourglass_empty_rounded, color: StatusColors.info),
    };

String _foundText(int n) => n == 0 ? 'No ingredients found' : '$n ${n == 1 ? 'ingredient' : 'ingredients'} found';

/// Every photo scanned, newest first.
class ScanHistoryScreen extends ConsumerWidget {
  const ScanHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Scan history')),
      body: switch (ref.watch(scanHistoryProvider)) {
        AsyncData(:final value) when value.isEmpty => EmptyState(
            icon: Icons.photo_camera_back_outlined,
            title: 'No scans yet',
            message: 'Photos you scan are kept here, with what was found in each.',
            action: FilledButton.icon(
              onPressed: () => context.push('/scan'),
              icon: const Icon(Icons.center_focus_weak_rounded),
              label: const Text('Scan ingredients'),
            ),
          ),
        AsyncData(:final value) => RefreshIndicator(
            onRefresh: () => ref.refresh(scanHistoryProvider.future),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: Space.sm),
              itemCount: value.length,
              separatorBuilder: (_, _) => const Divider(height: 1, indent: Space.screen, endIndent: Space.screen),
              itemBuilder: (context, i) {
                final s = value[i];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: Space.screen, vertical: Space.xs),
                  title: Text(whenText(s.createdAt)),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
                    child: Wrap(spacing: Space.sm, runSpacing: Space.xs, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      scanStatusPill(s.status),
                      Text(_foundText(s.detectionCount),
                          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                    ]),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/scans/${s.id}'),
                );
              },
            ),
          ),
        AsyncError(:final error) => ErrorView(error: error, onRetry: () => ref.invalidate(scanHistoryProvider)),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

/// One scan: the photo with its boxes, and what happened to each ingredient found.
class ScanDetailScreen extends ConsumerWidget {
  const ScanDetailScreen({super.key, required this.scanId});

  final String scanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scan = ref.watch(scanDetailProvider(scanId));
    return Scaffold(
      appBar: AppBar(title: Text(switch (scan) { AsyncData(:final value) when value.createdAt != null => whenText(value.createdAt!), _ => 'Scan' })),
      body: switch (scan) {
        AsyncData(:final value) => _ScanDetail(scan: value),
        AsyncError(:final error) => ErrorView(error: error, onRetry: () => ref.invalidate(scanDetailProvider(scanId))),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _ScanDetail extends StatelessWidget {
  const _ScanDetail({required this.scan});

  final Scan scan;

  /// The name the fridge got, or the detector's guess when nothing was decided.
  static String _name(Detection d) => (d.review == 'relabeled' ? d.correctedIngredient ?? d.ingredient : d.ingredient).name;

  static BoxState _state(Detection d) => switch (d.review) {
        'accepted' => BoxState.confirmed,
        'relabeled' => BoxState.changed,
        'rejected' => BoxState.removed,
        _ => d.needsCheck ? BoxState.needsCheck : BoxState.confirmed,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final aspect = (scan.imageWidth != null && scan.imageHeight != null && scan.imageHeight! > 0)
        ? scan.imageWidth! / scan.imageHeight!
        : 3 / 4;
    final pad = const EdgeInsets.symmetric(horizontal: Space.screen);
    return ListView(
      padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xxl),
      children: [
        Padding(padding: pad, child: Align(alignment: Alignment.centerLeft, child: scanStatusPill(scan.status))),
        if (scan.awaitingReview) ...[
          const SizedBox(height: Space.md),
          Padding(
            padding: pad,
            child: const InlineBanner(
              icon: Icons.info_outline_rounded,
              text: "You haven't checked this scan yet, so nothing from it is in your fridge.",
            ),
          ),
          const SizedBox(height: Space.md),
          Padding(
            padding: pad,
            child: FilledButton(
              onPressed: () => context.push('/scan/review', extra: ScanReviewArgs(scan: scan)),
              child: const Text('Check and add to fridge'),
            ),
          ),
        ],
        if (scan.failed) ...[
          const SizedBox(height: Space.md),
          Padding(padding: pad, child: InlineBanner(isError: true, text: scan.errorMessage ?? "This photo couldn't be read.")),
        ],
        if (scan.imageUrl != null) ...[
          const SizedBox(height: Space.lg),
          Padding(
            padding: pad,
            child: DetectionOverlay(
              image: NetworkImage(scan.imageUrl!),
              aspectRatio: aspect,
              boxes: [for (final d in scan.detections) (box: d.box, label: _name(d), state: _state(d))],
            ),
          ),
        ],
        if (!scan.failed) ...[
          const SectionHeader('What we found'),
          if (scan.detections.isEmpty)
            Padding(padding: pad, child: Text("We didn't spot any ingredients in this photo.", style: muted))
          else
            for (final d in scan.detections) _DetectionRow(detection: d, name: _name(d)),
          if (scan.status == 'confirmed')
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.screen, Space.md, Space.screen, 0),
              child: Text('Ingredients you added by hand while checking are in your fridge but not listed here.', style: muted),
            ),
        ],
      ],
    );
  }
}

class _DetectionRow extends StatelessWidget {
  const _DetectionRow({required this.detection, required this.name});

  final Detection detection;
  final String name;

  @override
  Widget build(BuildContext context) {
    final d = detection;
    final (icon, color, text) = switch (d.review) {
      'accepted' => (Icons.check_circle_outline_rounded, StatusColors.success, 'Added to your fridge'),
      'relabeled' => (Icons.swap_horiz_rounded, StatusColors.info, 'Added. We had guessed ${d.ingredient.name.toLowerCase()}'),
      'rejected' => (Icons.remove_circle_outline_rounded, StatusColors.error, 'Not added'),
      _ => (
          Icons.help_outline_rounded,
          StatusColors.attention,
          d.needsCheck ? "Not checked yet. We weren't sure about this one" : 'Not checked yet'
        ),
    };
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.screen),
      leading: Icon(icon, color: color),
      title: Text(name),
      subtitle: Text(text),
    );
  }
}
