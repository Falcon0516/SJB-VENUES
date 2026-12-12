import 'dart:io';
import 'dart:typed_data';

Future<Uint8List?> readFileBytesAtPath(String path) async {
  final file = File(path);
  if (!file.existsSync()) return null;
  return file.readAsBytes();
}

Future<String?> writeBytesToDirectoryFile(
  String directoryPath,
  String fileName,
  Uint8List bytes,
) async {
  final dir = Directory(directoryPath);
  if (!dir.existsSync()) {
    await dir.create(recursive: true);
  }
  final separator = Platform.pathSeparator;
  final cleanDir = directoryPath.endsWith(separator)
      ? directoryPath.substring(0, directoryPath.length - 1)
      : directoryPath;
  final outFile = File('$cleanDir$separator$fileName');
  await outFile.writeAsBytes(bytes, flush: true);
  return outFile.path;
}
