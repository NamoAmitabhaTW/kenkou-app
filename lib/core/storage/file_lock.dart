import 'dart:async';

abstract final class FileLock {
  static final _tails = <String, Future<void>>{};
  static const _heldKey = #fileLockHeldKeys;

  static Future<R> run<R>(String key, Future<R> Function() action) {
    final held = Zone.current[_heldKey] as Set<String>? ?? const <String>{};
    if (held.contains(key)) return action();
    final previous = _tails[key] ?? Future<void>.value();
    final next = previous.then(
      (_) => runZoned(action, zoneValues: {_heldKey: {...held, key}}),
    );
    _tails[key] = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }
}
