import 'package:flutter/foundation.dart';

class TransferCancelled implements Exception {
  const TransferCancelled();
}

/// One file in an SFTP tab. A cancellation applies only to this file. It
/// cannot win a race with the final remote rename or Android save dialog.
class Transfer extends ChangeNotifier {
  Transfer(this.name, this.upload, this.total);

  final String name;
  final bool upload;
  int? total;
  int done = 0;
  bool _finished = false;
  bool _cancelled = false;
  bool _finalizing = false;
  String? _error;
  final _elapsed = Stopwatch()..start();
  int _lastNotification = -1;
  int? _bytesPerSecond;

  bool get finished => _finished;
  bool get cancelled => _cancelled;
  bool get finalizing => _finalizing && !_finished;
  bool get canCancel => !_finished && !_cancelled && !_finalizing;
  String? get error => _error;

  double? get progress {
    final size = total;
    if (size == null || size <= 0) return null;
    return (done / size).clamp(0.0, 1.0);
  }

  int? get bytesPerSecond => _bytesPerSecond;

  void cancel() {
    if (!canCancel) return;
    _cancelled = true;
    notifyListeners();
  }

  void checkCancelled() {
    if (_cancelled) throw const TransferCancelled();
  }

  /// dartssh2 propagates errors from progress callbacks through the stream.
  /// Update the visible row at most ten times a second, even on a fast LAN.
  void update(int bytes) {
    checkCancelled();
    if (_finished) return;
    done = bytes;
    final now = _elapsed.elapsedMilliseconds;
    if (_lastNotification >= 0 &&
        now - _lastNotification < 100 &&
        bytes != total) {
      return;
    }
    _lastNotification = now;
    if (now >= 1000 && bytes > 0) _bytesPerSecond = bytes * 1000 ~/ now;
    notifyListeners();
    checkCancelled();
  }

  void beginFinalizing() {
    checkCancelled();
    _finalizing = true;
    notifyListeners();
  }

  void finish({String? error, bool dismissed = false}) {
    if (_finished) return;
    _elapsed.stop();
    _finished = true;
    _cancelled |= dismissed;
    _error = _cancelled ? null : error;
    notifyListeners();
  }
}
