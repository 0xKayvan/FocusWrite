import Foundation

@MainActor
final class TypewriterScrollAnimator {
    private struct Motion {
        let start: CGFloat
        let target: CGFloat
        let startTime: TimeInterval
        let duration: TimeInterval
        let initialVelocity: CGFloat

        func sample(at time: TimeInterval) -> (position: CGFloat, velocity: CGFloat, finished: Bool) {
            let progress = CGFloat(min(1, max(0, (time - startTime) / duration)))
            let squared = progress * progress
            let cubed = squared * progress
            let distance = target - start
            let tangent = initialVelocity * CGFloat(duration)
            let position = start + distance * (3 * squared - 2 * cubed) + tangent * (cubed - 2 * squared + progress)
            let velocity = (distance * (6 * progress - 6 * squared) + tangent * (3 * squared - 4 * progress + 1)) /
                CGFloat(duration)
            return (position, velocity, progress == 1)
        }
    }

    var onScroll: ((CGFloat) -> Void)?
    private var motion: Motion?
    private var timer: Timer?

    var isAnimating: Bool { motion != nil }

    func animate(from start: CGFloat, to target: CGFloat) {
        guard motion?.target != target else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let distance = target - start
        let duration = min(0.35, 0.18 + sqrt(Double(abs(distance))) * 0.006)
        let previousVelocity = motion?.sample(at: now).velocity ?? 0
        let direction: CGFloat = distance >= 0 ? 1 : -1
        let speedLimit = 2.5 * abs(distance) / CGFloat(duration)
        // Keep the current velocity when another key press extends the scroll.
        let velocity = direction * min(speedLimit, max(0, previousVelocity * direction))
        motion = Motion(start: start, target: target, startTime: now, duration: duration, initialVelocity: velocity)
        if timer == nil {
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
                guard let self else {
                    timer.invalidate()
                    return
                }
                MainActor.assumeIsolated { self.advance() }
            }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        motion = nil
    }

    private func advance() {
        guard let motion else { return }
        let sample = motion.sample(at: ProcessInfo.processInfo.systemUptime)
        onScroll?(sample.finished ? motion.target : sample.position)
        if sample.finished { stop() }
    }
}
