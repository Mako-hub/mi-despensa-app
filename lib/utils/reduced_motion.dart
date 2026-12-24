import 'package:flutter/widgets.dart';
import 'package:mi_despensa_app/utils/reduced_motion_stub.dart'
    if (dart.library.js_interop) 'package:mi_despensa_app/utils/reduced_motion_web.dart';

/// Si la persona pidió menos animaciones. En la web Flutter no lo detecta: hay
/// que preguntarle al navegador.
bool prefersReducedMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) || browserReducesMotion;
