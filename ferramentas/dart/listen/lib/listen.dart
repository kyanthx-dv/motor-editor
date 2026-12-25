abstract class Listenable {
  const Listenable();
  factory Listenable.merge(Iterable<Listenable?> l) = _M;
  void addListener(void Function() l);
  void removeListener(void Function() l);
}
class _M extends Listenable { _M(this.l); final Iterable<Listenable?> l;
  @override void addListener(void Function() x) {} @override void removeListener(void Function() x) {} }
abstract class ValueListenable<T> extends Listenable { const ValueListenable(); T get value; }
mixin class ChangeNotifier implements Listenable {
  static bool debugAssertNotDisposed(ChangeNotifier n) => true;
  static void maybeDispatchObjectCreation(ChangeNotifier o) {}
  bool get hasListeners => false;
  @override void addListener(void Function() l) {}
  @override void removeListener(void Function() l) {}
  void dispose() {}
  void notifyListeners() {}
}
class ValueNotifier<T> extends ChangeNotifier implements ValueListenable<T> { ValueNotifier(this.value); @override T value; }
