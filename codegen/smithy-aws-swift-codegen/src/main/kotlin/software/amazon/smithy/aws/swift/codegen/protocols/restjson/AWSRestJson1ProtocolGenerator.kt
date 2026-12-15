/*
 * Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
 * SPDX-License-Identifier: Apache-2.0.
 */
package software.amazon.smithy.aws.swift.codegen.protocols.restjson

import software.amazon.smithy.aws.swift.codegen.middleware.AWSOperationEndpointResolverMiddleware
import software.amazon.smithy.aws.swift.codegen.middleware.UserAgentMiddleware
import software.amazon.smithy.aws.swift.codegen.swiftmodules.AWSClientRuntimeTypes
import software.amazon.smithy.swift.codegen.aws.protocols.restjson.RestJson1ProtocolGenerator

class AWSRestJson1ProtocolGenerator :
    RestJson1ProtocolGenerator(
        customizations = AWSRestJSON1Customizations(),
        operationEndpointResolverMiddlewareFactory = { ctx, sym -> AWSOperationEndpointResolverMiddleware(ctx, sym) },
        userAgentMiddlewareFactory = { ctx -> UserAgentMiddleware(ctx.settings) },
        serviceErrorProtocolSymbolOverride = AWSClientRuntimeTypes.Core.AWSServiceError,
        clockSkewErrorClassifierSymbolOverride = AWSClientRuntimeTypes.Core.AWSClockSkewErrorClassifier,
        retryErrorInfoProviderSymbolOverride = AWSClientRuntimeTypes.Core.AWSRetryErrorInfoProvider,
    )
