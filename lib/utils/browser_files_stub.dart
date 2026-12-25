import 'dart:typed_data';

import 'package:mi_despensa_app/utils/browser_files.dart';

/// Fuera del navegador no hay nada que arrastrar.
class PlatformBrowserFiles extends BrowserFiles {
  const PlatformBrowserFiles();

  @override
  void pick({
    required String accept,
    required void Function(BrowserFile file) onFile,
  }) =>
      throw UnsupportedError('Solo en el navegador');

  @override
  void Function() listenDrops({
    required void Function(bool over) onHover,
    required void Function(BrowserFile file) onFile,
  }) =>
      () {};

  @override
  void download(String name, Uint8List bytes) =>
      throw UnsupportedError('Solo en el navegador');
}
