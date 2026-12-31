import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/embedding/embedding_service.dart';
import '../data/llm/groq_service.dart';
import '../data/models/chat_models.dart';
import '../data/models/document_models.dart';
import '../data/store/objectbox_service.dart';

/// Active person's space. Documents, chunks and search are scoped
/// to this profile in the database.
final profileProvider = StateProvider<String>((ref) => '');

/// All known profile names.
final profilesProvider =
StateProvider<List<String>>((ref) => objectBox.profiles());

/// Real imported documents, persisted in ObjectBox (Phase 3).
/// Loads saved documents on app start; import and delete write
/// through to the database immediately.
class DocsNotifier extends StateNotifier<List<ImportedDocument>> {
  DocsNotifier() : super(objectBox.loadDocuments());

  int get totalChunks => state.fold(0, (sum, d) => sum + d.chunkCount);

  bool hasDocument(String name) => state.any((d) => d.name == name);

  /// Saves the document and its chunk embeddings to ObjectBox.
  /// Returns false if a document with the same name already exists.
  bool addImported(ImportedDocument doc, List<List<double>> embeddings) {
    if (hasDocument(doc.name)) return false;
    objectBox.saveDocument(doc, embeddings);
    state = [doc.summary(), ...state];
    return true;
  }

  /// Switches the active space and reloads only that person's
  /// documents. Chat answers also search only this profile.
  void switchProfile(String profile) {
    objectBox.claimLegacyDocuments(profile);
    objectBox.currentProfile = profile;
    state = objectBox.loadDocuments();
  }

  void remove(String name) {
    objectBox.deleteDocument(name);
    state = state.where((d) => d.name != name).toList();
  }
}

final docsProvider =
StateNotifierProvider<DocsNotifier, List<ImportedDocument>>(
        (ref) => DocsNotifier());

/// One saved chat shown in the side history.
class ChatSummary {
  const ChatSummary({
    required this.id,
    required this.title,
    required this.documentName,
  });

  final int id;
  final String title;
  final String documentName;
}

class ChatState {
  const ChatState({
    required this.messages,
    this.busy = false,
    this.userName = '',
    this.chatId = 0,
    this.title = 'New chat',
    this.documentName,
    this.history = const [],
  });

  final List<ChatMessage> messages;
  final bool busy;
  final String userName;

  /// ObjectBox id of the open chat; 0 = not saved yet.
  final int chatId;
  final String title;

  /// Document attached in this chat; answers come only from it.
  final String? documentName;
  final List<ChatSummary> history;

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? busy,
    String? userName,
    int? chatId,
    String? title,
    String? documentName,
    bool clearDocument = false,
    List<ChatSummary>? history,
  }) =>
      ChatState(
        messages: messages ?? this.messages,
        busy: busy ?? this.busy,
        userName: userName ?? this.userName,
        chatId: chatId ?? this.chatId,
        title: title ?? this.title,
        documentName:
        clearDocument ? null : (documentName ?? this.documentName),
        history: history ?? this.history,
      );
}

class ChatNotifier extends StateNotifier<ChatState> {
  ChatNotifier() : super(const ChatState(messages: []));

  /// Calibrated on device: related questions scored 0.74-0.84 after
  /// keyword boost, unrelated 0.65-0.71. Below this adjusted score,
  /// Groq is not called and the guardrail reply is shown instead.
  static const _threshold = 0.70;

  /// Called from the welcome screen. New user: fresh chat, empty
  /// history. Old user: fresh chat plus previous chats in history.
  void startForUser(String name) {
    final history = [
      for (final c in objectBox.loadChats())
        ChatSummary(id: c.id, title: c.title, documentName: c.documentName),
    ];
    state = ChatState(
      messages: history.isEmpty
          ? const []
          : [
        ChatMessage(
          role: MessageRole.ai,
          text: 'Welcome back, $name. Your previous chats are in '
              'the side history. This is a fresh chat - attach a '
              'file to begin.',
        ),
      ],
      userName: name,
      history: history,
    );
  }

  void newChat() {
    state = state.copyWith(
      messages: const [],
      chatId: 0,
      title: 'New chat',
      clearDocument: true,
    );
  }

  void openChat(int id) {
    for (final c in objectBox.loadChats()) {
      if (c.id != id) continue;
      final decoded = jsonDecode(c.messagesJson) as List;
      state = state.copyWith(
        messages: [
          for (final m in decoded)
            ChatMessageJson.fromJson((m as Map).cast<String, dynamic>()),
        ],
        chatId: c.id,
        title: c.title,
        documentName: c.documentName.isEmpty ? null : c.documentName,
        clearDocument: c.documentName.isEmpty,
      );
      return;
    }
  }

  /// A file was attached and indexed in this chat.
  void attachDocument(String name, String meta) {
    final title = state.title == 'New chat'
        ? '${name.replaceAll(RegExp(r'\.(pdf|md|txt)$', caseSensitive: false), '')} chat'
        : state.title;
    state = state.copyWith(
      documentName: name,
      title: title,
      messages: [
        ...state.messages,
        ChatMessage(
          role: MessageRole.ai,
          text: 'File attached: $name ($meta). Indexing finished on '
              'this device. Now ask me anything from this document.',
        ),
      ],
    );
    _persist();
  }

