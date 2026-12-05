import 'package:pvc_engine/pvc_engine.dart';

CatalogueSystem replaceVersionDefinition(
  CatalogueSystem version,
  SystemDefinition definition,
) => version.copyWith(definition: definition);
