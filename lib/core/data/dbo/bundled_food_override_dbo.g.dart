// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'bundled_food_override_dbo.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class BundledFoodOverrideDBOAdapter
    extends TypeAdapter<BundledFoodOverrideDBO> {
  @override
  final typeId = 24;

  @override
  BundledFoodOverrideDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return BundledFoodOverrideDBO(
      builtinId: fields[0] as String,
      names: fields[1] == null
          ? const {}
          : (fields[1] as Map).cast<String, String>(),
      kcal: (fields[2] as num?)?.toDouble(),
      protein: (fields[3] as num?)?.toDouble(),
      fat: (fields[4] as num?)?.toDouble(),
      carbs: (fields[5] as num?)?.toDouble(),
      localImagePath: fields[6] as String?,
      updatedAt: fields[7] as DateTime,
    );
  }

  @override
  void write(BinaryWriter writer, BundledFoodOverrideDBO obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.builtinId)
      ..writeByte(1)
      ..write(obj.names)
      ..writeByte(2)
      ..write(obj.kcal)
      ..writeByte(3)
      ..write(obj.protein)
      ..writeByte(4)
      ..write(obj.fat)
      ..writeByte(5)
      ..write(obj.carbs)
      ..writeByte(6)
      ..write(obj.localImagePath)
      ..writeByte(7)
      ..write(obj.updatedAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BundledFoodOverrideDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

BundledFoodOverrideDBO _$BundledFoodOverrideDBOFromJson(
  Map<String, dynamic> json,
) => BundledFoodOverrideDBO(
  builtinId: json['builtinId'] as String,
  names:
      (json['names'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, e as String),
      ) ??
      const {},
  kcal: (json['kcal'] as num?)?.toDouble(),
  protein: (json['protein'] as num?)?.toDouble(),
  fat: (json['fat'] as num?)?.toDouble(),
  carbs: (json['carbs'] as num?)?.toDouble(),
  localImagePath: json['localImagePath'] as String?,
  updatedAt: DateTime.parse(json['updatedAt'] as String),
);

Map<String, dynamic> _$BundledFoodOverrideDBOToJson(
  BundledFoodOverrideDBO instance,
) => <String, dynamic>{
  'builtinId': instance.builtinId,
  'names': instance.names,
  'kcal': instance.kcal,
  'protein': instance.protein,
  'fat': instance.fat,
  'carbs': instance.carbs,
  'localImagePath': instance.localImagePath,
  'updatedAt': instance.updatedAt.toIso8601String(),
};