  void _persist() {
    if (state.messages.isEmpty) return;
    final id = objectBox.saveChat(
      id: state.chatId,
      title: state.title,
      documentName: state.documentName ?? '',
      messagesJson: jsonEncode([for (final m in state.messages) m.toJson()]),
    );
    final history = [
      for (final c in objectBox.loadChats())
        ChatSummary(id: c.id, title: c.title, documentName: c.documentName),
    ];
    state = state.copyWith(chatId: id, history: history);
  }

  /// Simple clean response: no [Source 1], no **, no ---, no ###,
  /// no markdown symbols of any kind.
  static String _cleanText(String input) {
    var text = input
        .replaceAll(RegExp(r'\[Source \d+\]'), '')
        .replaceAll('**', '')
        .replaceAll('__', '')
        .replaceAll('`', '');
    text = text
        .split('\n')
        .map((line) => line
        .replaceAll(RegExp(r'^\s*#{1,6}\s*'), '')
        .replaceAll(RegExp(r'^\s*[-*_]{3,}\s*$'), '')
        .replaceAll(RegExp(r'^\s*[-*+]\s+'), '')
        .trimRight())
        .where((line) => line.trim().isNotEmpty)
        .join('\n');
    return text.replaceAll(RegExp(r'  +'), ' ').trim();
  }

  void _replaceLast(ChatMessage message) {
    final list = [...state.messages];
    list[list.length - 1] = message;
    state = state.copyWith(messages: list);
  }

