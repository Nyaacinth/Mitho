import 'dart:math' as math;

/// Fraction of the viewport width a dialogue bubble may occupy.
const dialogueBubbleWidthFactor = 0.78;

/// Maximum width of a dialogue bubble in logical pixels.
const dialogueBubbleMaxWidth = 600.0;

/// Horizontal padding inside a dialogue bubble.
const dialogueBubbleHorizontalPadding = 14.0;

/// Maximum width of a dialogue bubble for a viewport of [viewportWidth].
double dialogueBubbleMaxWidthFor(double viewportWidth) {
  return math.min(
    viewportWidth * dialogueBubbleWidthFactor,
    dialogueBubbleMaxWidth,
  );
}

/// Width available for text inside a dialogue bubble.
///
/// Used both when laying out the bubble and when measuring its text to compute
/// the typing delay, so the two must stay in sync.
double dialogueBubbleTextMaxWidthFor(double viewportWidth) {
  return math.max(
    1.0,
    dialogueBubbleMaxWidthFor(viewportWidth) -
        dialogueBubbleHorizontalPadding * 2,
  );
}
