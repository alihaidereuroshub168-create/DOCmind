import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/chat_models.dart';
import '../../providers/app_providers.dart';
import 'widgets/source_sheet.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _scrollController = ScrollController();
  final _inputController = TextEditingController();

  static const _suggestions = [
    ('Annual leaves?', 'How many annual leaves do employees get?'),
    ('Remote work policy', 'What is the remote work policy?'),
    ('Project deadline', 'What is the project deadline?'),
    ('Out-of-context test', 'What is the capital of France?'),
  ];

  @override
  void dispose() {
    _scrollController.dispose();
    _inputController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    });
  }

  void _ask(String question) {
    ref.read(chatProvider.notifier).ask(question);
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(chatProvider);
    final totalChunks =
    ref.watch(docsProvider).fold<int>(0, (sum, d) => sum + d.chunkCount);

    ref.listen(chatProvider, (previous, next) => _scrollToBottom());

    return Stack(
      children: [
        ListView(
          controller: _scrollController,
          // Bottom padding must exceed composer height + offset so the
          // citation chips never hide behind the text bar.
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 176),
          children: [
            const Text(
              'Ask your documents',
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Answers use only retrieved chunks from your local library and '
                  'include tappable sources.',
              style: TextStyle(fontSize: 13, height: 1.5, color: AppColors.muted),
            ),
            const SizedBox(height: 14),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final suggestion in _suggestions)
                  ActionChip(
                    label: Text(suggestion.$1),
                    labelStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.emerald,
                    ),
                    backgroundColor: AppColors.emeraldTint,
                    side: const BorderSide(color: Color(0xFFBCDCC8)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    onPressed:
                    chat.busy ? null : () => _ask(suggestion.$2),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            for (final message in chat.messages)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _MessageBubble(
                  message: message,
                  totalChunks: totalChunks,
                  busy: chat.busy,
                  onRetry: (question) => ref
                      .read(chatProvider.notifier)
                      .retry(question),
                ),
              ),
          ],
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 14,
          child: Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AppColors.ink.withOpacity(0.13),
                  blurRadius: 30,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _inputController,
                    textInputAction: TextInputAction.send,
                    decoration: const InputDecoration(
                      hintText: 'Ask from your documents...',
                      hintStyle: TextStyle(color: Color(0xFFA29372)),
                      border: InputBorder.none,
                      contentPadding:
                      EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                    ),
                    onSubmitted: (value) {
                      _inputController.clear();
                      _ask(value);
                    },
                  ),
                ),
                Material(
                  borderRadius: BorderRadius.circular(15),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(15),
                    onTap: chat.busy
                        ? null
                        : () {
                      final value = _inputController.text;
                      _inputController.clear();
                      _ask(value);
                    },
                    child: Ink(
                      width: 43,
                      height: 43,
                      decoration: BoxDecoration(
                        gradient: AppColors.brandGradient,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: const Icon(
                        Icons.send_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.totalChunks,
    required this.busy,
    required this.onRetry,
  });

  final ChatMessage message;
  final int totalChunks;
  final bool busy;
  final void Function(String question) onRetry;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == MessageRole.user;
    final isError = message.role == MessageRole.error;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOut,
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - value)),
          child: child,
        ),
      ),
      child: Align(
        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.80,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
            decoration: BoxDecoration(
              color: isUser
                  ? AppColors.deepForest
                  : isError
                  ? const Color(0xFFFFF6ED)
                  : Colors.white,
              border: isUser
                  ? null
                  : Border.all(
                color: isError
                    ? const Color(0xFFFED7AA)
                    : AppColors.border,
              ),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(20),
                topRight: const Radius.circular(20),
                bottomLeft: Radius.circular(isUser ? 20 : 6),
                bottomRight: Radius.circular(isUser ? 6 : 20),
              ),
            ),
            child: isUser
                ? Text(
              message.text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                height: 1.55,
              ),
            )
                : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isError) ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 20,
                        height: 20,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: AppColors.brandGradient,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Icon(
                          Icons.auto_awesome,
                          size: 12,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 7),
                      const Text(
                        'DOCMIND',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.7,
                          color: AppColors.emerald,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                if (message.isScanning)
                  _ScanningState(totalChunks: totalChunks)
                else ...[
                  Text.rich(
                    TextSpan(
                      text: message.text,
                      children: [
                        if (busy && message.sources.isEmpty)
                          const WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: _BlinkingCursor(),
                          ),
                      ],
                    ),
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.55,
                      color: isError
                          ? const Color(0xFF7A2E0E)
                          : AppColors.ink,
                    ),
                  ),
                  if (message.sources.isNotEmpty) ...[
                    const SizedBox(height: 11),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        for (var i = 0; i < message.sources.length; i++)
                          CitationChip(
                            source: message.sources[i],
                            index: i,
                          ),
                      ],
                    ),
                  ],
                  if (isError && message.retryQuestion != null) ...[
                    const SizedBox(height: 11),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF7A2E0E),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      onPressed: () => onRetry(message.retryQuestion!),
                      child: const Text(
                        'Retry question',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScanningState extends StatelessWidget {
  const _ScanningState({required this.totalChunks});
  final int totalChunks;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.emerald,
              ),
            ),
            SizedBox(width: 9),
            Text(
              'Searching local vector index',
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            _TypingDots(),
          ],
        ),
        const SizedBox(height: 10),
        _ScanRow(
          text: 'Embedding your question on device…',
          badge: '512-d',
          delayMs: 0,
        ),
        const SizedBox(height: 7),
        _ScanRow(
          text: 'Scanning $totalChunks chunks in ObjectBox…',
          badge: 'HNSW',
          delayMs: 150,
        ),
      ],
    );
  }
}

class _ScanRow extends StatefulWidget {
  const _ScanRow({
    required this.text,
    required this.badge,
    required this.delayMs,
  });

  final String text;
  final String badge;
  final int delayMs;

  @override
  State<_ScanRow> createState() => _ScanRowState();
}

class _ScanRowState extends State<_ScanRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 350 + widget.delayMs),
      builder: (context, value, child) =>
          Opacity(opacity: value.clamp(0, 1), child: child),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final t = _controller.value;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(11),
                gradient: LinearGradient(
                  colors: const [
                    Color(0xFFFDFBF4),
                    Color(0xFFE9F4EC),
                    Color(0xFFFDFBF4),
                  ],
                  stops: [(t - 0.25).clamp(0.0, 1.0), t, (t + 0.25).clamp(0.0, 1.0)],
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.text,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF5C5140),
                      ),
                    ),
                  ),
                  Text(
                    widget.badge,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.success,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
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
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Transform.translate(
                  offset: Offset(
                    0,
                    -4 *
                        (0.5 +
                            0.5 *
                                _wave(_controller.value - i * 0.15)),
                  ),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppColors.emerald,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  double _wave(double t) {
    final x = t - t.floorToDouble();
    return x < 0.5 ? x * 2 : (1 - x) * 2;
  }
}

class _BlinkingCursor extends StatefulWidget {
  const _BlinkingCursor();

  @override
  State<_BlinkingCursor> createState() => _BlinkingCursorState();
}

class _BlinkingCursorState extends State<_BlinkingCursor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _controller,
      child: Container(
        width: 8,
        height: 15,
        margin: const EdgeInsets.only(left: 3),
        decoration: BoxDecoration(
          color: AppColors.emerald,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}
