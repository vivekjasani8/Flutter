import 'dart:ui';

import 'package:bead_bloom/game/board_layout.dart';
import 'package:flutter_test/flutter_test.dart';

/// Game area of a 390x844 phone after the system bars and the top bar.
const phone = Size(390, 680);

BoardLayout layoutFor(
  int rows,
  int cols, {
  int capacity = 30,
  int expanded = 60,
}) => BoardLayout(
  gameSize: phone,
  rows: rows,
  cols: cols,
  capacity: capacity,
  expandedCapacity: expanded,
);

void main() {
  test('board sits above the tray; cells map back to themselves', () {
    final l = layoutFor(12, 12);
    expect(l.gridRect.bottom, lessThan(l.trayRect.top));
    expect(l.boardArea.contains(l.gridRect.center), isTrue);
    for (final (r, c) in [(0, 0), (5, 7), (11, 11)]) {
      expect(l.cellAt(l.cellCenter(r, c)), (r, c));
    }
    expect(l.cellAt(l.trayRect.center), isNull);
  });

  test('storage shows 2 rows of 15 plus a 2-row Expand area', () {
    final l = layoutFor(8, 8);
    expect(l.slotsRect.height, closeTo(2 * l.slot, 0.01));
    expect(l.expandRect!.height, closeTo(2 * l.slot, 0.01));
    expect(l.slotCenter(15).dy, greaterThan(l.slotCenter(14).dy));
    expect(layoutFor(8, 8, capacity: 60, expanded: 60).expandRect, isNull);
  });

  test('small boards fit without zoom; big boards zoom to tap size', () {
    expect(layoutFor(8, 8).canZoom, isFalse);
    final big = layoutFor(32, 32);
    expect(big.baseCell, lessThan(BoardLayout.minZoomedCell));
    expect(big.canZoom, isTrue);
    expect(
      big.baseCell * big.maxZoom,
      greaterThanOrEqualTo(BoardLayout.minZoomedCell),
    );
  });

  test('zoom keeps the pinched point still and clamps pan', () {
    final l = layoutFor(32, 32);
    // A point near the middle, so the pan limits don't kick in.
    final focal = l.cellCenter(16, 10);
    l.zoomAndPan(factor: 1.5, focal: focal);
    expect(l.zoom, closeTo(1.5, 1e-9));
    expect((l.cellCenter(16, 10) - focal).distance, lessThan(0.01));

    l.zoomAndPan(factor: 100, focal: focal);
    expect(l.zoom, l.maxZoom);
    l.zoomAndPan(delta: const Offset(5000, 5000));
    expect(l.gridRect.left, lessThan(l.boardArea.left + 9));
    expect(l.gridRect.top, lessThan(l.boardArea.top + 9));
  });
}
