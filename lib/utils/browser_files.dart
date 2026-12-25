import 'dart:typed_data';

import 'package:mi_despensa_app/utils/browser_files_stub.dart'
    if (dart.library.js_interop) 'package:mi_despensa_app/utils/browser_files_web.dart';

/// Leer y descargar archivos desde el navegador.
abstract class BrowserFiles {
  const BrowserFiles();

  /// Abre la ventana para elegir un archivo.
  void pick({
    required String accept,
    required void Function(BrowserFile file) onFile,
  });

  /// Recibe lo que se arrastra a la ventana, hasta llamar a lo que devuelve.
  void Function() listenDrops({
    required void Function(bool over) onHover,
    required void Function(BrowserFile file) onFile,
  });

  void download(String name, Uint8List bytes);
}

class BrowserFile {
  final String name;
  final int size;
  final Future<Uint8List> Function() read;

  const BrowserFile({
    required this.name,
    required this.size,
    required this.read,
  });
}

const BrowserFiles browserFiles = PlatformBrowserFiles();
