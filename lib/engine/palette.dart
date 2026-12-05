/// One bead colour in the shared palette.
class BeadColorDef {
  const BeadColorDef(this.key, this.name, this.argb);

  /// The single character used for this colour in level files.
  final String key;

  /// A readable name, for tools and accessibility labels.
  final String name;

  /// The colour as 0xAARRGGBB.
  final int argb;
}

/// The shared bead palette.
///
/// Level files refer to colours by [BeadColorDef.key]. Engine code refers to
/// a colour by its index in [colors]. Never reorder or remove entries once
/// levels ship: saved games store colour indexes. Add new colours at the end.
abstract final class BeadPalette {
  static const List<BeadColorDef> colors = [
    BeadColorDef('K', 'black', 0xFF2B2B2E),
    BeadColorDef('W', 'white', 0xFFF4F1EA),
    BeadColorDef('E', 'grey', 0xFF9AA0A6),
    BeadColorDef('R', 'red', 0xFFE0443E),
    BeadColorDef('O', 'orange', 0xFFF28C28),
    BeadColorDef('Y', 'yellow', 0xFFF6C443),
    BeadColorDef('S', 'peach', 0xFFF5C79F),
    BeadColorDef('T', 'brown', 0xFF8D5524),
    BeadColorDef('G', 'green', 0xFF5DBB4C),
    BeadColorDef('D', 'dark green', 0xFF2E7D32),
    BeadColorDef('C', 'sky blue', 0xFF5EC8F2),
    BeadColorDef('B', 'blue', 0xFF2F6FDB),
    BeadColorDef('N', 'navy', 0xFF1F2A6B),
    BeadColorDef('P', 'purple', 0xFF8E4FC2),
    BeadColorDef('M', 'pink', 0xFFEC6FAE),
  ];

  /// The index of the colour with [key], or -1 if there is none.
  static int indexOf(String key) {
    for (var i = 0; i < colors.length; i++) {
      if (colors[i].key == key) return i;
    }
    return -1;
  }

  /// The level-file key of colour [index].
  static String keyOf(int index) => colors[index].key;
}
