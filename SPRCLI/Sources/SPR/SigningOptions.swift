//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import ArgumentParser
import Foundation

/// Options for signing a package release.
///
/// Signing is performed by SwiftPM's own signer (`swift package-registry publish --dry-run`),
/// so these options are passed through to it and follow its rules:
/// either `--signing-identity`, or `--private-key-path` together with `--cert-chain-paths`.
/// When no signing option is provided, the release is published unsigned.
public struct SigningOptions: ParsableArguments {

    @Option(help: "The label of the signing identity to retrieve from the system's identity store (i.e. the macOS Keychain).  Mutually exclusive with --private-key-path and --cert-chain-paths.  If no signing option is provided, the release is published unsigned.")
    public var signingIdentity: String?

    @Option(help: "The path to the signing certificate's PKCS#8 private key (DER-encoded, ECDSA P-256).  Requires --cert-chain-paths.")
    public var privateKeyPath: String?

    @Option(parsing: .upToNextOption, help: "Path(s) to the signing certificate (DER-encoded) and optionally the rest of its certificate chain, ordered leaf first and root last.  Requires --private-key-path.")
    public var certChainPaths: [String] = []

    public init() {}

    /// `true` if any signing option was provided.
    public var isSigning: Bool {
        signingIdentity != nil || privateKeyPath != nil || !certChainPaths.isEmpty
    }

    public func validate() throws {
        switch (signingIdentity, privateKeyPath, certChainPaths.isEmpty) {
        case (nil, nil, true), (.some, nil, true), (nil, .some, false):
            return
        default:
            throw ValidationError("Provide either --signing-identity, or both --private-key-path and --cert-chain-paths.")
        }
    }

    /// The signing options as arguments to `swift package-registry publish`.
    ///
    /// Paths are made absolute since SwiftPM requires it, and because `swift` is run in the package's directory.
    var swiftPMArguments: [String] {
        var arguments = [String]()
        if let signingIdentity {
            arguments += ["--signing-identity", signingIdentity]
        }
        if let privateKeyPath {
            arguments += ["--private-key-path", absolutePath(privateKeyPath)]
        }
        if !certChainPaths.isEmpty {
            arguments += ["--cert-chain-paths"] + certChainPaths.map(absolutePath)
        }
        return arguments
    }

    private func absolutePath(_ path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.path
    }
}
