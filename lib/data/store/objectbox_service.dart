import 'package:path_provider/path_provider.dart';

import '../../objectbox.g.dart';
import '../models/document_models.dart';
import 'entities.dart';

/// A chunk returned by vector search, with how close it is to the
/// question. [similarity] is cosine similarity: higher = closer
/// meaning. ObjectBox reports cosine distance, so similarity is
/// 1 - distance.
class RetrievedChunk {
  const RetrievedChunk({
    required this.documentName,
    required this.page,
    required this.text,
    required this.similarity,
  });

  final String documentName;
  final int page;
  final String text;
  final double similarity;
}

/// The app-wide store, opened in main() before runApp.
late final ObjectBoxService objectBox;

/// Owns the ObjectBox store: documents, chunks and their embedding
/// vectors, persisted on the device.
class ObjectBoxService {
  ObjectBoxService._(this._store);

  final Store _store;

  static ObjectBoxService? _instance;

  static Future<ObjectBoxService> init() async {
    final existing = _instance;
    if (existing != null) return existing;
    final dir = await getApplicationDocumentsDirectory();
    final store = await openStore(directory: '${dir.path}/objectbox');
    final service = ObjectBoxService._(store);
    service._migrateProfiles();
    service._restoreSpace();
    _instance = service;
    return service;
  }

  /// Documents imported before profiles existed belong to the
  /// default 'Personal' space.
  void _migrateProfiles() {
    final docs = _documents
        .getAll()
        .where((e) => e.profile.isEmpty)
        .toList();
    for (final e in docs) {
      e.profile = 'Personal';
    }
    if (docs.isNotEmpty) _documents.putMany(docs);
    final chunks =
    _chunks.getAll().where((e) => e.profile.isEmpty).toList();
    for (final e in chunks) {
      e.profile = 'Personal';
    }
    if (chunks.isNotEmpty) _chunks.putMany(chunks);
  }

  /// No profile selection screen: reopen the space that already
  /// holds documents (most recently used), so existing files show
  /// on the main screen exactly as before.
  void _restoreSpace() {
    final docs = _documents.getAll()
      ..sort((a, b) => b.importedAtMillis.compareTo(a.importedAtMillis));
    currentProfile = docs.isEmpty ? 'Personal' : docs.first.profile;
    if (currentProfile.isEmpty) currentProfile = 'Personal';
  }

  /// The active person's space. Every read/write below is scoped
  /// to this profile, so different people using the same app never
  /// see or search each other's documents.
  String currentProfile = '';

  Box<DocumentEntity> get _documents => _store.box<DocumentEntity>();
  Box<ChunkEntity> get _chunks => _store.box<ChunkEntity>();
  Box<ChatEntity> get _chats => _store.box<ChatEntity>();

  bool hasDocument(String name) {
    final query = _documents
        .query(DocumentEntity_.name
        .equals(name)
        .and(DocumentEntity_.profile.equals(currentProfile)))
        .build();
    try {
      return query.count() > 0;
    } finally {
      query.close();
    }
  }

  /// Saves a document and all its chunks with embeddings in one
  /// transaction, so a failure never leaves a half-imported document.
  void saveDocument(
      ImportedDocument doc,
      List<List<double>> embeddings,
      ) {
    _store.runInTransaction(TxMode.write, () {
      _documents.put(
        DocumentEntity(
          name: doc.name,
          extension: doc.extension,
          sizeBytes: doc.sizeBytes,
          pageCount: doc.pageCount,
          chunkCount: doc.chunkCount,
          importedAtMillis: doc.importedAt.millisecondsSinceEpoch,
          profile: currentProfile,
        ),
      );
      _chunks.putMany([
        for (var i = 0; i < doc.chunks.length; i++)
          ChunkEntity(
            documentName: doc.name,
            chunkIndex: doc.chunks[i].index,
            page: doc.chunks[i].page,
            text: doc.chunks[i].text,
            profile: currentProfile,
            embedding: embeddings[i],
          ),
      ]);
    });
  }

  /// All saved documents, newest first, WITHOUT chunk texts.
  /// The UI only needs names and counts; loading every chunk of a
  /// large document into memory is wasteful.
  List<ImportedDocument> loadDocuments() {
    final query = _documents
        .query(DocumentEntity_.profile.equals(currentProfile))
        .build();
    final entities = query.find()
      ..sort((a, b) => b.importedAtMillis.compareTo(a.importedAtMillis));
    query.close();
    return [
      for (final e in entities)
        ImportedDocument(
          name: e.name,
          extension: e.extension,
          sizeBytes: e.sizeBytes,
          pageCount: e.pageCount,
          importedAt: DateTime.fromMillisecondsSinceEpoch(e.importedAtMillis),
          chunks: const [],
          storedChunkCount: e.chunkCount,
        ),
    ];
  }

