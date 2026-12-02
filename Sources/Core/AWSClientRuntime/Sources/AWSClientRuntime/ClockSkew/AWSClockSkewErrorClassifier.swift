//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import typealias ClientRuntime.ClockSkewErrorClassifier
import protocol ClientRuntime.ModeledError
import protocol ClientRuntime.ServiceError

/// Identifies the errors that the Retry Behavior SEP classifies as clock skew errors.
///
/// These errors are retried only when the skew observed from the response exceeds the skew detection threshold.
public enum AWSClockSkewErrorClassifier {

    public static func classifier() -> ClockSkewErrorClassifier {
        return isClockSkewError(_:)
    }

    @Sendable
    static func isClockSkewError(_ error: Error) -> Bool {
        if let code = (error as? ServiceError)?.typeName, clockSkewErrorCodes.contains(code) {
            return true
        }
        if let modeledError = error as? ModeledError, clockSkewErrorCodes.contains(type(of: modeledError).typeName) {
            return true
        }
        return false
    }
}

private let clockSkewErrorCodes: Set = [
    "InvalidSignatureException",
    "SignatureDoesNotMatch",
    "AuthFailure",
    "RequestTimeTooSkewed",
    "AccessDeniedException",
]
