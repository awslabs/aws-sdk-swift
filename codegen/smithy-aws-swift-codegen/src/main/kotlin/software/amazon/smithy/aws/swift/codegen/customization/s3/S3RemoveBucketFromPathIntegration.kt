/*
 * Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
 * SPDX-License-Identifier: Apache-2.0
 */
package software.amazon.smithy.aws.swift.codegen.customization.s3

import software.amazon.smithy.aws.swift.codegen.swiftmodules.AWSClientRuntimeTypes
import software.amazon.smithy.model.Model
import software.amazon.smithy.model.shapes.OperationShape
import software.amazon.smithy.model.shapes.ServiceShape
import software.amazon.smithy.model.traits.HttpLabelTrait
import software.amazon.smithy.model.traits.HttpTrait
import software.amazon.smithy.rulesengine.traits.ContextParamTrait
import software.amazon.smithy.swift.codegen.SwiftSettings
import software.amazon.smithy.swift.codegen.SwiftWriter
import software.amazon.smithy.swift.codegen.integration.ProtocolGenerator
import software.amazon.smithy.swift.codegen.integration.SwiftIntegration
import software.amazon.smithy.swift.codegen.integration.middlewares.handlers.MiddlewareShapeUtils
import software.amazon.smithy.swift.codegen.integration.serde.SerdeUtils
import software.amazon.smithy.swift.codegen.middleware.MiddlewareRenderable
import software.amazon.smithy.swift.codegen.middleware.OperationMiddleware
import software.amazon.smithy.swift.codegen.model.expectShape
import software.amazon.smithy.swift.codegen.model.getTrait
import software.amazon.smithy.swift.codegen.model.hasTrait

/**
 * With schema-based serde, removes the bucket from the start of S3 request paths.
 *
 * `AWSHttpTraitTransformer` removes `/{Bucket}` from S3 URI patterns, since the S3 endpoint rules put the bucket
 * in the endpoint.  Schema-based serde serializes the URI pattern from the untransformed model, so for each
 * operation whose pattern the transformer changed, `S3RemoveBucketFromPathMiddleware` removes the bucket's
 * path segment after the request is serialized.
 */
class S3RemoveBucketFromPathIntegration : SwiftIntegration {
    override fun enabledForService(
        model: Model,
        settings: SwiftSettings,
    ): Boolean = model.expectShape<ServiceShape>(settings.service).isS3

    override fun customizeMiddleware(
        ctx: ProtocolGenerator.GenerationContext,
        operationShape: OperationShape,
        operationMiddleware: OperationMiddleware,
    ) {
        if (!SerdeUtils.useSchemaBased(ctx)) return
        if (hasBucketRemovedFromURI(ctx.model, operationShape)) {
            operationMiddleware.appendMiddleware(operationShape, S3RemoveBucketFromPathMiddlewareRenderable)
        }
    }

    // This customization sees the model after `AWSHttpTraitTransformer` has run, so an operation it changed is
    // one whose input binds `Bucket` to a label that the URI pattern no longer has.
    private fun hasBucketRemovedFromURI(
        model: Model,
        operationShape: OperationShape,
    ): Boolean {
        val uri = operationShape.getTrait<HttpTrait>()?.uri?.toString() ?: return false
        val input = operationShape.input.orElse(null)?.let { model.expectShape(it) } ?: return false
        val bucket = input.getMember("Bucket").orElse(null) ?: return false
        return bucket.hasTrait<HttpLabelTrait>() && bucket.hasTrait<ContextParamTrait>() && !uri.contains("{Bucket}")
    }
}

private object S3RemoveBucketFromPathMiddlewareRenderable : MiddlewareRenderable {
    override val name = "S3RemoveBucketFromPathMiddleware"

    override fun render(
        ctx: ProtocolGenerator.GenerationContext,
        writer: SwiftWriter,
        op: OperationShape,
        operationStackName: String,
    ) {
        super.renderSpecific(ctx, writer, op, operationStackName, "serialize")
    }

    override fun renderMiddlewareInit(
        ctx: ProtocolGenerator.GenerationContext,
        writer: SwiftWriter,
        op: OperationShape,
    ) {
        val inputSymbol = MiddlewareShapeUtils.inputSymbol(ctx.symbolProvider, ctx.model, op)
        writer.write("\$N<\$N>()", AWSClientRuntimeTypes.Core.S3RemoveBucketFromPathMiddleware, inputSymbol)
    }
}
