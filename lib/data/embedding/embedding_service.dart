import 'dart:math' as math;

import 'package:mediapipe_text/mediapipe_text.dart';

/// On-device text embeddings with MediaPipe's Universal Sentence
/// Encoder. The model is bundled in assets/mediapipe/ and runs fully
/// offline on the phone; no text ever leaves the device here.
class EmbeddingService {
  EmbeddingService._();

  static final EmbeddingService instance = EmbeddingService._();

  TextEmbedder? _embedder;

  /// Vector size reported by the model, known after the first embed.
  int? dimension;

  Future<TextEmbedder> _ensureEmbedder() async {
    final existing = _embedder;
    if (existing != null) return existing;
    final created = await TextEmbedder.create(
      TextEmbedderOptions(model: TextModels.universalSentenceEncoder),
    );
    _embedder = created;
    return created;
  }

  /// Turns [text] into a meaning vector (list of numbers).
  Future<List<double>> embed(String text) async {
    final embedder = await _ensureEmbedder();
    final result = await embedder.embed(text);
    final vector = result.embeddings.first.floatEmbedding;
    if (vector == null) {
      throw StateError('Embedding model returned no float vector.');
    }
    dimension = vector.length;
    return vector.toList();
  }

  /// Cosine similarity between two vectors: 1.0 = same meaning,
  /// near 0 = unrelated.
  static double cosineSimilarity(List<double> a, List<double> b) {
    var dot = 0.0;
    var normA = 0.0;
    var normB = 0.0;
    for (var i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }
    if (normA == 0 || normB == 0) return 0;
    return dot / (math.sqrt(normA) * math.sqrt(normB));
  }
}