  /// Chunks whose text contains any of [words], queried in the
  /// database so only matching chunks enter memory. Capped per word
  /// so a common word in a huge document cannot flood RAM.
  List<RetrievedChunk> keywordChunks(Iterable<String> words,
      {String? documentName}) {
    final byId = <int, RetrievedChunk>{};
    for (final word in words) {
      var condition = ChunkEntity_.profile
          .equals(currentProfile)
          .and(ChunkEntity_.text.contains(word, caseSensitive: false));
      if (documentName != null) {
        condition =
            condition.and(ChunkEntity_.documentName.equals(documentName));
      }
      final query = _chunks.query(condition).build();
      query.limit = 200;
      try {
        for (final c in query.find()) {
          byId[c.id] = RetrievedChunk(
            documentName: c.documentName,
            page: c.page,
            text: c.text,
            similarity: 0.62,
          );
        }
      } finally {
        query.close();
      }
    }
    return byId.values.toList();
  }

  /// All profile names that have documents, plus the current one.
  List<String> profiles() {
    final names = <String>{if (currentProfile.isNotEmpty) currentProfile};
    for (final e in _documents.getAll()) {
      if (e.profile.isNotEmpty && e.profile != 'Personal') {
        names.add(e.profile);
      }
    }
    return names.toList()..sort();
  }

  /// First named profile claims documents imported before profiles
  /// existed (stored under the old default), so nothing is lost and
  /// no default profile card is shown.
  void claimLegacyDocuments(String profile) {
    final docs = _documents
        .getAll()
        .where((e) => e.profile == 'Personal')
        .toList();
    for (final e in docs) {
      e.profile = profile;
    }
    if (docs.isNotEmpty) _documents.putMany(docs);
    final chunks =
    _chunks.getAll().where((e) => e.profile == 'Personal').toList();
    for (final e in chunks) {
      e.profile = profile;
    }
    if (chunks.isNotEmpty) _chunks.putMany(chunks);
  }

  /// Removes a document and every chunk belonging to it, from the
  /// current profile only. Other profiles' data is untouched.
  void deleteDocument(String name) {
    _store.runInTransaction(TxMode.write, () {
      final docQuery = _documents
          .query(DocumentEntity_.name
          .equals(name)
          .and(DocumentEntity_.profile.equals(currentProfile)))
          .build();
      try {
        _documents.removeMany(docQuery.findIds());
      } finally {
        docQuery.close();
      }
      final chunkQuery = _chunks
          .query(ChunkEntity_.documentName
          .equals(name)
          .and(ChunkEntity_.profile.equals(currentProfile)))
          .build();
      try {
        _chunks.removeMany(chunkQuery.findIds());
      } finally {
        chunkQuery.close();
      }
    });
  }

  /// Vector search: the [k] chunks whose meaning is closest to
  /// [queryVector], best first.
  List<RetrievedChunk> search(List<double> queryVector,
      {int k = 4, String? documentName}) {
    var condition = ChunkEntity_.profile
        .equals(currentProfile)
        .and(ChunkEntity_.embedding.nearestNeighborsF32(queryVector, k));
    if (documentName != null) {
      condition =
          condition.and(ChunkEntity_.documentName.equals(documentName));
    }
    final query = _chunks.query(condition).build();
    try {
      return [
        for (final hit in query.findWithScores())
          RetrievedChunk(
            documentName: hit.object.documentName,
            page: hit.object.page,
            text: hit.object.text,
            similarity: 1 - hit.score,
          ),
      ];
    } finally {
      query.close();
    }
  }

  /// Saved chats for the current profile, newest first.
  List<ChatEntity> loadChats() {
    final query =
    _chats.query(ChatEntity_.profile.equals(currentProfile)).build();
    try {
      return query.find()
        ..sort((a, b) => b.updatedAtMillis.compareTo(a.updatedAtMillis));
    } finally {
      query.close();
    }
  }

  /// Creates or updates one chat in the history. Returns its id.
  int saveChat({
    required int id,
    required String title,
    required String documentName,
    required String messagesJson,
  }) {
    return _chats.put(
      ChatEntity(
        id: id,
        profile: currentProfile,
        title: title,
        documentName: documentName,
        messagesJson: messagesJson,
        updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  void deleteChat(int id) => _chats.remove(id);

  /// Evenly spread sample of a document's chunks, for overview
  /// questions like "what is in this document?".
  List<RetrievedChunk> sampleChunks(String documentName, {int max = 8}) {
    final query = _chunks
        .query(ChunkEntity_.profile
        .equals(currentProfile)
        .and(ChunkEntity_.documentName.equals(documentName)))
        .build();
    try {
      final all = query.find()
        ..sort((a, b) => a.chunkIndex.compareTo(b.chunkIndex));
      if (all.length <= max) {
        return [
          for (final c in all)
            RetrievedChunk(
              documentName: c.documentName,
              page: c.page,
              text: c.text,
              similarity: 0.80,
            ),
        ];
      }
      final step = all.length / max;
      return [
        for (var i = 0; i < max; i++)
              () {
            final c = all[(i * step).floor()];
            return RetrievedChunk(
              documentName: c.documentName,
              page: c.page,
              text: c.text,
              similarity: 0.80,
            );
          }(),
      ];
    } finally {
      query.close();
    }
  }
}
