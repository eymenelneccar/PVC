// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $SavedDesignsTable extends SavedDesigns
    with TableInfo<$SavedDesignsTable, SavedDesign> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SavedDesignsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 120,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _snapshotJsonMeta = const VerificationMeta(
    'snapshotJson',
  );
  @override
  late final GeneratedColumn<String> snapshotJson = GeneratedColumn<String>(
    'snapshot_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contractVersionMeta = const VerificationMeta(
    'contractVersion',
  );
  @override
  late final GeneratedColumn<int> contractVersion = GeneratedColumn<int>(
    'contract_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _systemIdMeta = const VerificationMeta(
    'systemId',
  );
  @override
  late final GeneratedColumn<String> systemId = GeneratedColumn<String>(
    'system_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _systemVersionMeta = const VerificationMeta(
    'systemVersion',
  );
  @override
  late final GeneratedColumn<String> systemVersion = GeneratedColumn<String>(
    'system_version',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _widthMmMeta = const VerificationMeta(
    'widthMm',
  );
  @override
  late final GeneratedColumn<int> widthMm = GeneratedColumn<int>(
    'width_mm',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _heightMmMeta = const VerificationMeta(
    'heightMm',
  );
  @override
  late final GeneratedColumn<int> heightMm = GeneratedColumn<int>(
    'height_mm',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _quantityMeta = const VerificationMeta(
    'quantity',
  );
  @override
  late final GeneratedColumn<int> quantity = GeneratedColumn<int>(
    'quantity',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hasResultMeta = const VerificationMeta(
    'hasResult',
  );
  @override
  late final GeneratedColumn<bool> hasResult = GeneratedColumn<bool>(
    'has_result',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("has_result" IN (0, 1))',
    ),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    snapshotJson,
    contractVersion,
    systemId,
    systemVersion,
    widthMm,
    heightMm,
    quantity,
    hasResult,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'saved_designs';
  @override
  VerificationContext validateIntegrity(
    Insertable<SavedDesign> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('snapshot_json')) {
      context.handle(
        _snapshotJsonMeta,
        snapshotJson.isAcceptableOrUnknown(
          data['snapshot_json']!,
          _snapshotJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_snapshotJsonMeta);
    }
    if (data.containsKey('contract_version')) {
      context.handle(
        _contractVersionMeta,
        contractVersion.isAcceptableOrUnknown(
          data['contract_version']!,
          _contractVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_contractVersionMeta);
    }
    if (data.containsKey('system_id')) {
      context.handle(
        _systemIdMeta,
        systemId.isAcceptableOrUnknown(data['system_id']!, _systemIdMeta),
      );
    } else if (isInserting) {
      context.missing(_systemIdMeta);
    }
    if (data.containsKey('system_version')) {
      context.handle(
        _systemVersionMeta,
        systemVersion.isAcceptableOrUnknown(
          data['system_version']!,
          _systemVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_systemVersionMeta);
    }
    if (data.containsKey('width_mm')) {
      context.handle(
        _widthMmMeta,
        widthMm.isAcceptableOrUnknown(data['width_mm']!, _widthMmMeta),
      );
    } else if (isInserting) {
      context.missing(_widthMmMeta);
    }
    if (data.containsKey('height_mm')) {
      context.handle(
        _heightMmMeta,
        heightMm.isAcceptableOrUnknown(data['height_mm']!, _heightMmMeta),
      );
    } else if (isInserting) {
      context.missing(_heightMmMeta);
    }
    if (data.containsKey('quantity')) {
      context.handle(
        _quantityMeta,
        quantity.isAcceptableOrUnknown(data['quantity']!, _quantityMeta),
      );
    } else if (isInserting) {
      context.missing(_quantityMeta);
    }
    if (data.containsKey('has_result')) {
      context.handle(
        _hasResultMeta,
        hasResult.isAcceptableOrUnknown(data['has_result']!, _hasResultMeta),
      );
    } else if (isInserting) {
      context.missing(_hasResultMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SavedDesign map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SavedDesign(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      snapshotJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}snapshot_json'],
      )!,
      contractVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}contract_version'],
      )!,
      systemId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}system_id'],
      )!,
      systemVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}system_version'],
      )!,
      widthMm: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}width_mm'],
      )!,
      heightMm: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}height_mm'],
      )!,
      quantity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}quantity'],
      )!,
      hasResult: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}has_result'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $SavedDesignsTable createAlias(String alias) {
    return $SavedDesignsTable(attachedDatabase, alias);
  }
}

