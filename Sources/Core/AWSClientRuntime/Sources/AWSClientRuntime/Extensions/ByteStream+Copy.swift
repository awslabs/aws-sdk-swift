//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import struct Foundation.Data
import enum Smithy.ByteStream
import class SmithyStreams.BufferedStream

extension ByteStream {

    // Copy an existing ByteStream, optionally with new data
    public func copy(data: Data?) -> ByteStream {
        switch self {
        case .data(let existingData):
            return .data(data ?? existingData)
        case .stream(let existingStream):
            return .stream(data != nil ? BufferedStream(data: data, isClosed: true) : existingStream)
        case .noStream:
            return .noStream
        }
    }
}
