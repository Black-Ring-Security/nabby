import 'dart:collection';

import 'package:xterm/xterm.dart';

/// Find literal text in the most recent scrollback. Ranges use terminal cells,
/// not UTF-16 indices. A wrapped line continues the preceding logical line.
List<BufferRangeLine> findInTerminal(
  Buffer buffer,
  String query, {
  int limit = 1000,
}) {
  if (query.isEmpty || limit <= 0) return [];
  final pattern = RegExp(
    RegExp.escape(query),
    caseSensitive: false,
    unicode: true,
  );
  final output = <BufferRangeLine>[];
  final lines = buffer.lines;
  var end = lines.length;
  while (end > 0 && output.length < limit) {
    var start = end - 1;
    while (start > 0 && lines[start].isWrapped) {
      start--;
    }
    final text = StringBuffer();
    for (var y = start; y < end; y++) {
      text.write(lines[y].getText());
    }
    final matches = pattern.allMatches(text.toString());
    // Bound allocations even for one long, wrapped line of repeated text.
    final recent = ListQueue<Match>();
    for (final match in matches) {
      recent.addLast(match);
      if (recent.length > limit - output.length) recent.removeFirst();
    }
    if (recent.isNotEmpty) {
      final rows = <BufferRangeLine>[];
      var offset = 0;
      var current = recent.removeFirst();
      CellOffset? begin;
      scan:
      for (var y = start; y < end; y++) {
        final line = lines[y];
        for (var x = 0; x < line.length; x++) {
          final rune = line.getCodePoint(x);
          if (rune == 0) continue;
          if (offset == current.start) begin = CellOffset(x, y);
          offset += rune > 0xffff ? 2 : 1;
          if (offset == current.end && begin != null) {
            rows.add(
              BufferRangeLine(begin, CellOffset(x + line.getWidth(x), y)),
            );
            if (recent.isEmpty) break scan;
            current = recent.removeFirst();
          }
        }
      }
      output.addAll(rows.reversed);
    }
    end = start;
  }
  return output;
}

/// Count CR, LF and CRLF as line breaks, including a trailing Return.
int pastedLineCount(String text) =>
    1 + RegExp(r'\r\n?|\n').allMatches(text).length;
