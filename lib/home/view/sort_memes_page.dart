import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/view/memes_grid_view.dart';
import 'package:memes_manager/home/widgets/discard_dialog.dart';
import 'package:memes_manager/home/widgets/meme_details.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';

/// Lets the memes of [pack] be put in another order. Returns the ids of the
/// memes in their new order, or `null` when the user backs out.
Future<List<String>?> showSortMemes(
  BuildContext context, {
  required MemePack pack,
}) => Navigator.of(context).push(
  MaterialPageRoute<List<String>>(
    fullscreenDialog: true,
    builder: (context) => SortMemesPage(pack: pack),
  ),
);

/// Sort mode: the memes of a pack, which a long press picks up and a drag
/// moves elsewhere. Nothing else can be done with them here, so that a
/// long press means one thing only.
class SortMemesPage extends HookWidget {
  const new({required this.pack, super.key});

  final MemePack pack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final memes = useState<List<Meme>>(pack.memes);
    final changed = !_sameOrder(memes.value, pack.memes);

    void move(int from, int to) {
      if (from == to) return;
      final next = [...memes.value];
      next.insert(to, next.removeAt(from));
      memes.value = next;
    }

    Future<void> leave() async {
      final navigator = Navigator.of(context);
      if (await showDiscardDialog(context)) navigator.pop();
    }

    return PopScope(
      // An order that was not saved is not thrown away without a word.
      canPop: !changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(leave());
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: l10n.close,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close),
          ),
          title: Text(l10n.packSort),
          actions: [
            TextButton(
              onPressed: changed
                  ? () =>
                        Navigator.of(context)
                            .pop([for (final meme in memes.value) meme.id])
                  : null,
              child: Text(l10n.sortDone),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  Icon(
                    Icons.pan_tool_alt_outlined,
                    size: 20,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.sortHint,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _SortGrid(
                packId: pack.id,
                memes: memes.value,
                onMove: move,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static bool _sameOrder(List<Meme> a, List<Meme> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }
}

/// The memes in a grid where a long press picks one up. While it is
/// dragged the others make room for it, sliding to their new places, and
/// the grid scrolls when it is held near an edge.
class _SortGrid extends HookWidget {
  const new({required this.packId, required this.memes, required this.onMove});

  static const maxExtent = 128.0;
  static const spacing = 8.0;
  static const padding = 16.0;

  /// How close to an edge, and how fast per frame, the grid scrolls.
  static const scrollZone = 72.0;
  static const scrollStep = 12.0;

  final String packId;
  final List<Meme> memes;
  final void Function(int from, int to) onMove;

  @override
  Widget build(BuildContext context) {
    final scroll = useScrollController();
    final dragged = useState<String?>(null);
    // Where the finger is, in the coordinates of the viewport.
    final pointer = useRef<Offset?>(null);
    final ticker = useRef<Timer?>(null);
    useEffect(
      () =>
          () => ticker.value?.cancel(),
      const [],
    );
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth - padding * 2;
        final columns = math.max(
          1,
          ((width + spacing) / (maxExtent + spacing)).ceil(),
        );
        final side = (width - spacing * (columns - 1)) / columns;
        final rows = (memes.length / columns).ceil();
        final height = rows * side + math.max(0, rows - 1) * spacing;

        Offset origin(int index) => Offset(
          padding + (index % columns) * (side + spacing),
          (index ~/ columns) * (side + spacing),
        );

        /// The place in the grid under [local], a point in the grid.
        int indexAt(Offset local) {
          final column = ((local.dx - padding) / (side + spacing))
              .floor()
              .clamp(0, columns - 1);
          final row = (local.dy / (side + spacing))
              .floor()
              .clamp(0, math.max(0, rows - 1))
              .toInt();
          return math.min(row * columns + column, memes.length - 1);
        }

        void follow(Offset viewport) {
          final id = dragged.value;
          if (id == null) return;
          final from = memes.indexWhere((meme) => meme.id == id);
          final to = indexAt(viewport + Offset(0, scroll.offset));
          if (from >= 0 && from != to) onMove(from, to);
        }

        void startScrolling() {
          ticker.value?.cancel();
          ticker.value = Timer.periodic(const Duration(milliseconds: 16), (_) {
            final at = pointer.value;
            if (at == null || !scroll.hasClients) return;
            final position = scroll.position;
            final step = at.dy < scrollZone
                ? -scrollStep
                : at.dy > constraints.maxHeight - scrollZone
                ? scrollStep
                : 0.0;
            if (step == 0) return;
            final target = (position.pixels + step).clamp(
              position.minScrollExtent,
              position.maxScrollExtent,
            );
            if (target == position.pixels) return;
            scroll.jumpTo(target);
            follow(at);
          });
        }

        void stop() {
          ticker.value?.cancel();
          ticker.value = null;
          pointer.value = null;
          dragged.value = null;
        }

        return DragTarget<String>(
          onWillAcceptWithDetails: (details) => details.data == dragged.value,
          onMove: (details) {
            final box = context.findRenderObject()! as RenderBox;
            // The middle of the meme being dragged, not the corner of it.
            final local = box.globalToLocal(
              details.offset + Offset(side / 2, side / 2),
            );
            pointer.value = local;
            follow(local);
          },
          builder: (context, _, _) => SingleChildScrollView(
            controller: scroll,
            padding: EdgeInsets.only(bottom: padding + bottomInset),
            child: SizedBox(
              height: height,
              child: Stack(
                children: [
                  for (final (index, meme) in memes.indexed)
                    AnimatedPositioned(
                      key: ValueKey(meme.id),
                      duration: Durations.medium2,
                      curve: Easing.emphasizedDecelerate,
                      left: origin(index).dx,
                      top: origin(index).dy,
                      width: side,
                      height: side,
                      child: LongPressDraggable<String>(
                        data: meme.id,
                        onDragStarted: () {
                          dragged.value = meme.id;
                          startScrolling();
                        },
                        onDragEnd: (_) => stop(),
                        onDraggableCanceled: (_, _) => stop(),
                        onDragCompleted: stop,
                        feedback: _Lifted(
                          child: SizedBox.square(
                            dimension: side,
                            child: _SortTile(packId: packId, meme: meme),
                          ),
                        ),
                        // The place the meme will land, kept free for it.
                        childWhenDragging: const _Slot(),
                        child: _SortTile(packId: packId, meme: meme),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Where the dragged meme will land.
class _Slot extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.primary, width: 2),
      ),
    );
  }
}

/// A meme as it sits in the grid in sort mode: as on the home page, but
/// without anything to tap.
class _SortTile extends StatelessWidget {
  const new({required this.packId, required this.meme});

  final String packId;
  final Meme meme;

  @override
  Widget build(BuildContext context) => Semantics(
    label: memeName(meme),
    child: Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: MemeContentView(packId: packId, meme: meme, radius: 8),
      ),
    ),
  );
}

/// The meme being dragged: picked up off the page, a little larger, with a
/// shadow under it.
class _Lifted extends StatelessWidget {
  const new({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Durations.short4,
    curve: Easing.emphasizedDecelerate,
    builder: (context, lift, child) => Transform.scale(
      scale: 1 + 0.08 * lift,
      child: Material(
        elevation: 8 * lift,
        color: Colors.transparent,
        shadowColor: Theme.of(context).colorScheme.shadow,
        borderRadius: BorderRadius.circular(16),
        child: child,
      ),
    ),
    child: child,
  );
}
