import 'package:objectbox/objectbox.dart';

/// One imported document, owned by one profile.
@Entity()
class DocumentEntity {
  DocumentEntity({
    this.id = 0,
    required this.name,
    this.profile = 'Personal',
    required this.extension,
    required this.sizeBytes,
    required this.pageCount,
    required this.chunkCount,
    required this.importedAtMillis,
  });

  @Id()
  int id;

  String name;
  String profile;
  String extension;
  int sizeBytes;
  int pageCount;
  int chunkCount;
  int importedAtMillis;
}

/// One text chunk with its on-device embedding vector.
/// Dimension 100 = MediaPipe Universal Sentence Encoder.
/// (Will become 384 when MiniLM ONNX is implemented.)
@Entity()
class ChunkEntity {
  ChunkEntity({
    this.id = 0,
    required this.documentName,
    this.profile = 'Personal',
    required this.chunkIndex,
    required this.page,
    required this.text,
    this.embedding,
  });

  @Id()
  int id;

  String documentName;
  String profile;
  int chunkIndex;

  /// 1-based PDF page; 1 for TXT/MD.
  int page;
  String text;

  @Property(type: PropertyType.floatVector)
  @HnswIndex(dimensions: 384, distanceType: VectorDistanceType.cosine)
  List<double>? embedding;
}

/// One saved chat in the side history, owned by one profile.
/// Messages are stored as JSON so the whole chat reopens as it was.
@Entity()
class ChatEntity {
  ChatEntity({
    this.id = 0,
    required this.profile,
    required this.title,
    this.documentName = '',
    required this.messagesJson,
    required this.updatedAtMillis,
  });

  @Id()
  int id;

  String profile;
  String title;

  /// The document attached in this chat ('' = none yet).
  String documentName;
  String messagesJson;
  int updatedAtMillis;
}
