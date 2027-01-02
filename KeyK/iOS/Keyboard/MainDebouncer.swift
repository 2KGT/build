import Foundation

final class MainDebouncer {
    private let timer: DispatchSourceTimer
    private var armed = false
    private(set) var fireCount = 0
    var action: (() -> Void)?

    init(queue: DispatchQueue = .main) {
        timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .distantFuture, repeating: .never)
        timer.setEventHandler { [weak self] in
            guard let self, self.armed else { return }
            self.armed = false
            self.fireCount += 1
            self.action?()
        }
        timer.resume()
    }

    func schedule(after delay: TimeInterval) {
        armed = true
        timer.schedule(deadline: .now() + delay, repeating: .never)
    }

    func cancel() {
        armed = false
        timer.schedule(deadline: .distantFuture, repeating: .never)
    }

    var isArmed: Bool { armed }

    deinit {
        timer.setEventHandler {}
        timer.cancel()
    }
}
