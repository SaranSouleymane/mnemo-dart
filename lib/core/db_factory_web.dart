import 'package:sembast_web/sembast_web.dart';

/// Version web (utilisée uniquement pour la prévisualisation) : IndexedDB.
Future<Database> openAppDatabase() => databaseFactoryWeb.openDatabase('mnemo.db');
