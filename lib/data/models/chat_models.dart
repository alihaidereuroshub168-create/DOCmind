/// Chat UI models: messages and their cited sources.

class SourceItem {
  const SourceItem({
    required this.label,
    required this.file,
    required this.page,
    required this.chunk,
    required this.score,
    required this.text,
  });

  final String label;
  final String file;
  final String page;
  final String chunk;
  final String score;
  final String text;
}

enum MessageRole { user, ai, error }

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.text,
    this.sources = const [],
    this.retryQuestion,
    this.isScanning = false,
  });

  final MessageRole role;
  final String text;
  final List<SourceItem> sources;
  final String? retryQuestion;
  final bool isScanning;

  ChatMessage copyWith({
    String? text,
    List<SourceItem>? sources,
    bool? isScanning,
  }) =>
      ChatMessage(
        role: role,
        text: text ?? this.text,
        sources: sources ?? this.sources,
        retryQuestion: retryQuestion,
        isScanning: isScanning ?? this.isScanning,
      );
}

