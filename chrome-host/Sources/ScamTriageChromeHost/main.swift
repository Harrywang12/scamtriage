import ChromeNativeMessagingHostCore
import Foundation

let callerOrigin = CommandLine.arguments.dropFirst().first
NativeMessagingHost().run(callerOrigin: callerOrigin)
