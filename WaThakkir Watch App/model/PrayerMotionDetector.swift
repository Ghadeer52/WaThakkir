import Foundation
import CoreMotion
import CoreML

/// Runs the Create ML prayer model on live Apple Watch motion.
///
/// How to use it from the session logic:
///   let detector = PrayerMotionDetector()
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
    /// Called on the main thread when a prayer has ended: at least a minute of praying,
    /// then the model stopped seeing it. The date is when the praying stopped.
    /// It can be called again later in the session if he prays again.
    var onPrayerDetected: ((Date) -> Void)?

    /// Main thread. True while a prayer (a full minute of praying) is under way.
    /// Read after the 5-minute wait: true means he is still praying.
    private(set) var isPrayingNow = false

    /// Optional: for each 5-second window, its label, p(Praying), and whether a prayer
    /// (a full minute of praying) is under way. Handy for a debug screen.
    var onWindowResult: ((String, Double, Bool) -> Void)?

    // MARK: Internals
    private let motion = CMMotionManager()
    private let queue = OperationQueue()
    private let model: MLModel
    private var stateIn: MLMultiArray?
    private var buffer: [[Double]] = []    // 9 values per sample
    private var decider = PrayerEndDecider()

    // Column names exactly as in the training CSVs, in the same order.
    private let featureNames = ["totalAccX", "totalAccY", "totalAccZ",
                                "userAccX", "userAccY", "userAccZ",
                                "rotX", "rotY", "rotZ"]

    init() {
        let config = MLModelConfiguration()
        // Xcode generates the `PrayerDetector` class from PrayerDetector.mlmodel
        model = try! PrayerDetector(configuration: config).model
        queue.maxConcurrentOperationCount = 1
        resetState()
    }

    func start() {
        guard motion.isDeviceMotionAvailable else { return }
        buffer.removeAll(); decider.reset(); resetState()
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
        // Clear on the motion queue, where `buffer` and `decider` are used.
        queue.addOperation { [weak self] in
            self?.buffer.removeAll()
            self?.decider.reset()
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
        let ended = decider.add(isPraying: isPraying, windowEnd: Date())
        let inPrayer = decider.inPrayer

        DispatchQueue.main.async {
            self.isPrayingNow = inPrayer
            self.onWindowResult?(isPraying ? "Praying" : "NotPraying", probability, inPrayer)
            if let ended { self.onPrayerDetected?(ended) }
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
