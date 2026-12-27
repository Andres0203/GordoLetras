import Foundation

public enum TextFit {
    /// The requested size if the text fits with it, otherwise the largest size
    /// that does. `fits` must be monotonic.
    public static func size(requested: Double, minimum: Double = 1, fits: (Double) -> Bool) -> Double {
        if fits(requested) { return requested }
        var low = minimum, high = requested
        while high - low > 0.5 {
            let middle = (low + high) / 2
            if fits(middle) { low = middle } else { high = middle }
        }
        return low
    }
}
