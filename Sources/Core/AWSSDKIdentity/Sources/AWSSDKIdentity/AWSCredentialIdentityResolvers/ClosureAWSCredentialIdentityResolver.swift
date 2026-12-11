//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import struct Smithy.Attributes
import struct SmithyIdentity.AWSCredentialIdentity
import protocol SmithyIdentity.AWSCredentialIdentityResolver

/// ClosureAWSCredentialIdentityResolver adapts a closure into an `AWSCredentialIdentityResolver`.
///
/// It lets a resolver assembled on the fly - for example, one profile source that resolves source
/// credentials and then assumes a role with them - be wrapped in a cache like any other resolver,
/// so the profile resolver and the default chain can cache each of their sources individually.
struct ClosureAWSCredentialIdentityResolver: AWSCredentialIdentityResolver {
    private let getIdentityClosure: @Sendable (Attributes?) async throws -> AWSCredentialIdentity

    init(_ getIdentityClosure: @escaping @Sendable (Attributes?) async throws -> AWSCredentialIdentity) {
        self.getIdentityClosure = getIdentityClosure
    }

    func getIdentity(identityProperties: Attributes?) async throws -> AWSCredentialIdentity {
        try await getIdentityClosure(identityProperties)
    }
}
