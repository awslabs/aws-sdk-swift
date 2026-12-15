//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import Foundation
import XCTest
import struct Smithy.Attributes
import struct SmithyIdentity.AWSCredentialIdentity
import protocol SmithyIdentity.AWSCredentialIdentityResolver
@testable import AWSSDKIdentity

class CachedAWSCredentialIdentityResolverTests: XCTestCase {

    actor Counter {
        private var value: Int = 0

        func increment() {
            value += 1
        }

        func get() -> Int {
            return value
        }
    }

    /// A manually-advanced clock, so cache expiration does not depend on wall-clock timing.
    actor TestClock {
        private(set) var now = Date(timeIntervalSince1970: 1_000_000)

        func advance(by interval: TimeInterval) {
            now = now.addingTimeInterval(interval)
        }
    }

    func testGetIdentity() async throws {
        let counter = Counter()
        let clock = TestClock()
        let accessKey = UUID().uuidString
        let secret = UUID().uuidString
        let accountID = UUID().uuidString
        let coreProvider = MockAWSCredentialIdentityResolver {
            await counter.increment()
            return .init(accessKey: accessKey, secret: secret, accountID: accountID)
        }
        let subject = CachedAWSCredentialIdentityResolver(
            source: coreProvider,
            refreshTime: 60.0,
            now: { await clock.now }
        )

        _ = try await subject.getIdentity()
        _ = try await subject.getIdentity()
        _ = try await subject.getIdentity()
        _ = try await subject.getIdentity()

        // Counter is 1 because the last three accesses use cached credentials
        let finalCount = await counter.get()
        XCTAssertEqual(finalCount, 1)

        // Just before expiration, cached credentials are still used
        await clock.advance(by: 59.0)
        _ = try await subject.getIdentity()
        let countBeforeExpiration = await counter.get()
        XCTAssertEqual(countBeforeExpiration, 1)

        // Advance to the refresh time so the cache expires
        await clock.advance(by: 1.0)
        let credentials = try await subject.getIdentity()

        // Counter is 2 because the cache expired
        let countAfterExpiration = await counter.get()
        XCTAssertEqual(countAfterExpiration, 2)
        XCTAssertEqual(credentials.accessKey, accessKey)
        XCTAssertEqual(credentials.secret, secret)
        XCTAssertEqual(credentials.accountID, accountID)
    }

    // An eligible SDK source is wrapped in a CredentialsCache, so the refresh lifecycle decides when to
    // refetch and refreshTime is ignored. refreshTime 0 would refetch on every call in the plain path.
    func testEligibleSourceUsesRefreshLifecycleIgnoringRefreshTime() async throws {
        let counter = Counter()
        let expiration = Date().addingTimeInterval(3600)
        let source = EligibleMockResolver {
            await counter.increment()
            return AWSCredentialIdentity(accessKey: "AK", secret: "SK", expiration: expiration)
        }
        let subject = CachedAWSCredentialIdentityResolver(source: source, refreshTime: 0, now: { Date() })

        _ = try await subject.getIdentity()
        _ = try await subject.getIdentity()
        _ = try await subject.getIdentity()

        let count = await counter.get()
        XCTAssertEqual(count, 1, "an eligible SDK source should be cached by the refresh lifecycle, not refetched per refreshTime")
    }

    // Invalidating an eligible-source wrapper routes through the lifecycle cache and forces the next call
    // to refresh. A customer's own source has no lifecycle cache, so invalidate is a no-op there.
    func testEligibleSourceInvalidateForcesRefresh() async throws {
        let counter = Counter()
        let expiration = Date().addingTimeInterval(3600)
        let source = EligibleMockResolver {
            await counter.increment()
            let n = await counter.get()
            return AWSCredentialIdentity(accessKey: "AK\(n)", secret: "SK", expiration: expiration)
        }
        let subject = CachedAWSCredentialIdentityResolver(source: source, refreshTime: 60, now: { Date() })

        let first = try await subject.getIdentity()
        XCTAssertEqual(first.accessKey, "AK1")

        await subject.invalidate(first)
        let second = try await subject.getIdentity()
        XCTAssertEqual(second.accessKey, "AK2", "invalidate should route through the lifecycle cache and force a refresh")
    }
}

/// An SDK-style source the refresh lifecycle covers, for exercising the eligible-source path.
private struct EligibleMockResolver: AWSCredentialIdentityResolver, RefreshLifecycleEligible {
    let onGetIdentity: @Sendable () async throws -> AWSCredentialIdentity

    init(_ onGetIdentity: @escaping @Sendable () async throws -> AWSCredentialIdentity) {
        self.onGetIdentity = onGetIdentity
    }

    func getIdentity(identityProperties: Attributes?) async throws -> AWSCredentialIdentity {
        try await onGetIdentity()
    }
}
