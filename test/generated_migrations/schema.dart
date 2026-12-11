// dart format width=80
// GENERATED CODE, DO NOT EDIT BY HAND.
// ignore_for_file: type=lint
import 'package:drift/drift.dart';
import 'package:drift/internal/migrations.dart';
import 'schema_v23.dart' as v23;
import 'schema_v24.dart' as v24;
import 'schema_v25.dart' as v25;
import 'schema_v26.dart' as v26;
import 'schema_v27.dart' as v27;
import 'schema_v28.dart' as v28;
import 'schema_v29.dart' as v29;
import 'schema_v30.dart' as v30;
import 'schema_v31.dart' as v31;
import 'schema_v32.dart' as v32;
import 'schema_v34.dart' as v34;
import 'schema_v37.dart' as v37;
import 'schema_v38.dart' as v38;
import 'schema_v39.dart' as v39;
import 'schema_v40.dart' as v40;
import 'schema_v41.dart' as v41;
import 'schema_v42.dart' as v42;
import 'schema_v43.dart' as v43;
import 'schema_v44.dart' as v44;
import 'schema_v45.dart' as v45;
import 'schema_v46.dart' as v46;
import 'schema_v47.dart' as v47;
import 'schema_v48.dart' as v48;
import 'schema_v49.dart' as v49;
import 'schema_v50.dart' as v50;
import 'schema_v51.dart' as v51;
import 'schema_v52.dart' as v52;
import 'schema_v53.dart' as v53;
import 'schema_v54.dart' as v54;
import 'schema_v55.dart' as v55;
import 'schema_v56.dart' as v56;
import 'schema_v57.dart' as v57;
import 'schema_v58.dart' as v58;

class GeneratedHelper implements SchemaInstantiationHelper {
  @override
  GeneratedDatabase databaseForVersion(QueryExecutor db, int version) {
    switch (version) {
      case 23:
        return v23.DatabaseAtV23(db);
      case 24:
        return v24.DatabaseAtV24(db);
      case 25:
        return v25.DatabaseAtV25(db);
      case 26:
        return v26.DatabaseAtV26(db);
      case 27:
        return v27.DatabaseAtV27(db);
      case 28:
        return v28.DatabaseAtV28(db);
      case 29:
        return v29.DatabaseAtV29(db);
      case 30:
        return v30.DatabaseAtV30(db);
      case 31:
        return v31.DatabaseAtV31(db);
      case 32:
        return v32.DatabaseAtV32(db);
      case 34:
        return v34.DatabaseAtV34(db);
      case 37:
        return v37.DatabaseAtV37(db);
      case 38:
        return v38.DatabaseAtV38(db);
      case 39:
        return v39.DatabaseAtV39(db);
      case 40:
        return v40.DatabaseAtV40(db);
      case 41:
        return v41.DatabaseAtV41(db);
      case 42:
        return v42.DatabaseAtV42(db);
      case 43:
        return v43.DatabaseAtV43(db);
      case 44:
        return v44.DatabaseAtV44(db);
      case 45:
        return v45.DatabaseAtV45(db);
      case 46:
        return v46.DatabaseAtV46(db);
      case 47:
        return v47.DatabaseAtV47(db);
      case 48:
        return v48.DatabaseAtV48(db);
      case 49:
        return v49.DatabaseAtV49(db);
      case 50:
        return v50.DatabaseAtV50(db);
      case 51:
        return v51.DatabaseAtV51(db);
      case 52:
        return v52.DatabaseAtV52(db);
      case 53:
        return v53.DatabaseAtV53(db);
      case 54:
        return v54.DatabaseAtV54(db);
      case 55:
        return v55.DatabaseAtV55(db);
      case 56:
        return v56.DatabaseAtV56(db);
      case 57:
        return v57.DatabaseAtV57(db);
      case 58:
        return v58.DatabaseAtV58(db);
      default:
        throw MissingSchemaException(version, versions);
    }
  }

  static const versions = const [
    23,
    24,
    25,
    26,
    27,
    28,
    29,
    30,
    31,
    32,
    34,
    37,
    38,
    39,
    40,
    41,
    42,
    43,
    44,
    45,
    46,
    47,
    48,
    49,
    50,
    51,
    52,
    53,
    54,
    55,
    56,
    57,
    58,
  ];
}
