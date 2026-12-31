import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../store/objectbox_service.dart';

/// Thrown when the Groq call cannot produce an answer. [message] is
/// safe to show to the user.
class GroqException implements Exception {
  const GroqException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Streams answers from Groq's free tier using Server-Sent Events.
/// Only the retrieved chunks and the question leave the device.
///
/// The API key is supplied at run time, never hardcoded:
///   flutter run --dart-define=GROQ_API_KEY=gsk_...
class GroqService {
  GroqService._();

  static final GroqService instance = GroqService._();

  static const _apiKey = String.fromEnvironment('GROQ_API_KEY');
  // Llama models moved to Groq Enterprise; GPT-OSS 20B is on the
  // free tier and streams fast.
  static const _model = 'openai/gpt-oss-20b';
  static const _endpoint =
      'https://api.groq.com/openai/v1/chat/completions';

  bool get hasKey => _apiKey.isNotEmpty;

  /// Yields answer tokens as they arrive from Groq.
  Stream<String> streamAnswer({
    required String question,
    required List<RetrievedChunk> chunks,
  }) async* {
    if (!hasKey) {
      throw const GroqException(
        'Groq API key missing. Run the app with '
            '--dart-define=GROQ_API_KEY=your_key',
      );
    }

    final sources = StringBuffer();
    for (var i = 0; i < chunks.length; i++) {
      sources.writeln(
        '[Source ${i + 1}] (${chunks[i].documentName}, '
            'page ${chunks[i].page})\n${chunks[i].text}\n',
      );
    }

    final request = http.Request('POST', Uri.parse(_endpoint))
      ..headers.addAll({
        'Authorization': 'Bearer $_apiKey',
        'Content-Type': 'application/json',
      })
      ..body = jsonEncode({
        'model': _model,
        'stream': true,
        'temperature': 0.2,
        'max_tokens': 300,
        'messages': [
          {
            'role': 'system',
            'content':
            'You are DocMind, a document assistant. Answer ONLY '
                'from the sources provided. Cite every fact inline '
                'like [Source 1]. If the sources do not contain '
                'the answer, reply exactly: '
                'Not found in your documents. '
                'Never use outside knowledge. Keep answers short '
                'and clear, at most about 80 words. Plain text '
                'only: no markdown, no bold, no bullet symbols, '
                'no lists. Do not quote long passages. If the '
                'question is vague or general, such as asking '
                'what the document contains, briefly summarise '
                'the main topics found in the sources in two or '
                'three sentences instead of listing sections.',
          },
          {
            'role': 'user',
            'content': 'Sources:\n$sources\nQuestion: $question',
          },
        ],
      });

    final client = http.Client();
    try {
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 401) {
        throw const GroqException(
          'Groq rejected the API key. Check the key in your run '
              'command and try again.',
        );
      }
      if (response.statusCode == 429) {
        throw const GroqException(
          'Groq free-tier limit reached for now. Wait a minute and '
              'try again.',
        );
      }
      if (response.statusCode != 200) {
        final body = await response.stream.bytesToString();
        throw GroqException(
          'Groq returned an error (${response.statusCode}). $body',
        );
      }

      // SSE: lines like `data: {"choices":[{"delta":{"content":".."}}]}`
      // ending with `data: [DONE]`.
      await for (final line in response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
        final trimmed = line.trim();
        if (!trimmed.startsWith('data:')) continue;
        final payload = trimmed.substring(5).trim();
        if (payload == '[DONE]') break;
        try {
          final json = jsonDecode(payload) as Map<String, dynamic>;
          final choices = json['choices'] as List<dynamic>?;
          if (choices == null || choices.isEmpty) continue;
          final delta =
          (choices.first as Map<String, dynamic>)['delta']
          as Map<String, dynamic>?;
          final token = delta?['content'] as String?;
          if (token != null && token.isNotEmpty) yield token;
        } catch (_) {
          // Ignore a malformed keep-alive line and keep streaming.
        }
      }
    } on SocketException {
      throw const GroqException(
        'Connection lost while streaming.\nYour documents and local '
            'index are safe. Check the internet connection and try again.',
      );
    } on TimeoutException {
      throw const GroqException(
        'Groq took too long to respond. Check the internet '
            'connection and try again.',
      );
    } finally {
      client.close();
    }
  }
}
