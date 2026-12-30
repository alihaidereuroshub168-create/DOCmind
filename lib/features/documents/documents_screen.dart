import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/ingestion/document_importer.dart';
import '../../data/models/document_models.dart';
import '../../providers/app_providers.dart';

class DocumentsScreen extends ConsumerWidget {
  const DocumentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = ref.watch(docsProvider);
    final totalChunks = docs.fold<int>(0, (sum, d) => sum + d.chunkCount);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
      children: [
        _HeroCard(docCount: docs.length, chunkCount: totalChunks),
        const SizedBox(height: 12),
        const _PipelineStrip(),
        const SizedBox(height: 18),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Your documents',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            Text(
              'Stored locally',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (docs.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: const Column(
              children: [
                Text(
                  'No documents yet',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Import a TXT, Markdown or PDF file to start asking questions.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          )
        else
          for (var i = 0; i < docs.length; i++)
            _DocCard(doc: docs[i], index: i),
        const SizedBox(height: 6),
        _ImportButton(onTap: () => _startRealImport(context, ref)),
        const SizedBox(height: 10),
        const Center(
          child: Text(
            'Supported: PDF · TXT · Markdown (.md)',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ),
      ],
    );
  }

  Future<void> _startRealImport(BuildContext context, WidgetRef ref) async {
    final stage = ValueNotifier<ImportStage>(ImportStage.picking);
    var sheetOpen = false;

    void showIndexingSheet() {
      if (sheetOpen || !context.mounted) return;
      sheetOpen = true;
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        isDismissible: false,
        enableDrag: false,
        builder: (_) => _IndexingSheet(stage: stage),
      ).whenComplete(() => sheetOpen = false);
    }

    void closeIndexingSheet() {
      if (sheetOpen && context.mounted) {
        Navigator.of(context).pop();
        sheetOpen = false;
      }
    }

    try {
      final result = await pickAndImportDocument(
        onProgress: (value) {
          stage.value = value;
          if (value == ImportStage.extracting) showIndexingSheet();
        },
      );
      closeIndexingSheet();
      if (result == null || !context.mounted) return; // user cancelled
      final doc = result.document;

      final added = ref
          .read(docsProvider.notifier)
          .addImported(doc, result.embeddings);
      if (!added) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${doc.name} is already imported')),
        );
        return;
      }
      _showSuccessSheet(context, ref, doc);
    } on EmptyDocumentException catch (e) {
      closeIndexingSheet();
      if (context.mounted) _showEmptySheet(context, e.fileName);
    } catch (_) {
      closeIndexingSheet();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not read that file. Try another PDF, TXT or MD.'),
          ),
        );
      }
    } finally {
      stage.dispose();
    }
  }

  void _showEmptySheet(BuildContext context, String fileName) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SheetHandle(),
            const SizedBox(height: 18),
            const Text(
              'No readable text found',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '$fileName is empty or scanned/image-only, so there is '
                  'nothing to chunk or index. The document was not added.',
              style: const TextStyle(
                fontSize: 13,
                height: 1.55,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 17),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.deepForest,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                onPressed: () => Navigator.of(sheetContext).pop(),
                child: const Text(
                  'Got it',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSuccessSheet(
      BuildContext context,
      WidgetRef ref,
      ImportedDocument doc,
      ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Stack(
        children: [
          const Positioned.fill(child: _Confetti()),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _SheetHandle(),
                const SizedBox(height: 18),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 550),
                  curve: Curves.elasticOut,
                  builder: (context, value, child) =>
                      Transform.scale(scale: value, child: child),
                  child: Container(
                    width: 74,
                    height: 74,
                    decoration: const BoxDecoration(
                      color: Color(0xFFDCFAE6),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 38,
                      color: AppColors.success,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Imported locally',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${doc.name} is ready — ${doc.chunkCount} chunks from '
                      '${doc.pageCount} page${doc.pageCount == 1 ? '' : 's'}, '
                      'extracted and split on this device.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.55,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 17),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.deepForest,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      ref.read(tabProvider.notifier).state = 1;
                    },
                    child: const Text(
                      'Ask a question',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 44,
        height: 5,
        decoration: BoxDecoration(
          color: const Color(0xFFD8CBA9),
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}

class _HeroCard extends StatefulWidget {
  const _HeroCard({required this.docCount, required this.chunkCount});

  final int docCount;
  final int chunkCount;

  @override
  State<_HeroCard> createState() => _HeroCardState();
}

class _HeroCardState extends State<_HeroCard>
    with SingleTickerProviderStateMixin {
  // Prototype hero animation: gradient slowly flows (9s) while the ring
  // in the top-right corner drifts and scales (7s).
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: const [
                Color(0xFF08231B),
                Color(0xFF0E5C3F),
                Color(0xFF8A6414),
                Color(0xFF0E5C3F),
              ],
              stops: [
                0,
                0.35 + 0.3 * t,
                0.7 + 0.2 * t,
                1,
              ],
              begin: Alignment(-1 + 0.6 * t, -1),
              end: Alignment(1, 1 - 0.6 * t),
            ),
            borderRadius: BorderRadius.circular(26),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: Stack(
              children: [
                Positioned(
                  right: -78 - 26 * t,
                  top: -92 + 18 * t,
                  child: Transform.scale(
                    scale: 1 + 0.12 * t,
                    child: Container(
                      width: 190,
                      height: 190,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withOpacity(0.08),
                          width: 34,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: child,
                ),
              ],
            ),
          ),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ask your files, not the\nwhole internet.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              height: 1.18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Documents stay on this device. Only the most relevant chunks '
                'are sent for answer generation.',
            style: TextStyle(color: Color(0xFFF3E5BD), fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(child: _Stat(value: widget.docCount, label: 'Documents')),
              const SizedBox(width: 10),
              Expanded(
                  child: _Stat(value: widget.chunkCount, label: 'Chunks indexed')),
              const SizedBox(width: 10),
              const Expanded(child: _Stat(value: 100, label: 'Vector size')),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  static final Map<String, int> _lastShown = {};

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.11),
        border: Border.all(color: Colors.white.withOpacity(0.16)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TweenAnimationBuilder<int>(
            // Animate from the last shown value, not from 0, so
            // scrolling the hero off-screen and back does not replay
            // the count-up.
            tween: IntTween(begin: _lastShown[label] ?? 0, end: value),
            duration: const Duration(milliseconds: 800),
            onEnd: () => _lastShown[label] = value,
            builder: (context, v, child) => Text(
              '$v',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(color: Color(0xFFD9D2BA), fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}

class _PipelineStrip extends StatefulWidget {
  const _PipelineStrip();

  @override
  State<_PipelineStrip> createState() => _PipelineStripState();
}

class _PipelineStripState extends State<_PipelineStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const steps = [
      (Icons.description_outlined, 'File', AppColors.emerald, AppColors.emeraldTint),
      (Icons.view_list_outlined, 'Chunks', AppColors.success, Color(0xFFECFDF3)),
      (Icons.auto_awesome_outlined, 'Vectors', AppColors.goldDark, AppColors.goldTint),
      (Icons.chat_bubble_outline_rounded, 'Answer', Color(0xFFB54708), Color(0xFFFFF6ED)),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          return Row(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                if (i > 0)
                  Container(
                    width: 20,
                    height: 3,
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: LinearGradient(
                        colors: const [AppColors.emerald, AppColors.gold],
                        stops: [t, t],
                      ),
                    ),
                  ),
                Expanded(
                  child: Column(
                    children: [
                      Transform.translate(
                        offset: Offset(
                          0,
                          -4 * math.sin((t + i * 0.18) * math.pi),
                        ),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: steps[i].$4,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(steps[i].$1, size: 17, color: steps[i].$3),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        steps[i].$2,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF5C5140),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _FileIcon extends StatelessWidget {
  const _FileIcon({required this.type});
  final String type;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (type) {
      'PDF' => (const Color(0xFFFFF1F3), const Color(0xFFC01048)),
      'MD' => (AppColors.goldTint, AppColors.goldDark),
      _ => (const Color(0xFFECFDF3), AppColors.success),
    };
    return Container(
      width: 43,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Text(
        type,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.4,
          color: fg,
        ),
      ),
    );
  }
}

class _DocCard extends ConsumerStatefulWidget {
  const _DocCard({required this.doc, required this.index});

  final ImportedDocument doc;
  final int index;

  @override
  ConsumerState<_DocCard> createState() => _DocCardState();
}

class _DocCardState extends ConsumerState<_DocCard> {
  bool _removing = false;

  bool get _isNew =>
      DateTime.now().difference(widget.doc.importedAt).inSeconds < 30;

  Future<void> _confirmDelete() async {
    final doc = widget.doc;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SheetHandle(),
            const SizedBox(height: 18),
            const Text(
              'Delete document?',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${doc.name} and its ${doc.chunkCount} chunks will be '
                  'removed from this device.',
              style: const TextStyle(
                fontSize: 13,
                height: 1.55,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 17),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.error,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                onPressed: () => Navigator.of(sheetContext).pop(true),
                child: const Text(
                  'Delete document',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFF3EDDC),
                  foregroundColor: AppColors.ink,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                onPressed: () => Navigator.of(sheetContext).pop(false),
                child: const Text(
                  'Cancel',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _removing = true);
      await Future<void>.delayed(const Duration(milliseconds: 380));
      if (!mounted) return;
      ref.read(docsProvider.notifier).remove(doc.name);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Document deleted')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.doc;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 500 + widget.index * 80),
      curve: Curves.easeOut,
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - value)),
          child: child,
        ),
      ),
      child: AnimatedOpacity(
        opacity: _removing ? 0 : 1,
        duration: const Duration(milliseconds: 360),
        child: AnimatedSlide(
          offset: _removing ? const Offset(0.18, 0) : Offset.zero,
          duration: const Duration(milliseconds: 360),
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _isNew ? const Color(0xFFF6FEF9) : Colors.white,
              border: Border.all(
                color: _isNew ? const Color(0xFFA6F4C5) : AppColors.border,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                _FileIcon(type: doc.extension.toUpperCase()),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        doc.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${doc.pageCount} page${doc.pageCount == 1 ? '' : 's'} · ${doc.sizeLabel}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Color(0xFF12B76A),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Ready · ${doc.chunkCount} chunks',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _confirmDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  color: const Color(0xFF5C5140),
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFFF3EDDC),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ImportButton extends StatefulWidget {
  const _ImportButton({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_ImportButton> createState() => _ImportButtonState();
}

class _ImportButtonState extends State<_ImportButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        return Material(
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: widget.onTap,
            child: Ink(
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  colors: const [
                    AppColors.emerald,
                    Color(0xFFA67C1D),
                    AppColors.emerald,
                  ],
                  stops: [0, t, 1],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.emerald.withOpacity(0.28),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.upload_rounded, color: Colors.white, size: 20),
                  SizedBox(width: 9),
                  Text(
                    'Import document',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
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

class _IndexingSheet extends StatelessWidget {
  const _IndexingSheet({required this.stage});

  final ValueNotifier<ImportStage> stage;

  static const _labels = [
    'Extracting text',
    'Splitting into chunks',
    'Creating embeddings on-device',
  ];

  int _stepFor(ImportStage value) => switch (value) {
    ImportStage.picking => 0,
    ImportStage.extracting => 0,
    ImportStage.chunking => 1,
    ImportStage.embedding => 2,
    ImportStage.done => 3,
  };

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ImportStage>(
      valueListenable: stage,
      builder: (context, value, _) {
        final step = _stepFor(value);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SheetHandle(),
              const SizedBox(height: 18),
              const Text(
                'Importing document',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'The UI stays responsive while extraction, chunking and '
                    'embedding run in the background.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: step / _labels.length,
                  minHeight: 9,
                  backgroundColor: const Color(0xFFECE2CB),
                  valueColor:
                  const AlwaysStoppedAnimation(AppColors.emerald),
                ),
              ),
              const SizedBox(height: 18),
              for (var i = 0; i < _labels.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        width: 25,
                        height: 25,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < step
                              ? const Color(0xFF12B76A)
                              : Colors.transparent,
                          border: Border.all(
                            color: i < step
                                ? const Color(0xFF12B76A)
                                : i == step
                                ? AppColors.emerald
                                : const Color(0xFFD8CBA9),
                            width: 2,
                          ),
                        ),
                        child: i < step
                            ? const Icon(Icons.check,
                            size: 14, color: Colors.white)
                            : Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: i == step
                                ? AppColors.emerald
                                : const Color(0xFFA29372),
                          ),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Text(
                        _labels[i],
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                          i == step ? FontWeight.w700 : FontWeight.w400,
                          color: i < step
                              ? AppColors.success
                              : i == step
                              ? AppColors.ink
                              : const Color(0xFFA29372),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Confetti extends StatefulWidget {
  const _Confetti();

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..forward();

  final _random = math.Random(7);
  late final List<(double, double, Color)> _pieces = List.generate(26, (i) {
    const colors = [
      AppColors.emerald,
      AppColors.gold,
      Color(0xFFE8CF8A),
      Color(0xFF12B76A),
      AppColors.goldDark,
    ];
    return (_random.nextDouble(), _random.nextDouble() * 0.35, colors[i % colors.length]);
  });

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return LayoutBuilder(
            builder: (context, constraints) {
              return Stack(
                children: [
                  for (final piece in _pieces)
                    Positioned(
                      left: piece.$1 * constraints.maxWidth,
                      top: -14 +
                          (constraints.maxHeight + 30) *
                              ((_controller.value - piece.$2).clamp(0.0, 1.0)),
                      child: Transform.rotate(
                        angle: _controller.value * 6,
                        child: Container(
                          width: 8,
                          height: 13,
                          decoration: BoxDecoration(
                            color: piece.$3.withOpacity(
                              1 - _controller.value.clamp(0.0, 1.0),
                            ),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
