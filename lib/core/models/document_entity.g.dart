// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'document_entity.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class DocumentEntityAdapter extends TypeAdapter<DocumentEntity> {
  @override
  final typeId = 0;

  @override
  DocumentEntity read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return DocumentEntity(
      id: fields[0] as String,
      name: fields[1] as String,
      path: fields[2] as String,
      extension: fields[3] as String,
      size: (fields[4] as num).toInt(),
      pageCount: fields[5] == null ? 0 : (fields[5] as num).toInt(),
      language: fields[6] == null ? 'Unknown' : fields[6] as String,
      readingTime: fields[7] == null ? '' : fields[7] as String,
      modifiedDate: fields[8] as DateTime,
      createdAt: fields[9] as DateTime,
      isFavorite: fields[10] == null ? false : fields[10] as bool,
      tags: (fields[11] as List?)?.cast<String>(),
      thumbnailPath: fields[12] as String?,
      collectionId: fields[13] as String?,
      lastOpenedAt: fields[14] as DateTime?,
      wordCount: fields[15] == null ? 0 : (fields[15] as num).toInt(),
    );
  }

  @override
  void write(BinaryWriter writer, DocumentEntity obj) {
    writer
      ..writeByte(16)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.path)
      ..writeByte(3)
      ..write(obj.extension)
      ..writeByte(4)
      ..write(obj.size)
      ..writeByte(5)
      ..write(obj.pageCount)
      ..writeByte(6)
      ..write(obj.language)
      ..writeByte(7)
      ..write(obj.readingTime)
      ..writeByte(8)
      ..write(obj.modifiedDate)
      ..writeByte(9)
      ..write(obj.createdAt)
      ..writeByte(10)
      ..write(obj.isFavorite)
      ..writeByte(11)
      ..write(obj.tags)
      ..writeByte(12)
      ..write(obj.thumbnailPath)
      ..writeByte(13)
      ..write(obj.collectionId)
      ..writeByte(14)
      ..write(obj.lastOpenedAt)
      ..writeByte(15)
      ..write(obj.wordCount);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DocumentEntityAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
