//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import class Smithy.Context
import protocol Smithy.RequestMessageSerializer
import struct SmithyHTTPAPI.Headers
import class SmithyHTTPAPI.HTTPRequest
import class SmithyHTTPAPI.HTTPRequestBuilder

/// Removes the headers, body and (optionally) query items that schema-based serde wrote to the request,
/// so that a presigned URL carries only what the operation's presign-URL serializers add after it.
///
/// Schema-based serde writes every HTTP binding at once, while a presigned URL can only carry
/// what is in the URL.  This keeps schema-based presigned URLs the same as the ones legacy serde produces,
/// which never serialized headers or a body for presigned URLs.
@_spi(PresignedURLRequestReset)
public struct PresignedURLRequestReset<InputType> {
    public let id: Swift.String = "PresignedURLRequestReset"

    private let retainQueryItems: Bool

    /// Creates a reset step for a presigned URL.
    /// - Parameter retainQueryItems: Whether to keep the query items written by the operation's `@httpQuery` bindings.
    public init(retainQueryItems: Bool) {
        self.retainQueryItems = retainQueryItems
    }
}

extension PresignedURLRequestReset: RequestMessageSerializer {
    public typealias RequestType = HTTPRequest

    public func apply(input: InputType, builder: HTTPRequestBuilder, attributes: Context) throws {
        builder.headers = Headers()
        builder.withBody(.noStream)
        if !retainQueryItems {
            builder.replacingQueryItems([])
        }
    }
}
