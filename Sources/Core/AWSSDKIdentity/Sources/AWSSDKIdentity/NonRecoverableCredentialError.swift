//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

/// NonRecoverableCredentialError is a credential failure that retrying can't fix, for example an
/// expired SSO session. The cache raises it right away instead of backing off, then caches it for
/// 1 to 5 seconds.
public struct NonRecoverableCredentialError: Error {

    /// underlying is the error from the credential source, or nil if the message says it all.
    public let underlying: (any Error)?

    /// actionableMessage tells the customer what to do, for example "run `aws sso login`".
    public let actionableMessage: String

    init(underlying: (any Error)? = nil, actionableMessage: String) {
        self.underlying = underlying
        self.actionableMessage = actionableMessage
    }
}

extension NonRecoverableCredentialError: CustomStringConvertible {

    public var description: String {
        guard let underlying else { return actionableMessage }
        return "\(actionableMessage) Underlying error: \(underlying)"
    }
}

/// NonRecoverableWhenNoValidCachedCredentialsError is an internal signal from a token-backed source
/// (SSO) whose token failed: the caching layer treats it as a recoverable refresh failure while the
/// cached credentials are still valid, and as a NonRecoverableCredentialError once they are missing
/// or expired. It is never surfaced to callers directly; the cache converts it.
struct NonRecoverableWhenNoValidCachedCredentialsError: Error {
    let underlying: (any Error)?
    let actionableMessage: String
}
