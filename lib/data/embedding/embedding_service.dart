/// On-device embeddings with all-MiniLM-L6-v2 through ONNX Runtime.
///
/// The model (23 MB, quantized) and its WordPiece vocabulary live in
/// assets/models/. Text is tokenized here in Dart, run through the
/// model on the phone, mean-pooled over real tokens and L2-normalized,
/// giving a 384-number vector. Nothing leaves the device.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

class EmbeddingService {
  EmbeddingService._();
  static final EmbeddingService instance = EmbeddingService._();

  OrtSession? _session;
  Map<String, int>? _vocab;
  int dimension = 384;

  Future<void> _ensureReady() async {
    if (_session != null && _vocab != null) return;
    final vocabText = await rootBundle.loadString('assets/models/vocab.txt');
    final lines = vocabText.split('\n');
    _vocab = {
      for (var i = 0; i < lines.length; i++)
        if (lines[i].trim().isNotEmpty) lines[i].trim(): i,
    };
    _session = await OnnxRuntime()
        .createSessionFromAsset('assets/models/model_quantized.onnx');
  }

  /// BERT WordPiece tokenization (uncased), max 256 tokens.
  List<int> _tokenize(String text) {
    final vocab = _vocab!;
    final unk = vocab['[UNK]'] ?? 100;
    final ids = <int>[vocab['[CLS]'] ?? 101];
    final words = text
        .toLowerCase()
        .replaceAll(RegExp(r'([^\w\s])'), r' $1 ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty);
    for (final word in words) {
      if (ids.length >= 254) break;
      if (vocab.containsKey(word)) {
        ids.add(vocab[word]!);
        continue;
      }
      // Split unknown words into ## pieces, longest match first.
      var start = 0;
      final pieces = <int>[];
      var failed = false;
      while (start < word.length) {
        var end = word.length;
        int? found;
        while (end > start) {
          final piece =
          start == 0 ? word.substring(start, end) : '##${word.substring(start, end)}';
          if (vocab.containsKey(piece)) {
            found = vocab[piece];
            break;
          }
          end--;
        }
        if (found == null) {
          failed = true;
          break;
        }
        pieces.add(found);
        start = end;
      }
      if (failed) {
        ids.add(unk);
      } else {
        ids.addAll(pieces);
      }
    }
    ids.add(vocab['[SEP]'] ?? 102);
    return ids;
  }

  /// Returns the normalized 384-dimension embedding for [text].
  Future<List<double>> embed(String text) async {
    await _ensureReady();
    final ids = _tokenize(text);
    final length = ids.length;
    final inputs = {
      'input_ids': await OrtValue.fromList(Int64List.fromList(ids), [1, length]),
      'attention_mask':
      await OrtValue.fromList(Int64List.fromList(List<int>.filled(length, 1)), [1, length]),
      'token_type_ids':
      await OrtValue.fromList(Int64List.fromList(List<int>.filled(length, 0)), [1, length]),
    };
    final outputs = await _session!.run(inputs);
    final raw = await outputs.values.first.asList();
    // raw shape: [1][tokens][384] - mean pool over tokens, then normalize.
    final tokens = (raw as List).first as List;
    final pooled = List<double>.filled(384, 0);
    for (final token in tokens) {
      final vector = token as List;
      for (var i = 0; i < 384; i++) {
        pooled[i] += (vector[i] as num).toDouble();
      }
    }
    var norm = 0.0;
    for (var i = 0; i < 384; i++) {
      pooled[i] /= tokens.length;
      norm += pooled[i] * pooled[i];
    }
    norm = math.sqrt(norm);
    if (norm > 0) {
      for (var i = 0; i < 384; i++) {
        pooled[i] /= norm;
      }
    }
    dimension = 384;
    return pooled;
  }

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
