import Foundation

/// How tall the dictation panel's box is for the words it shows.
///
/// The box grows with the text, so a long dictation is never cut down to
/// its last lines with an ellipsis. It stops growing at `tallest` (or half
/// the screen, if that is less); past that the oldest lines slide off the
/// top.
public enum DictationPanelLayout {
    public static let width = 560.0
    /// The width the words wrap in: the box less its side padding.
    public static let textWidth = 516.0
    /// The box with one or two lines of text: its size when it opens.
    public static let shortest = 150.0
    public static let tallest = 420.0
    /// Everything in the box that is not the words: padding, the hint line
    /// and the row with the wave.
    public static let chrome = 96.0

    /// The box's height for text `textHeight` points tall, on a screen with
    /// `screenHeight` points of usable height.
    public static func boxHeight(textHeight: Double, screenHeight: Double) -> Double {
        let most = max(shortest, min(tallest, screenHeight / 2))
        return min(max(shortest, textHeight + chrome), most)
    }

    /// True when the words do not all fit in a box `boxHeight` tall, so the
    /// newest lines are shown and the oldest are let go.
    public static func overflows(textHeight: Double, boxHeight: Double) -> Bool {
        textHeight + chrome > boxHeight + 0.5
    }
}
