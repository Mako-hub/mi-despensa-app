import 'dart:js_interop';

@JS('matchMedia')
external _MediaQueryList _matchMedia(String query);

@JS()
@staticInterop
class _MediaQueryList {}

extension on _MediaQueryList {
  external bool get matches;
}

bool get browserReducesMotion =>
    _matchMedia('(prefers-reduced-motion: reduce)').matches;