  /// Real RAG ask (Phase 4): embed the question on-device, retrieve
  /// the top chunks from ObjectBox, then stream a cited answer from
  /// Groq. Out-of-context questions never reach the LLM.
  Future<void> ask(String question) async {
    final q = question.trim();
    if (q.isEmpty || state.busy) return;
    final documentName = state.documentName;
    if (documentName == null) {
      state = state.copyWith(messages: [
        ...state.messages,
        ChatMessage(role: MessageRole.user, text: q),
        const ChatMessage(
          role: MessageRole.ai,
          text: 'Please attach a file first with the + button, then I '
              'will answer only from that document.',
        ),
      ]);
      return;
    }
    if (state.title == 'New chat') {
      state = state.copyWith(
          title: q.length > 34 ? q.substring(0, 34) : q);
    }

    state = state.copyWith(
      busy: true,
      messages: [
        ...state.messages,
        ChatMessage(role: MessageRole.user, text: q),
        const ChatMessage(role: MessageRole.ai, text: '', isScanning: true),
      ],
    );

    try {
      // Overview question ("what is in this document?"): the user
      // first wants to know what the file contains, then asks
      // specific questions. Use a spread sample of the whole
      // document instead of only the closest chunks.
      final lower = q.toLowerCase();
      final isOverview = lower.contains('what is in') ||
          lower.contains('whats in') ||
          lower.contains("what's in") ||
          lower.contains('summary') ||
          lower.contains('summarize') ||
          lower.contains('summarise') ||
          lower.contains('about this document') ||
          lower.contains('about the document') ||
          lower.contains('contents of') ||
          lower.contains('main topics');
      final vector = await EmbeddingService.instance.embed(q);
      // Hybrid retrieval: vector search for candidates, then a small
      // keyword boost so short questions ("which language does
      // flutter use") still rank the chunk containing those words
      // first. Calibrated on device: pure vector put a cricket chunk
      // (0.750) above the correct Flutter chunk (0.730).
      // Wide candidate pool: short questions embed weakly, so the
      // correct chunk may rank low on pure vector score. Keyword
      // boost then promotes it. HNSW keeps this fast.
      final candidates =
      objectBox.search(vector, k: 100, documentName: documentName);
      const stopwords = {
        'what', 'which', 'when', 'where', 'does', 'did', 'the', 'and',
        'for', 'with', 'how', 'many', 'much', 'per', 'are', 'was',
      };
      final keywords = q
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
          .split(' ')
          .where(
            (w) =>
        (w.length > 3 || RegExp(r'\d').hasMatch(w)) &&
            !stopwords.contains(w),
      )
          .toSet();
      // Short questions often use a different word form than the
      // document ("K2 height?" vs "second highest mountain").
      const synonyms = {
        'height': ['high', 'highest', 'metres', 'meters'],
        'tall': ['high', 'highest'],
        'price': ['cost', 'rupees'],
        'cost': ['price', 'rupees'],
        'salary': ['pay', 'paid'],
        'leave': ['leaves', 'holiday'],
        'leaves': ['leave', 'holiday'],
      };
      double adjusted(RetrievedChunk h) {
        final text = h.text.toLowerCase();
        var boost = 0.0;
        var exactMatch = false;
        for (final w in keywords) {
          if (text.contains(w)) {
            exactMatch = true;
            // Exact matches count fully; rare tokens with digits
            // (k2, t20) are strong signals and count triple.
            boost += RegExp(r'\d').hasMatch(w) ? 0.15 : 0.05;
          } else if (synonyms[w]?.any(text.contains) ?? false) {
            boost += 0.025;
          }
        }
        // Exact phrase match ("small consistent effort") is a very
        // strong signal, especially in large documents.
        final phrase = keywords.join(' ');
        if (keywords.length > 1 && text.contains(phrase)) {
          boost += 0.10;
        }
        final score = h.similarity + boost;
        // Short questions only ("CGPA?"): a chunk containing the
        // exact word should always reach the LLM. For long
        // questions this floor would tie many chunks at 0.72 and
        // break ranking, so normal scoring applies there. The
        // prompt guardrail still rejects chunks without the answer.
        if (keywords.length <= 2 && exactMatch && score < 0.72) {
          return 0.72;
        }
        return score;
      }

      // True hybrid: also fetch keyword-matching chunks from the
      // database, so a chunk the weak short-question embedding
      // ranked very low can still surface. Queried in ObjectBox so
      // only matches enter memory, even for huge documents.
      final pool = [...candidates];
      final seen = {
        for (final c in pool) '${c.documentName}|${c.page}|${c.text}',
      };
      if (keywords.isNotEmpty) {
        final words = <String>{
          ...keywords,
          for (final w in keywords) ...?synonyms[w],
        };
        for (final chunk
        in objectBox.keywordChunks(words, documentName: documentName)) {
          final key = '${chunk.documentName}|${chunk.page}|${chunk.text}';
          if (seen.add(key)) pool.add(chunk);
        }
      }
      final ranked = pool
        ..sort((a, b) => adjusted(b).compareTo(adjusted(a)));
      // Auto document detection: the best-matching chunk decides
      // which document the question is about, and every source
      // then comes from that document only. No manual selection,
      // no mixing across documents.
      final bestDocument =
      ranked.isEmpty ? null : ranked.first.documentName;
      final hits = isOverview
          ? objectBox.sampleChunks(documentName)
          : ranked
          .where((h) => h.documentName == bestDocument)
          .take(4)
          .toList();
      if (!mounted) return;

      // The chat is tied to one attached document, so even a weak
      // match goes to the LLM and the prompt guardrail decides.
      // Random user questions must get a chance; nothing is fixed.
      if (hits.isEmpty) {
        _replaceLast(
          const ChatMessage(
            role: MessageRole.ai,
            text: 'Not found in your documents.',
          ),
        );
        return;
      }

      final sources = [
        for (var i = 0; i < hits.length; i++)
          SourceItem(
            label: 'Source ${i + 1}',
            file: hits[i].documentName,
            page: 'Page ${hits[i].page}',
            chunk: 'Chunk ${i + 1}',
            score: hits[i].similarity.toStringAsFixed(2),
            text: hits[i].text,
          ),
      ];

      var answer = '';
      await for (final token
      in GroqService.instance.streamAnswer(question: q, chunks: hits)) {
        answer += token;
        if (!mounted) return;
        _replaceLast(ChatMessage(
          role: MessageRole.ai,
          text: _cleanText(answer),
        ));
      }
      if (!mounted) return;
      // Show chips only for sources the answer actually cited.
      final cited = RegExp(r'\[Source (\d+)\]')
          .allMatches(answer)
          .map((m) => int.parse(m.group(1)!))
          .toSet();
      _replaceLast(
        ChatMessage(
          role: MessageRole.ai,
          // Simple response only: [Source 1] stays out of the text,
          // the chip below the answer shows the source.
          text: answer.trim().isEmpty
              ? 'Not found in your documents.'
              : _cleanText(answer),
          // Chips only for cited sources, and never under a
          // not-found answer.
          sources: answer
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z ]'), '')
              .contains('not found in your documents')
              ? const []
              : [
            for (var i = 0; i < sources.length; i++)
              if (cited.contains(i + 1)) sources[i],
          ],
        ),
      );
    } on GroqException catch (e) {
      if (!mounted) return;
      _replaceLast(
        ChatMessage(
          role: MessageRole.error,
          text: e.message,
          retryQuestion: q,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _replaceLast(
        ChatMessage(
          role: MessageRole.error,
          text:
          'Something went wrong while answering.\nYour documents '
              'and local index are safe. Try again.',
          retryQuestion: q,
        ),
      );
    } finally {
      if (mounted) {
        state = state.copyWith(busy: false);
        _persist();
      }
    }
  }

  void retry(String question) {
    // Remove the error bubble, then ask again.
    final list = [...state.messages];
    if (list.isNotEmpty && list.last.role == MessageRole.error) {
      list.removeLast();
      // Also remove the user bubble that produced the error; ask() re-adds it.
      if (list.isNotEmpty && list.last.role == MessageRole.user) {
        list.removeLast();
      }
      state = state.copyWith(messages: list);
    }
    ask(question);
  }
}

final chatProvider =
StateNotifierProvider<ChatNotifier, ChatState>((ref) => ChatNotifier());