class SavedDesign extends DataClass implements Insertable<SavedDesign> {
  final int id;
  final String title;
  final String snapshotJson;
  final int contractVersion;
  final String systemId;
  final String systemVersion;
  final int widthMm;
  final int heightMm;
  final int quantity;
  final bool hasResult;
  final DateTime createdAt;
  final DateTime updatedAt;
  const SavedDesign({
    required this.id,
    required this.title,
    required this.snapshotJson,
    required this.contractVersion,
    required this.systemId,
    required this.systemVersion,
    required this.widthMm,
    required this.heightMm,
    required this.quantity,
    required this.hasResult,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['title'] = Variable<String>(title);
    map['snapshot_json'] = Variable<String>(snapshotJson);
    map['contract_version'] = Variable<int>(contractVersion);
    map['system_id'] = Variable<String>(systemId);
    map['system_version'] = Variable<String>(systemVersion);
    map['width_mm'] = Variable<int>(widthMm);
    map['height_mm'] = Variable<int>(heightMm);
    map['quantity'] = Variable<int>(quantity);
    map['has_result'] = Variable<bool>(hasResult);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  SavedDesignsCompanion toCompanion(bool nullToAbsent) {
    return SavedDesignsCompanion(
      id: Value(id),
      title: Value(title),
      snapshotJson: Value(snapshotJson),
      contractVersion: Value(contractVersion),
      systemId: Value(systemId),
      systemVersion: Value(systemVersion),
      widthMm: Value(widthMm),
      heightMm: Value(heightMm),
      quantity: Value(quantity),
      hasResult: Value(hasResult),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory SavedDesign.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SavedDesign(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      snapshotJson: serializer.fromJson<String>(json['snapshotJson']),
      contractVersion: serializer.fromJson<int>(json['contractVersion']),
      systemId: serializer.fromJson<String>(json['systemId']),
      systemVersion: serializer.fromJson<String>(json['systemVersion']),
      widthMm: serializer.fromJson<int>(json['widthMm']),
      heightMm: serializer.fromJson<int>(json['heightMm']),
      quantity: serializer.fromJson<int>(json['quantity']),
      hasResult: serializer.fromJson<bool>(json['hasResult']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String>(title),
      'snapshotJson': serializer.toJson<String>(snapshotJson),
      'contractVersion': serializer.toJson<int>(contractVersion),
      'systemId': serializer.toJson<String>(systemId),
      'systemVersion': serializer.toJson<String>(systemVersion),
      'widthMm': serializer.toJson<int>(widthMm),
      'heightMm': serializer.toJson<int>(heightMm),
      'quantity': serializer.toJson<int>(quantity),
      'hasResult': serializer.toJson<bool>(hasResult),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  SavedDesign copyWith({
    int? id,
    String? title,
    String? snapshotJson,
    int? contractVersion,
    String? systemId,
    String? systemVersion,
    int? widthMm,
    int? heightMm,
    int? quantity,
    bool? hasResult,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => SavedDesign(
    id: id ?? this.id,
    title: title ?? this.title,
    snapshotJson: snapshotJson ?? this.snapshotJson,
    contractVersion: contractVersion ?? this.contractVersion,
    systemId: systemId ?? this.systemId,
    systemVersion: systemVersion ?? this.systemVersion,
    widthMm: widthMm ?? this.widthMm,
    heightMm: heightMm ?? this.heightMm,
    quantity: quantity ?? this.quantity,
    hasResult: hasResult ?? this.hasResult,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  SavedDesign copyWithCompanion(SavedDesignsCompanion data) {
    return SavedDesign(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      snapshotJson: data.snapshotJson.present
          ? data.snapshotJson.value
          : this.snapshotJson,
      contractVersion: data.contractVersion.present
          ? data.contractVersion.value
          : this.contractVersion,
      systemId: data.systemId.present ? data.systemId.value : this.systemId,
      systemVersion: data.systemVersion.present
          ? data.systemVersion.value
          : this.systemVersion,
      widthMm: data.widthMm.present ? data.widthMm.value : this.widthMm,
      heightMm: data.heightMm.present ? data.heightMm.value : this.heightMm,
      quantity: data.quantity.present ? data.quantity.value : this.quantity,
      hasResult: data.hasResult.present ? data.hasResult.value : this.hasResult,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SavedDesign(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('snapshotJson: $snapshotJson, ')
          ..write('contractVersion: $contractVersion, ')
          ..write('systemId: $systemId, ')
          ..write('systemVersion: $systemVersion, ')
          ..write('widthMm: $widthMm, ')
          ..write('heightMm: $heightMm, ')
          ..write('quantity: $quantity, ')
          ..write('hasResult: $hasResult, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    snapshotJson,
    contractVersion,
    systemId,
    systemVersion,
    widthMm,
    heightMm,
    quantity,
    hasResult,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SavedDesign &&
          other.id == this.id &&
          other.title == this.title &&
          other.snapshotJson == this.snapshotJson &&
          other.contractVersion == this.contractVersion &&
          other.systemId == this.systemId &&
          other.systemVersion == this.systemVersion &&
          other.widthMm == this.widthMm &&
          other.heightMm == this.heightMm &&
          other.quantity == this.quantity &&
          other.hasResult == this.hasResult &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class SavedDesignsCompanion extends UpdateCompanion<SavedDesign> {
  final Value<int> id;
  final Value<String> title;
  final Value<String> snapshotJson;
  final Value<int> contractVersion;
  final Value<String> systemId;
  final Value<String> systemVersion;
  final Value<int> widthMm;
  final Value<int> heightMm;
  final Value<int> quantity;
  final Value<bool> hasResult;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const SavedDesignsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.snapshotJson = const Value.absent(),
    this.contractVersion = const Value.absent(),
    this.systemId = const Value.absent(),
    this.systemVersion = const Value.absent(),
    this.widthMm = const Value.absent(),
    this.heightMm = const Value.absent(),
    this.quantity = const Value.absent(),
    this.hasResult = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  SavedDesignsCompanion.insert({
    this.id = const Value.absent(),
    required String title,
    required String snapshotJson,
    required int contractVersion,
    required String systemId,
    required String systemVersion,
    required int widthMm,
    required int heightMm,
    required int quantity,
    required bool hasResult,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : title = Value(title),
       snapshotJson = Value(snapshotJson),
       contractVersion = Value(contractVersion),
       systemId = Value(systemId),
       systemVersion = Value(systemVersion),
       widthMm = Value(widthMm),
       heightMm = Value(heightMm),
       quantity = Value(quantity),
       hasResult = Value(hasResult),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<SavedDesign> custom({
    Expression<int>? id,
    Expression<String>? title,
    Expression<String>? snapshotJson,
    Expression<int>? contractVersion,
    Expression<String>? systemId,
    Expression<String>? systemVersion,
    Expression<int>? widthMm,
    Expression<int>? heightMm,
    Expression<int>? quantity,
    Expression<bool>? hasResult,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (snapshotJson != null) 'snapshot_json': snapshotJson,
      if (contractVersion != null) 'contract_version': contractVersion,
      if (systemId != null) 'system_id': systemId,
      if (systemVersion != null) 'system_version': systemVersion,
      if (widthMm != null) 'width_mm': widthMm,
      if (heightMm != null) 'height_mm': heightMm,
      if (quantity != null) 'quantity': quantity,
      if (hasResult != null) 'has_result': hasResult,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  SavedDesignsCompanion copyWith({
    Value<int>? id,
    Value<String>? title,
    Value<String>? snapshotJson,
    Value<int>? contractVersion,
    Value<String>? systemId,
    Value<String>? systemVersion,
    Value<int>? widthMm,
    Value<int>? heightMm,
    Value<int>? quantity,
    Value<bool>? hasResult,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return SavedDesignsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      snapshotJson: snapshotJson ?? this.snapshotJson,
      contractVersion: contractVersion ?? this.contractVersion,
      systemId: systemId ?? this.systemId,
      systemVersion: systemVersion ?? this.systemVersion,
      widthMm: widthMm ?? this.widthMm,
      heightMm: heightMm ?? this.heightMm,
      quantity: quantity ?? this.quantity,
      hasResult: hasResult ?? this.hasResult,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (snapshotJson.present) {
      map['snapshot_json'] = Variable<String>(snapshotJson.value);
    }
    if (contractVersion.present) {
      map['contract_version'] = Variable<int>(contractVersion.value);
    }
    if (systemId.present) {
      map['system_id'] = Variable<String>(systemId.value);
    }
    if (systemVersion.present) {
      map['system_version'] = Variable<String>(systemVersion.value);
    }
    if (widthMm.present) {
      map['width_mm'] = Variable<int>(widthMm.value);
    }
    if (heightMm.present) {
      map['height_mm'] = Variable<int>(heightMm.value);
    }
    if (quantity.present) {
      map['quantity'] = Variable<int>(quantity.value);
    }
    if (hasResult.present) {
      map['has_result'] = Variable<bool>(hasResult.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SavedDesignsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('snapshotJson: $snapshotJson, ')
          ..write('contractVersion: $contractVersion, ')
          ..write('systemId: $systemId, ')
          ..write('systemVersion: $systemVersion, ')
          ..write('widthMm: $widthMm, ')
          ..write('heightMm: $heightMm, ')
          ..write('quantity: $quantity, ')
          ..write('hasResult: $hasResult, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $LayoutTemplatesTable extends LayoutTemplates
    with TableInfo<$LayoutTemplatesTable, LayoutTemplate> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LayoutTemplatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 120,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _layoutJsonMeta = const VerificationMeta(
    'layoutJson',
  );
  @override
  late final GeneratedColumn<String> layoutJson = GeneratedColumn<String>(
    'layout_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    layoutJson,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'layout_templates';
  @override
  VerificationContext validateIntegrity(
    Insertable<LayoutTemplate> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('layout_json')) {
      context.handle(
        _layoutJsonMeta,
        layoutJson.isAcceptableOrUnknown(data['layout_json']!, _layoutJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_layoutJsonMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LayoutTemplate map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LayoutTemplate(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      layoutJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}layout_json'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $LayoutTemplatesTable createAlias(String alias) {
    return $LayoutTemplatesTable(attachedDatabase, alias);
  }
}

class LayoutTemplate extends DataClass implements Insertable<LayoutTemplate> {
  final int id;
  final String name;
  final String layoutJson;
  final DateTime createdAt;
  final DateTime updatedAt;
  const LayoutTemplate({
    required this.id,
    required this.name,
    required this.layoutJson,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['layout_json'] = Variable<String>(layoutJson);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  LayoutTemplatesCompanion toCompanion(bool nullToAbsent) {
    return LayoutTemplatesCompanion(
      id: Value(id),
      name: Value(name),
      layoutJson: Value(layoutJson),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory LayoutTemplate.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LayoutTemplate(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      layoutJson: serializer.fromJson<String>(json['layoutJson']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'layoutJson': serializer.toJson<String>(layoutJson),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  LayoutTemplate copyWith({
    int? id,
    String? name,
    String? layoutJson,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => LayoutTemplate(
    id: id ?? this.id,
    name: name ?? this.name,
    layoutJson: layoutJson ?? this.layoutJson,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  LayoutTemplate copyWithCompanion(LayoutTemplatesCompanion data) {
    return LayoutTemplate(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      layoutJson: data.layoutJson.present
          ? data.layoutJson.value
          : this.layoutJson,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LayoutTemplate(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('layoutJson: $layoutJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, layoutJson, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LayoutTemplate &&
          other.id == this.id &&
          other.name == this.name &&
          other.layoutJson == this.layoutJson &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class LayoutTemplatesCompanion extends UpdateCompanion<LayoutTemplate> {
  final Value<int> id;
  final Value<String> name;
  final Value<String> layoutJson;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const LayoutTemplatesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.layoutJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  LayoutTemplatesCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required String layoutJson,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : name = Value(name),
       layoutJson = Value(layoutJson),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<LayoutTemplate> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? layoutJson,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (layoutJson != null) 'layout_json': layoutJson,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  LayoutTemplatesCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<String>? layoutJson,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return LayoutTemplatesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      layoutJson: layoutJson ?? this.layoutJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (layoutJson.present) {
      map['layout_json'] = Variable<String>(layoutJson.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LayoutTemplatesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('layoutJson: $layoutJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $SavedDesignsTable savedDesigns = $SavedDesignsTable(this);
  late final $LayoutTemplatesTable layoutTemplates = $LayoutTemplatesTable(
    this,
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    savedDesigns,
    layoutTemplates,
  ];
}

typedef $$SavedDesignsTableCreateCompanionBuilder =
    SavedDesignsCompanion Function({
      Value<int> id,
      required String title,
      required String snapshotJson,
      required int contractVersion,
      required String systemId,
      required String systemVersion,
      required int widthMm,
      required int heightMm,
      required int quantity,
      required bool hasResult,
      required DateTime createdAt,
      required DateTime updatedAt,
    });
typedef $$SavedDesignsTableUpdateCompanionBuilder =
    SavedDesignsCompanion Function({
      Value<int> id,
      Value<String> title,
      Value<String> snapshotJson,
      Value<int> contractVersion,
      Value<String> systemId,
      Value<String> systemVersion,
      Value<int> widthMm,
      Value<int> heightMm,
      Value<int> quantity,
      Value<bool> hasResult,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });

class $$SavedDesignsTableFilterComposer
    extends Composer<_$AppDatabase, $SavedDesignsTable> {
  $$SavedDesignsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get snapshotJson => $composableBuilder(
    column: $table.snapshotJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get contractVersion => $composableBuilder(
    column: $table.contractVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get systemId => $composableBuilder(
    column: $table.systemId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get systemVersion => $composableBuilder(
    column: $table.systemVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get widthMm => $composableBuilder(
    column: $table.widthMm,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get heightMm => $composableBuilder(
    column: $table.heightMm,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get quantity => $composableBuilder(
    column: $table.quantity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hasResult => $composableBuilder(
    column: $table.hasResult,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SavedDesignsTableOrderingComposer
    extends Composer<_$AppDatabase, $SavedDesignsTable> {
  $$SavedDesignsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get snapshotJson => $composableBuilder(
    column: $table.snapshotJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get contractVersion => $composableBuilder(
    column: $table.contractVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get systemId => $composableBuilder(
    column: $table.systemId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get systemVersion => $composableBuilder(
    column: $table.systemVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get widthMm => $composableBuilder(
    column: $table.widthMm,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get heightMm => $composableBuilder(
    column: $table.heightMm,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get quantity => $composableBuilder(
    column: $table.quantity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hasResult => $composableBuilder(
    column: $table.hasResult,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SavedDesignsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SavedDesignsTable> {
  $$SavedDesignsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get snapshotJson => $composableBuilder(
    column: $table.snapshotJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get contractVersion => $composableBuilder(
    column: $table.contractVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get systemId =>
      $composableBuilder(column: $table.systemId, builder: (column) => column);

  GeneratedColumn<String> get systemVersion => $composableBuilder(
    column: $table.systemVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get widthMm =>
      $composableBuilder(column: $table.widthMm, builder: (column) => column);

  GeneratedColumn<int> get heightMm =>
      $composableBuilder(column: $table.heightMm, builder: (column) => column);

  GeneratedColumn<int> get quantity =>
      $composableBuilder(column: $table.quantity, builder: (column) => column);

  GeneratedColumn<bool> get hasResult =>
      $composableBuilder(column: $table.hasResult, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$SavedDesignsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SavedDesignsTable,
          SavedDesign,
          $$SavedDesignsTableFilterComposer,
          $$SavedDesignsTableOrderingComposer,
          $$SavedDesignsTableAnnotationComposer,
          $$SavedDesignsTableCreateCompanionBuilder,
          $$SavedDesignsTableUpdateCompanionBuilder,
          (
            SavedDesign,
            BaseReferences<_$AppDatabase, $SavedDesignsTable, SavedDesign>,
          ),
          SavedDesign,
          PrefetchHooks Function()
        > {
  $$SavedDesignsTableTableManager(_$AppDatabase db, $SavedDesignsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SavedDesignsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SavedDesignsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SavedDesignsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> snapshotJson = const Value.absent(),
                Value<int> contractVersion = const Value.absent(),
                Value<String> systemId = const Value.absent(),
                Value<String> systemVersion = const Value.absent(),
                Value<int> widthMm = const Value.absent(),
                Value<int> heightMm = const Value.absent(),
                Value<int> quantity = const Value.absent(),
                Value<bool> hasResult = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => SavedDesignsCompanion(
                id: id,
                title: title,
                snapshotJson: snapshotJson,
                contractVersion: contractVersion,
                systemId: systemId,
                systemVersion: systemVersion,
                widthMm: widthMm,
                heightMm: heightMm,
                quantity: quantity,
                hasResult: hasResult,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String title,
                required String snapshotJson,
                required int contractVersion,
                required String systemId,
                required String systemVersion,
                required int widthMm,
                required int heightMm,
                required int quantity,
                required bool hasResult,
                required DateTime createdAt,
                required DateTime updatedAt,
              }) => SavedDesignsCompanion.insert(
                id: id,
                title: title,
                snapshotJson: snapshotJson,
                contractVersion: contractVersion,
                systemId: systemId,
                systemVersion: systemVersion,
                widthMm: widthMm,
                heightMm: heightMm,
                quantity: quantity,
                hasResult: hasResult,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SavedDesignsTable, SavedDesign>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SavedDesignsTable,
                    SavedDesign
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SavedDesignsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SavedDesignsTable,
      SavedDesign,
      $$SavedDesignsTableFilterComposer,
      $$SavedDesignsTableOrderingComposer,
      $$SavedDesignsTableAnnotationComposer,
      $$SavedDesignsTableCreateCompanionBuilder,
      $$SavedDesignsTableUpdateCompanionBuilder,
      (
        SavedDesign,
        BaseReferences<_$AppDatabase, $SavedDesignsTable, SavedDesign>,
      ),
      SavedDesign,
      PrefetchHooks Function()
    >;
typedef $$LayoutTemplatesTableCreateCompanionBuilder =
    LayoutTemplatesCompanion Function({
      Value<int> id,
      required String name,
      required String layoutJson,
      required DateTime createdAt,
      required DateTime updatedAt,
    });
typedef $$LayoutTemplatesTableUpdateCompanionBuilder =
    LayoutTemplatesCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<String> layoutJson,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });

class $$LayoutTemplatesTableFilterComposer
    extends Composer<_$AppDatabase, $LayoutTemplatesTable> {
  $$LayoutTemplatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get layoutJson => $composableBuilder(
    column: $table.layoutJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LayoutTemplatesTableOrderingComposer
    extends Composer<_$AppDatabase, $LayoutTemplatesTable> {
  $$LayoutTemplatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get layoutJson => $composableBuilder(
    column: $table.layoutJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LayoutTemplatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $LayoutTemplatesTable> {
  $$LayoutTemplatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get layoutJson => $composableBuilder(
    column: $table.layoutJson,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$LayoutTemplatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LayoutTemplatesTable,
          LayoutTemplate,
          $$LayoutTemplatesTableFilterComposer,
          $$LayoutTemplatesTableOrderingComposer,
          $$LayoutTemplatesTableAnnotationComposer,
          $$LayoutTemplatesTableCreateCompanionBuilder,
          $$LayoutTemplatesTableUpdateCompanionBuilder,
          (
            LayoutTemplate,
            BaseReferences<
              _$AppDatabase,
              $LayoutTemplatesTable,
              LayoutTemplate
            >,
          ),
          LayoutTemplate,
          PrefetchHooks Function()
        > {
  $$LayoutTemplatesTableTableManager(
    _$AppDatabase db,
    $LayoutTemplatesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LayoutTemplatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LayoutTemplatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LayoutTemplatesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> layoutJson = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => LayoutTemplatesCompanion(
                id: id,
                name: name,
                layoutJson: layoutJson,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                required String layoutJson,
                required DateTime createdAt,
                required DateTime updatedAt,
              }) => LayoutTemplatesCompanion.insert(
                id: id,
                name: name,
                layoutJson: layoutJson,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LayoutTemplatesTable, LayoutTemplate>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LayoutTemplatesTable,
                    LayoutTemplate
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LayoutTemplatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LayoutTemplatesTable,
      LayoutTemplate,
      $$LayoutTemplatesTableFilterComposer,
      $$LayoutTemplatesTableOrderingComposer,
      $$LayoutTemplatesTableAnnotationComposer,
      $$LayoutTemplatesTableCreateCompanionBuilder,
      $$LayoutTemplatesTableUpdateCompanionBuilder,
      (
        LayoutTemplate,
        BaseReferences<_$AppDatabase, $LayoutTemplatesTable, LayoutTemplate>,
      ),
      LayoutTemplate,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$SavedDesignsTableTableManager get savedDesigns =>
      $$SavedDesignsTableTableManager(_db, _db.savedDesigns);
  $$LayoutTemplatesTableTableManager get layoutTemplates =>
      $$LayoutTemplatesTableTableManager(_db, _db.layoutTemplates);
}
