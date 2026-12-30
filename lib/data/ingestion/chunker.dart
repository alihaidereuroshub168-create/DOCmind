/// Splits long text into overlapping chunks of ~500-600 characters
/// with ~80 characters of overlap, so a sentence cut at a chunk
/// boundary still appears whole in the neighbouring chunk.
///
/// Pure Dart with no Flutter imports, so it can run inside a
/// background isolate via `compute()` and the UI never freezes.

const int kChunkSize = 560;
const int kChunkOverlap = 80;

String normalizeText(String raw) {
  return raw
      .replaceAll('\r\n', '\n')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

List<String> chunkText(
    String raw, {
      int size = kChunkSize,
      int overlap = kChunkOverlap,
    }) {
  final text = normalizeText(raw);
  if (text.isEmpty) return const [];
  if (text.length <= size) return [text];

  final chunks = <String>[];
  var start = 0;

  while (start < text.length) {
    var end = start + size;
    if (end >= text.length) {
      end = text.length;
    } else {
      // Prefer ending at a sentence or paragraph boundary near the
      // target size instead of cutting mid-sentence.
      final windowStart = start + (size * 0.6).floor();
      final slice = text.substring(windowStart, end);
      var cut = slice.lastIndexOf('. ');
      if (cut < 0) cut = slice.lastIndexOf('\n');
      if (cut < 0) cut = slice.lastIndexOf(' ');
      if (cut > 0) end = windowStart + cut + 1;
    }

    final chunk = text.substring(start, end).trim();
    if (chunk.isNotEmpty) chunks.add(chunk);

    if (end >= text.length) break;

    // Step back by the overlap, then move forward to a word boundary
    // so the next chunk does not start mid-word.
    var next = end - overlap;
    if (next <= start) next = end;
    while (next < text.length && text[next] != ' ' && text[next] != '\n') {
      next++;
    }
    start = next + 1;
  }

  return chunks;
}

/// Top-level entry point for `compute()` — chunks one page of text.
List<String> chunkPageInIsolate(String pageText) => chunkText(pageText);
