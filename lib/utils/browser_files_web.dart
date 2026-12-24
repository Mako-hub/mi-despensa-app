import 'dart:js_interop';
import 'dart:typed_data';

import 'package:mi_despensa_app/utils/browser_files.dart';
import 'package:web/web.dart' as web;

class PlatformBrowserFiles extends BrowserFiles {
  const PlatformBrowserFiles();

  static BrowserFile _wrap(web.File file) => BrowserFile(
        name: file.name,
        size: file.size,
        read: () async =>
            (await file.arrayBuffer().toDart).toDart.asUint8List(),
      );

  static bool _hasFiles(web.DragEvent event) =>
      event.dataTransfer?.types.toDart.any((type) => type.toDart == 'Files') ??
      false;

  @override
  void pick({
    required String accept,
    required void Function(BrowserFile file) onFile,
  }) {
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = accept
      ..style.display = 'none';
    // En la página: algunos navegadores descartan el control suelto.
    web.document.body!.append(input);
    input.addEventListener(
      'change',
      ((web.Event _) {
        final file = input.files?.item(0);
        input.remove();
        if (file != null) onFile(_wrap(file));
      }).toJS,
    );
    input.addEventListener('cancel', ((web.Event _) => input.remove()).toJS);
    input.click();
  }

  @override
  void Function() listenDrops({
    required void Function(bool over) onHover,
    required void Function(BrowserFile file) onFile,
  }) {
    final over = ((web.DragEvent event) {
      if (!_hasFiles(event)) return;
      event.preventDefault();
      event.dataTransfer!.dropEffect = 'copy';
      onHover(true);
    }).toJS;
    final leave = ((web.DragEvent event) {
      // Sin destino: salió de la ventana, no pasó de un elemento a otro.
      if (event.relatedTarget == null) onHover(false);
    }).toJS;
    final drop = ((web.DragEvent event) {
      if (!_hasFiles(event)) return;
      event.preventDefault();
      onHover(false);
      final file = event.dataTransfer!.files.item(0);
      if (file != null) onFile(_wrap(file));
    }).toJS;
    web.window.addEventListener('dragover', over);
    web.window.addEventListener('dragleave', leave);
    web.window.addEventListener('drop', drop);
    return () {
      web.window.removeEventListener('dragover', over);
      web.window.removeEventListener('dragleave', leave);
      web.window.removeEventListener('drop', drop);
    };
  }

  @override
  void download(String name, Uint8List bytes) {
    final url = web.URL.createObjectURL(web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'text/csv;charset=utf-8'),
    ));
    final link = web.HTMLAnchorElement()
      ..href = url
      ..download = name;
    web.document.body!.append(link);
    link.click();
    link.remove();
    web.URL.revokeObjectURL(url);
  }
}
