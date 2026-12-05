import Foundation

/// Which part of a dictation the live preview transcribes.
///
/// The preview runs again about every second, and the final pass has to
/// wait for a preview that is running when the key is let go, so a pass
/// must cost the same however long the dictation is. The panel still shows
/// every word: once the audio not yet settled is longer than `settleAfter`,
/// its older part is transcribed one last time and its words are kept
/// (`settlePoint`), and later passes cover only what came after. Words at
/// such a cut can be a little rough in the panel; the text that is typed
/// comes from one pass over the whole recording.
public enum DictationPreview {
    /// Unsettled audio longer than this, in seconds, has its older part settled.
    public static let settleAfter = 20.0
    /// Seconds at the end that stay unsettled, so the newest words can
    /// still change as more is heard.
    public static let keepOpen = 8.0

    /// Where to settle up to, as a sample index, or nil while the audio
    /// from `start` on is still short enough for one pass. The point is the
    /// quietest moment in the four seconds before the part kept open, so it
    /// falls in a pause, not in the middle of a word.
    public static func settlePoint(_ samples: [Float], from start: Int, sampleRate: Double = 16_000) -> Int? {
        guard start >= 0, samples.count - start > Int(settleAfter * sampleRate) else { return nil }
        let latest = samples.count - Int(keepOpen * sampleRate)
        let earliest = max(start, latest - Int(4 * sampleRate))
        return quietest(samples, from: earliest, to: latest, sampleRate: sampleRate)
    }

    /// The start of the quietest 50 ms between `earliest` and `latest`
    /// (the latest of equals); `latest` when there is no room for one.
    static func quietest(_ samples: [Float], from earliest: Int, to latest: Int, sampleRate: Double) -> Int {
        let frame = max(1, Int(0.05 * sampleRate))
        var start = latest
        var quietest = Float.greatestFiniteMagnitude
        var i = earliest
        while i + frame <= latest {
            var energy: Float = 0
            for k in i..<(i + frame) { energy += samples[k] * samples[k] }
            if energy <= quietest {
                quietest = energy
                start = i
            }
            i += frame
        }
        return start
    }

    /// Seconds of audio `tail` keeps.
    public static let seconds = 15.0

    /// The end of `samples`, at most `seconds` long (plus up to two more to
    /// start in a pause, not in the middle of a word), and whether anything
    /// was left off the front.
    public static func tail(
        _ samples: [Float], seconds: Double = seconds, sampleRate: Double = 16_000
    ) -> (samples: [Float], cut: Bool) {
        let keep = Int(seconds * sampleRate)
        guard samples.count > keep else { return (samples, false) }
        let latest = samples.count - keep
        let earliest = max(0, latest - Int(2 * sampleRate))
        // The quietest 50 ms in the two seconds before the cut point.
        let start = quietest(samples, from: earliest, to: latest, sampleRate: sampleRate)
        return (Array(samples[start...]), start > 0)
    }
}
