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

  test(
    'win showcase: from a zoomed view to the picture filling the screen',
    () {
      final l = layoutFor(32, 20); // tall: the hidden tray gives it room
      l.zoomAndPan(factor: 3, focal: l.cellCenter(2, 2));
      final zoomedCell = l.cell, zoomedOrigin = l.origin;
      l.beginShowcase();
      expect(l.cell, zoomedCell, reason: 'nothing moves until it runs');

      l.showcase = 0.5;
      expect(l.cell, closeTo((zoomedCell + l.showcaseCell) / 2, 0.01));
      expect(l.viewArea.bottom, greaterThan(l.boardArea.bottom));

      l.showcase = 1;
      expect(l.cell, l.showcaseCell);
      expect(l.viewArea, l.fullArea);
      expect(l.origin, isNot(zoomedOrigin));
      // The whole picture is on screen, centred, and bigger than at zoom 1.
      expect(l.fullArea.contains(l.gridRect.topLeft), isTrue);
      expect(l.fullArea.contains(l.gridRect.bottomRight), isTrue);
      expect((l.gridRect.center - l.fullArea.center).distance, lessThan(0.01));
      expect(l.showcaseCell, greaterThan(l.baseCell));
    },
  );

  test('zoomed in, the board sits in a rounded window inside the view', () {
    final l = layoutFor(32, 32);
    expect(l.clipped, isFalse);
    expect(l.panelRect, l.gridRect.inflate(BoardLayout.panelPad));
    expect(l.moreBeyond, (false, false, false, false));

    l.zoomAndPan(factor: 100, focal: l.cellCenter(16, 16));
    expect(l.clipped, isTrue);
    final view = l.viewArea.inflate(BoardLayout.panelPad / 2);
    expect(view.contains(l.panelRect.topLeft), isTrue);
    expect(view.contains(l.panelRect.bottomRight - const Offset(1, 1)), isTrue);
    expect(l.moreBeyond, (true, true, true, true), reason: 'in the middle');

    // Panned to the top-left corner: the board's own edge shows there.
    l.zoomAndPan(delta: const Offset(5000, 5000));
    final (left, top, right, bottom) = l.moreBeyond;
    expect((left, top), (false, false));
    expect((right, bottom), (true, true));

    // Zooming out by hand ends with the whole board, unclipped.
    l.setView(1, Offset.zero);
    expect(l.zoom, 1);
    expect(l.clipped, isFalse);
  });
  test('a relayout keeps the showcase', () {
    final a = layoutFor(12, 12)..beginShowcase();
    a.showcase = 1;
    final b = layoutFor(12, 12)..copyViewFrom(a);
    expect(b.showcase, 1);
    expect(b.cell, b.showcaseCell);
  });
}
