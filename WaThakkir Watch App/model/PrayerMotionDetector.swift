import Foundation
import CoreMotion
import CoreML

/// Runs the Create ML prayer model on live Apple Watch motion.
///
/// The model says "Praying" in the 5-second windows with the takbir. The detector counts
/// those windows (see TakbirCounter): a prayer is found once it has counted one less than
/// the prayer's takbirs, or more.
///
/// How to use it from the session logic:
///   let detector = PrayerMotionDetector(prayer: .asr)
///   detector.onPrayerDetected = { time in /* start the 5-minute wait, then ask "Did you pray?" */ }
///   detector.start()   // when the prayer session starts (after the user taps Start)
///   detector.stop()    // when the session ends (prayer confirmed or 1 hour passed)
///
/// Setup: drag PrayerDetector.mlmodel into the Watch app target.
/// If you named the model file something else, change `PrayerDetector` below.
final class PrayerMotionDetector {

    // MARK: Settings. These must match the Create ML training settings.
    private let sampleRate = 20.0          // Hz, same as the dataset
    private let windowSize = 100           // Prediction Window Size in Create ML (5 seconds)

    // MARK: Output
    /// Called on the main thread when the takbirs counted reach the prayer's number minus one.
    /// The date is the time of the last "Praying" window. It can be called again later in the
    /// session if he prays again (after two quiet minutes).
    var onPrayerDetected: ((Date) -> Void)?

    /// Main thread. True while the last "Praying" window was less than a minute ago.
    /// Read after the 5-minute wait: true means he is still praying.
    private(set) var isPrayingNow = false

    /// Optional: for each 5-second window, its label, p(Praying), and the takbirs counted so far.
    /// Handy for a debug screen.
    var onWindowResult: ((String, Double, Int) -> Void)?

    // MARK: Internals
    private let motion = CMMotionManager()
    private let queue = OperationQueue()
    private let model: MLModel
    private var stateIn: MLMultiArray?
    private var buffer: [[Double]] = []    // 9 values per sample
    private var counter: TakbirCounter

    // Column names exactly as in the training CSVs, in the same order.
    private let featureNames = ["totalAccX", "totalAccY", "totalAccZ",
                                "userAccX", "userAccY", "userAccZ",
                                "rotX", "rotY", "rotZ"]

    /// `prayer` decides how many takbirs are needed (Fajr 5, Maghrib 8, the others 11).
    init(prayer: Prayer) {
        let config = MLModelConfiguration()
        // Xcode generates the `PrayerDetector` class from PrayerDetector.mlmodel
        model = try! PrayerDetector(configuration: config).model
        counter = TakbirCounter(required: prayer.requiredTakbirs)
        queue.maxConcurrentOperationCount = 1
        resetState()
    }

    func start() {
        guard motion.isDeviceMotionAvailable else { return }
        buffer.removeAll(); counter.reset(); resetState()
        motion.deviceMotionUpdateInterval = 1.0 / sampleRate
        motion.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
            guard let self, let d = data else { return }
            let g = d.gravity, a = d.userAcceleration, r = d.rotationRate
            self.buffer.append([g.x + a.x, g.y + a.y, g.z + a.z,   // totalAcc (g)
                                a.x, a.y, a.z,                     // userAcc (g)
                                r.x, r.y, r.z])                    // rotation (rad/s)
            if self.buffer.count == self.windowSize {
                self.classify(self.buffer)
                self.buffer.removeAll()                            // windows don't overlap, as in training
            }
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        // Clear on the motion queue, where `buffer` and `counter` are used.
        queue.addOperation { [weak self] in
            self?.buffer.removeAll()
            self?.counter.reset()
        }
        isPrayingNow = false
    }

    // MARK: Model
    private func classify(_ window: [[Double]]) {
        do {
            var inputs: [String: MLFeatureValue] = [:]
            for (i, name) in featureNames.enumerated() {
                let arr = try MLMultiArray(shape: [NSNumber(value: windowSize)], dataType: .double)
                for t in 0..<windowSize { arr[t] = NSNumber(value: window[t][i]) }
                inputs[name] = MLFeatureValue(multiArray: arr)
            }
            if let s = stateIn { inputs["stateIn"] = MLFeatureValue(multiArray: s) }

            let out = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: inputs))
            if let s = out.featureValue(for: "stateOut")?.multiArrayValue { stateIn = s }

            let label = out.featureValue(for: "label")?.stringValue ?? "NotPraying"
            let probs = out.featureValue(for: "labelProbability")?.dictionaryValue
            let pPraying = (probs?["Praying"] as? NSNumber)?.doubleValue ?? 0
            decide(isPraying: label == "Praying", probability: pPraying)
        } catch {
            print("PrayerMotionDetector error: \(error)")
        }
    }

    private func decide(isPraying: Bool, probability: Double) {
        let found = counter.add(isPraying: isPraying, windowEnd: Date())
        let takbirs = counter.count
        let stillPraying = counter.isPrayingNow

        DispatchQueue.main.async {
            self.isPrayingNow = stillPraying
            self.onWindowResult?(isPraying ? "Praying" : "NotPraying", probability, takbirs)
            if let found { self.onPrayerDetected?(found) }
        }
    }

    /// Activity classifiers carry a memory (stateIn) between windows. Start it at zero.
    private func resetState() {
        guard let desc = model.modelDescription.inputDescriptionsByName["stateIn"],
              let c = desc.multiArrayConstraint,
              let s = try? MLMultiArray(shape: c.shape, dataType: .double) else { stateIn = nil; return }
        for i in 0..<s.count { s[i] = 0 }
        stateIn = s
    }
}
