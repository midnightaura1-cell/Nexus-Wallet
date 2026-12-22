/// Allows a number of requests per minute for each client, with short bursts.
actor RateLimiter {
    private struct Bucket {
        var tokens: Double
        var updated: ContinuousClock.Instant
    }

    private let limit: Double
    private var buckets: [String: Bucket] = [:]

    init(perMinute: Int) { limit = Double(perMinute) }

    /// - Returns: `nil` if the request may proceed, otherwise the seconds to wait.
    func secondsToWait(_ client: String, now: ContinuousClock.Instant = .now) -> Int? {
        var bucket = buckets[client] ?? Bucket(tokens: limit, updated: now)
        bucket.tokens = min(limit, bucket.tokens + (now - bucket.updated) / .seconds(60) * limit)
        bucket.updated = now
        defer { buckets[client] = bucket }
        guard bucket.tokens >= 1 else { return max(1, Int(((1 - bucket.tokens) / limit * 60).rounded(.up))) }
        bucket.tokens -= 1
        return nil
    }
}
