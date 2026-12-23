import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

/// Version mobile/desktop : un fichier unique dans le dossier privé de l'app.
Future<Database> openAppDatabase() async {
  final directory = await getApplicationSupportDirectory();
  final path = p.join(directory.path, 'mnemo.db');
  return databaseFactoryIo.openDatabase(path);
}
