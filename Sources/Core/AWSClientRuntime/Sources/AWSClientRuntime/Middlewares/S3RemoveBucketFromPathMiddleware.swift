//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import class Smithy.Context
import protocol Smithy.RequestMessageSerializer
import class SmithyHTTPAPI.HTTPRequest
import class SmithyHTTPAPI.HTTPRequestBuilder

/// Removes the bucket from the start of an S3 request's path, after schema-based serde has written it.
///
/// S3's models bind `Bucket` to the first segment of the URI, i.e. `/{Bucket}/{Key+}`, but the S3 endpoint
/// rules put the bucket in the endpoint, either in the host (virtual-hosted style) or at the start of the
/// endpoint's path (path style).  Legacy serde removes `/{Bucket}` from the URI pattern at codegen time;
/// schema-based serde serializes the model's URI pattern as written, so the bucket's path segment is removed
/// here instead.
///
/// Only use this on operations whose URI pattern starts with `/{Bucket}`.
@_spi(S3RemoveBucketFromPathMiddleware)
public struct S3RemoveBucketFromPathMiddleware<InputType> {
    public let id: Swift.String = "S3RemoveBucketFromPathMiddleware"

    public init() {}

    /// The path with its first segment removed, i.e. `/bucket/key` becomes `/key` & `/bucket` becomes `/`.
    ///
    /// The bucket is a percent-encoded label, so it never contains a `/`.
    static func removingFirstSegment(of path: String) -> String {
        let segments = path.drop { $0 == "/" }
        guard let slash = segments.firstIndex(of: "/") else { return "/" }
        return String(segments[slash...])
    }
}

extension S3RemoveBucketFromPathMiddleware: RequestMessageSerializer {
    public typealias RequestType = HTTPRequest

    public func apply(input: InputType, builder: HTTPRequestBuilder, attributes: Context) throws {
        let path = Self.removingFirstSegment(of: builder.path)
        builder.withPath(path)
        // The endpoint resolver builds the final path from the path in the context.
        attributes.path = path
    }
}
