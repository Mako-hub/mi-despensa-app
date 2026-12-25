import 'dart:async';

/// Junta lo último de [a] y de [b], cuando ya llegaron los dos, y emite de
/// nuevo si cambia cualquiera.
Stream<R> combineLatest<A, B, R>(
  Stream<A> a,
  Stream<B> b,
  R Function(A a, B b) combine,
) {
  late final StreamController<R> controller;
  final subscriptions = <StreamSubscription<Object?>>[];
  (A,)? lastA;
  (B,)? lastB;

  void emit() {
    if ((lastA, lastB) case ((final a,), (final b,))) {
      controller.add(combine(a, b));
    }
  }

  controller = StreamController(
    onListen: () => subscriptions.addAll([
      a.listen((value) {
        lastA = (value,);
        emit();
      }, onError: controller.addError),
      b.listen((value) {
        lastB = (value,);
        emit();
      }, onError: controller.addError),
    ]),
    onCancel: () => Future.wait([
      for (final subscription in subscriptions) subscription.cancel(),
    ]),
  );
  return controller.stream;
}
