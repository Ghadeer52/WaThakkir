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
    private let decisionWindows = 24       // 24 windows x 5 s = the last 2 minutes
    private let minPrayingWindows = 12     // "prayer" if at least half of them say Praying

    // MARK: Output
    /// Called once per session, on the main thread, when a prayer is detected.
    var onPrayerDetected: ((Date) -> Void)?
    /// Optional: the latest label for each 5-second window, handy for a debug screen.
    var onWindowResult: ((String, Double) -> Void)?

    // MARK: Internals
    private let motion = CMMotionManager()
    private let queue = OperationQueue()
    private let model: MLModel
    private var stateIn: MLMultiArray?
    private var buffer: [[Double]] = []    // 9 values per sample
    private var recent: [Bool] = []        // last `decisionWindows` results: true = Praying
    private var alreadyDetected = false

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
        buffer.removeAll(); recent.removeAll(); alreadyDetected = false; resetState()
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
        buffer.removeAll(); recent.removeAll()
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
        recent.append(isPraying)
        if recent.count > decisionWindows { recent.removeFirst() }
        let praying = recent.filter { $0 }.count

        DispatchQueue.main.async { self.onWindowResult?(isPraying ? "Praying" : "NotPraying", probability) }

        if !alreadyDetected && recent.count == decisionWindows && praying >= minPrayingWindows {
            alreadyDetected = true
            DispatchQueue.main.async { self.onPrayerDetected?(Date()) }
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