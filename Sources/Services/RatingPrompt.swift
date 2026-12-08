import Foundation

/// Decides when to ask for an App Store rating.
///
/// The ask comes right after someone confirms that super reached their fund, the moment the app
/// has just done its job. It waits for the second real confirmation, so the person has used the
/// app across at least two paydays, and asks at most once per app version. Apple shows the prompt
/// at most three times a year and may skip it, so a `true` here is a request, not a promise.
enum RatingPrompt {
    static let confirmationsBeforeAsking = 2

    private static let countKey = "ratingPrompt.confirmations"
    private static let askedVersionKey = "ratingPrompt.lastAskedVersion"

    static func shouldAsk(confirmations: Int, lastAskedVersion: String?, currentVersion: String) -> Bool {
        confirmations >= confirmationsBeforeAsking && lastAskedVersion != currentVersion
    }

    /// Counts one confirmation of a real (not sample) payslip and says whether to ask now.
    /// When it says yes, it also records this version as asked.
    static func recordConfirmation(defaults: UserDefaults = .standard,
                                   currentVersion: String = appVersion) -> Bool {
        let count = defaults.integer(forKey: countKey) + 1
        defaults.set(count, forKey: countKey)
        let ask = shouldAsk(confirmations: count,
                            lastAskedVersion: defaults.string(forKey: askedVersionKey),
                            currentVersion: currentVersion)
        if ask { defaults.set(currentVersion, forKey: askedVersionKey) }
        return ask
    }

    static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }
}
