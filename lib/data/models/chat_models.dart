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

/// JSON helpers so a whole chat can be saved in history and
/// reopened exactly as it was.
extension SourceItemJson on SourceItem {
  Map<String, Object?> toJson() => {
    'label': label,
    'file': file,
    'page': page,
    'chunk': chunk,
    'score': score,
    'text': text,
  };

  static SourceItem fromJson(Map<String, dynamic> json) => SourceItem(
    label: json['label'] as String? ?? '',
    file: json['file'] as String? ?? '',
    page: json['page'] as String? ?? '',
    chunk: json['chunk'] as String? ?? '',
    score: json['score'] as String? ?? '',
    text: json['text'] as String? ?? '',
  );
}

extension ChatMessageJson on ChatMessage {
  Map<String, Object?> toJson() => {
    'role': role.name,
    'text': text,
    'sources': [for (final s in sources) s.toJson()],
  };

  static ChatMessage fromJson(Map<String, dynamic> json) => ChatMessage(
    role: MessageRole.values.firstWhere(
          (r) => r.name == json['role'],
      orElse: () => MessageRole.ai,
    ),
    text: json['text'] as String? ?? '',
    sources: [
      for (final s in (json['sources'] as List? ?? const []))
        SourceItemJson.fromJson((s as Map).cast<String, dynamic>()),
    ],
  );
}
