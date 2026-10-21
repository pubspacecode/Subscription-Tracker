// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'monthly_spend_record.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class MonthlySpendRecordAdapter extends TypeAdapter<MonthlySpendRecord> {
  @override
  final int typeId = 7;

  @override
  MonthlySpendRecord read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return MonthlySpendRecord(
      currency: fields[3] as String?,
      monthKey: fields[0] as String,
      totalSpend: fields[1] as double,
      recordedAt: fields[2] as DateTime,
    );
  }

  @override
  void write(BinaryWriter writer, MonthlySpendRecord obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.monthKey)
      ..writeByte(1)
      ..write(obj.totalSpend)
      ..writeByte(2)
      ..write(obj.recordedAt)
      ..writeByte(3)
      ..write(obj.currency);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthlySpendRecordAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
