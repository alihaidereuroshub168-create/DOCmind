import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/ingestion/document_importer.dart';
import '../../data/models/chat_models.dart';
import '../../data/models/document_models.dart';
import '../../providers/app_providers.dart';
import 'widgets/source_sheet.dart';

/// The only main screen (prototype v5): dark ChatGPT-style chat
/// with side history and file attach.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    });
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    ref.read(chatProvider.notifier).ask(text);
  }

  Future<void> _attach() async {
    final stage = ValueNotifier<ImportStage>(ImportStage.picking);
    var sheetOpen = false;
    try {
      final result = await pickAndImportDocument(
        onProgress: (s) {
          stage.value = s;
          if (s == ImportStage.extracting && !sheetOpen && mounted) {
            sheetOpen = true;
            showModalBottomSheet<void>(
              context: context,
              isDismissible: false,
              enableDrag: false,
              backgroundColor: AppColors.sheetBg,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              builder: (context) => _IndexingSheet(stage: stage),
            );
          }
        },
      );
      if (!mounted) return;
      if (sheetOpen) Navigator.of(context).pop();
      if (result == null) return; // user cancelled the picker

      final doc = result.document;
      final docs = ref.read(docsProvider.notifier);
      if (!docs.hasDocument(doc.name)) {
        docs.addImported(doc, result.embeddings);
      }
      ref.read(chatProvider.notifier).attachDocument(
        doc.name,
        '${doc.pageCount} ${doc.pageCount == 1 ? 'page' : 'pages'}',
      );
      _scrollToBottom();
    } on EmptyDocumentException {
      if (!mounted) return;
      if (sheetOpen) Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'No readable text found in that file. Scanned PDFs need OCR, which this app does not do.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      if (sheetOpen) Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Attach failed: ${e.toString().length > 220 ? e.toString().substring(0, 220) : e}',
          ),
          duration: const Duration(seconds: 10),
        ),
      );
    } finally {
      stage.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(chatProvider);
    ref.listen(chatProvider, (_, __) => _scrollToBottom());

    return Scaffold(
      backgroundColor: AppColors.bg,
      drawer: _HistoryDrawer(
        userName: chat.userName,
        history: chat.history,
        activeId: chat.chatId,
        onNew: () {
          Navigator.of(context).pop();
          ref.read(chatProvider.notifier).newChat();
        },
        onOpen: (id) {
          Navigator.of(context).pop();
          ref.read(chatProvider.notifier).openChat(id);
        },
      ),
      body: Builder(
        builder: (context) => SafeArea(
          child: Column(
            children: [
              _Header(
                title: chat.title,
                subtitle: chat.documentName != null
                    ? 'Attached: ${chat.documentName}'
                    : 'DocMind Local - On-device index',
                onMenu: () => Scaffold.of(context).openDrawer(),
                onNew: () => ref.read(chatProvider.notifier).newChat(),
              ),
              Expanded(
                child: chat.messages.isEmpty
                    ? _EmptyChat(userName: chat.userName, onAttach: _attach)
                    : ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                  children: [
                    if (chat.documentName != null)
                      Center(
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.docChipBg,
                            border:
                            Border.all(color: AppColors.docChipBorder),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${chat.documentName} - indexed on-device',
                            style: const TextStyle(
                              color: AppColors.accentGreen,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    for (final message in chat.messages)
                      _Bubble(
                        message: message,
                        onRetry: message.retryQuestion == null
                            ? null
                            : () => ref
                            .read(chatProvider.notifier)
                            .retry(message.retryQuestion!),
                      ),
                  ],
                ),
              ),
              _Composer(
                controller: _controller,
                busy: chat.busy,
                onAttach: _attach,
                onSend: _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.subtitle,
    required this.onMenu,
    required this.onNew,
  });

  final String title;
  final String subtitle;
  final VoidCallback onMenu;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Material(
            color: AppColors.aiBubble,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onMenu,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.cardBorder),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.menu,
                    color: AppColors.text, size: 20),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.heading,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                  const TextStyle(color: AppColors.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _GradientButton(label: '+ New', onTap: onNew, compact: true),
        ],
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.userName, required this.onAttach});

  final String userName;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Hi $userName. Ask your files,\nnot the whole internet.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.heading,
                fontSize: 21,
                fontWeight: FontWeight.w800,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Attach a document, then ask anything from it. Answers come only from that file, with sources.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 14),
            ),
            const SizedBox(height: 22),
            Material(
              color: AppColors.sheetBg,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: onAttach,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.gold, width: 1.5),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Column(
                    children: [
                      Text(
                        'Attach a file',
                        style: TextStyle(
                          color: AppColors.accentGreen,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'PDF, TXT or Markdown - indexed on this device',
                        style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, this.onRetry});

  final ChatMessage message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == MessageRole.user;
    final isError = message.role == MessageRole.error;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: message.sources.isEmpty
              ? null
              : () => _showSources(context, message.sources),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.84,
            ),
            decoration: BoxDecoration(
              color: isUser ? AppColors.myBubble : AppColors.aiBubble,
              border: isUser ? null : Border.all(color: AppColors.cardBorder),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(isUser ? 18 : 5),
                bottomRight: Radius.circular(isUser ? 5 : 18),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isUser)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 5),
                    child: Text(
                      'DOCMIND',
                      style: TextStyle(
                        color: AppColors.accentGreen,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                if (message.isScanning)
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.gold,
                        ),
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Searching your document...',
                        style:
                        TextStyle(color: AppColors.muted, fontSize: 13.5),
                      ),
                    ],
                  )
                else
                  Text(
                    message.text,
                    style: TextStyle(
                      color: isError ? AppColors.error : AppColors.text,
                      fontSize: 14.5,
                      height: 1.5,
                    ),
                  ),
                if (message.sources.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Tap to view source',
                      style: TextStyle(color: AppColors.muted, fontSize: 11),
                    ),
                  ),
                if (onRetry != null) ...[
                  const SizedBox(height: 10),
                  _GradientButton(
                      label: 'Retry', onTap: onRetry!, compact: true),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSources(BuildContext context, List<SourceItem> sources) {
    if (sources.length == 1) {
      showSourceSheet(context, sources.first);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.sheetBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sources',
              style: TextStyle(
                color: AppColors.heading,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Tap a source to see the exact chunk.',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 14),
            for (final source in sources)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      showSourceSheet(context, source);
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.cardBorder),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '${source.label} - ${source.file}, ${source.page}',
                        style: const TextStyle(
                          color: AppColors.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.busy,
    required this.onAttach,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool busy;
  final VoidCallback onAttach;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          border: Border.all(color: AppColors.inputBorder),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            _RoundGradientButton(icon: Icons.add, onTap: onAttach),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: controller,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                style: const TextStyle(color: AppColors.heading, fontSize: 15),
                decoration: const InputDecoration(
                  hintText: 'Ask from your documents...',
                  hintStyle: TextStyle(color: AppColors.muted),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding:
                  EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _RoundGradientButton(
              icon: Icons.send,
              onTap: busy ? null : onSend,
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryDrawer extends StatelessWidget {
  const _HistoryDrawer({
    required this.userName,
    required this.history,
    required this.activeId,
    required this.onNew,
    required this.onOpen,
  });

  final String userName;
  final List<ChatSummary> history;
  final int activeId;
  final VoidCallback onNew;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: AppColors.sidebar,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'DocMind Local',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Your chats stay on this device',
                style: TextStyle(color: AppColors.sand, fontSize: 12),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: _GradientButton(label: '+ New chat', onTap: onNew),
              ),
              const SizedBox(height: 18),
              const Text(
                'CHAT HISTORY',
                style: TextStyle(
                  color: AppColors.sand,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 9),
              Expanded(
                child: history.isEmpty
                    ? const Text(
                  'No previous chats\nYour chats will appear here',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                )
                    : ListView(
                  children: [
                    for (final chat in history)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: chat.id == activeId
                              ? AppColors.gold.withOpacity(0.28)
                              : Colors.white.withOpacity(0.07),
                          borderRadius: BorderRadius.circular(13),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(13),
                            onTap: () => onOpen(chat.id),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                border: chat.id == activeId
                                    ? Border.all(color: AppColors.gold)
                                    : null,
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Column(
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    chat.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    chat.documentName.isEmpty
                                        ? 'No file attached yet'
                                        : chat.documentName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.sand,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(color: AppColors.cardBorder),
              const SizedBox(height: 10),
              Text(
                userName,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IndexingSheet extends StatelessWidget {
  const _IndexingSheet({required this.stage});

  final ValueNotifier<ImportStage> stage;

  static const _steps = [
    (Icons.description_outlined, 'File', 'Reading your file'),
    (Icons.text_snippet_outlined, 'Extract', 'Extracting text'),
    (Icons.view_agenda_outlined, 'Chunks', 'Splitting into chunks'),
    (Icons.hub_outlined, 'Embeddings', 'Creating embeddings on-device'),
    (Icons.check_circle_outline, 'Ready', 'Ready to answer'),
  ];

  int _indexFor(ImportStage value) => switch (value) {
    ImportStage.picking => 0,
    ImportStage.extracting => 1,
    ImportStage.chunking => 2,
    ImportStage.embedding => 3,
    ImportStage.done => 4,
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
      child: ValueListenableBuilder<ImportStage>(
        valueListenable: stage,
        builder: (context, value, _) {
          final active = _indexFor(value);
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: AppColors.cardBorder,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                _steps[active].$3,
                style: const TextStyle(
                  color: AppColors.heading,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Indexing happens on this device. The app stays smooth.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 26),
              Row(
                children: [
                  for (var i = 0; i < _steps.length; i++) ...[
                    if (i > 0)
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 450),
                          height: 3,
                          margin: const EdgeInsets.only(bottom: 22),
                          decoration: BoxDecoration(
                            gradient: i <= active
                                ? AppColors.buttonGradient
                                : null,
                            color: i <= active ? null : AppColors.cardBorder,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    _StepDot(
                      icon: _steps[i].$1,
                      label: _steps[i].$2,
                      state: i < active
                          ? _StepState.done
                          : i == active
                          ? _StepState.active
                          : _StepState.waiting,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 22),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: (active + 1) / _steps.length),
                  duration: const Duration(milliseconds: 550),
                  curve: Curves.easeOutCubic,
                  builder: (context, progress, _) =>
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 7,
                        backgroundColor: AppColors.cardBorder,
                        valueColor:
                        const AlwaysStoppedAnimation(AppColors.gold),
                      ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

enum _StepState { waiting, active, done }

class _StepDot extends StatefulWidget {
  const _StepDot({
    required this.icon,
    required this.label,
    required this.state,
  });

  final IconData icon;
  final String label;
  final _StepState state;

  @override
  State<_StepDot> createState() => _StepDotState();
}

class _StepDotState extends State<_StepDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.state == _StepState.active) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_StepDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state == _StepState.active && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (widget.state != _StepState.active && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final done = widget.state == _StepState.done;
    final active = widget.state == _StepState.active;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) => Transform.scale(
            scale: active ? 1 + _pulse.value * 0.14 : 1,
            child: child,
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: done || active ? AppColors.buttonGradient : null,
              color: done || active ? null : AppColors.aiBubble,
              border: Border.all(
                color: done || active
                    ? AppColors.gold
                    : AppColors.cardBorder,
              ),
            ),
            child: Icon(
              done ? Icons.check : widget.icon,
              color: done || active ? Colors.white : AppColors.muted,
              size: 21,
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          widget.label,
          style: TextStyle(
            color: active
                ? AppColors.goldLight
                : done
                ? AppColors.accentGreen
                : AppColors.muted,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// The one button style for the whole app: green-gold mix gradient.
class _GradientButton extends StatelessWidget {
  const _GradientButton({
    required this.label,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppColors.buttonGradient,
        borderRadius: BorderRadius.circular(compact ? 12 : 16),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(compact ? 12 : 16),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 14 : 22,
              vertical: compact ? 10 : 14,
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundGradientButton extends StatelessWidget {
  const _RoundGradientButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: AppColors.buttonGradient,
        shape: BoxShape.circle,
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }
}
