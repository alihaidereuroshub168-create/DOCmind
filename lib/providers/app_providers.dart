import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/embedding/embedding_service.dart';
import '../data/llm/groq_service.dart';
import '../data/models/chat_models.dart';
import '../data/models/document_models.dart';
import '../data/store/objectbox_service.dart';

/// Bottom navigation tab: 0 = Documents, 1 = Ask AI.
final tabProvider = StateProvider<int>((ref) => 0);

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
    state = [doc, ...state];
    return true;
  }

  void remove(String name) {
    objectBox.deleteDocument(name);
    state = state.where((d) => d.name != name).toList();
  }
}

final docsProvider =
StateNotifierProvider<DocsNotifier, List<ImportedDocument>>(
        (ref) => DocsNotifier());

class ChatState {
  const ChatState({required this.messages, this.busy = false});
  final List<ChatMessage> messages;
  final bool busy;

  ChatState copyWith({List<ChatMessage>? messages, bool? busy}) => ChatState(
    messages: messages ?? this.messages,
    busy: busy ?? this.busy,
  );
}

class ChatNotifier extends StateNotifier<ChatState> {
  ChatNotifier()
      : super(
    const ChatState(
      messages: [
        ChatMessage(
          role: MessageRole.ai,
          text:
          "Hi Hamza. I searched your local index and I'm ready. "
              'Ask me something from your imported documents.',
        ),
      ],
    ),
  );

  /// Calibrated on device: related questions scored 0.74-0.84 after
  /// keyword boost, unrelated 0.65-0.71. Below this adjusted score,
  /// Groq is not called and the guardrail reply is shown instead.
  static const _threshold = 0.70;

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

    state = state.copyWith(
      busy: true,
      messages: [
        ...state.messages,
        ChatMessage(role: MessageRole.user, text: q),
        const ChatMessage(role: MessageRole.ai, text: '', isScanning: true),
      ],
    );

    try {
      final vector = await EmbeddingService.instance.embed(q);
      // Hybrid retrieval: vector search for candidates, then a small
      // keyword boost so short questions ("which language does
      // flutter use") still rank the chunk containing those words
      // first. Calibrated on device: pure vector put a cricket chunk
      // (0.750) above the correct Flutter chunk (0.730).
      // Wide candidate pool: short questions embed weakly, so the
      // correct chunk may rank low on pure vector score. Keyword
      // boost then promotes it. HNSW keeps this fast.
      final candidates = objectBox.search(vector, k: 100);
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
        for (final w in keywords) {
          if (text.contains(w)) {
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
        return h.similarity + boost;
      }

      // True hybrid: also scan chunk text for keyword matches, so a
      // chunk the weak short-question embedding ranked very low can
      // still surface. Base score 0.62 + keyword boost.
      final pool = [...candidates];
      final seen = {
        for (final c in pool) '${c.documentName}|${c.page}|${c.text}',
      };
      if (keywords.isNotEmpty) {
        for (final doc in objectBox.loadDocuments()) {
          for (final chunk in doc.chunks) {
            final key = '${doc.name}|${chunk.page}|${chunk.text}';
            if (seen.contains(key)) continue;
            final text = chunk.text.toLowerCase();
            final hit = keywords.any(
                  (w) =>
              text.contains(w) ||
                  (synonyms[w]?.any(text.contains) ?? false),
            );
            if (hit) {
              pool.add(
                RetrievedChunk(
                  documentName: doc.name,
                  page: chunk.page,
                  text: chunk.text,
                  similarity: 0.62,
                ),
              );
            }
          }
        }
      }
      final ranked = pool
        ..sort((a, b) => adjusted(b).compareTo(adjusted(a)));
      final hits = ranked.take(4).toList();
      if (!mounted) return;

      if (hits.isEmpty || adjusted(hits.first) < _threshold) {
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
        _replaceLast(ChatMessage(role: MessageRole.ai, text: answer));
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
          text: answer.trim().isEmpty
              ? 'Not found in your documents.'
              : answer.trim().replaceAll('**', ''),
          sources: answer.contains('Not found in your documents')
              ? const []
              : [
            for (var i = 0; i < sources.length; i++)
              if (cited.isEmpty || cited.contains(i + 1)) sources[i],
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
      if (mounted) state = state.copyWith(busy: false);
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
