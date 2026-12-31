
// Appended to mlx-swift-lm's Package.swift by the Xcode 26 build (see build-ipa.yml).
// Swift 5 mode, plus the Swift 6 syntax and inference rules the library is written against.
package.swiftLanguageModes = [.v5]
for target in package.targets where target.type == .regular {
    target.swiftSettings = (target.swiftSettings ?? []) + [
        "BareSlashRegexLiterals", "ForwardTrailingClosures", "ImplicitOpenExistentials",
        "InferSendableFromCaptures", "DisableOutwardActorInference",
        "GlobalActorIsolatedTypesUsability", "IsolatedDefaultValues",
    ].map { SwiftSetting.enableUpcomingFeature($0) }
}
