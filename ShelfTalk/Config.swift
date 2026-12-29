import Foundation

enum Config {
    /// A TensorPass site key (`tpk_...`). It is public and grants no access by itself. Left empty, the chat
    /// offers the sign in to OpenRouter. With a key, it also offers TensorPass and its free answers.
    static let siteKey = ""

    /// The page's port on this device. It is fixed because the page's origin, and so its stored sign in,
    /// depends on it.
    static let port: UInt16 = 4610

    /// Debug builds launched with `-demoWallet` answer from a script instead of a real AI account.
    static var usesDemoWallet: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-demoWallet")
        #else
        false
        #endif
    }
}
