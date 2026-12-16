package software.amazon.smithy.aws.swift.codegen.customization.flexiblechecksums

import software.amazon.smithy.aws.swift.codegen.swiftmodules.AWSClientRuntimeTypes
import software.amazon.smithy.aws.traits.HttpChecksumTrait
import software.amazon.smithy.model.Model
import software.amazon.smithy.model.shapes.OperationShape
import software.amazon.smithy.model.shapes.StructureShape
import software.amazon.smithy.model.traits.HttpHeaderTrait
import software.amazon.smithy.swift.codegen.SwiftSettings
import software.amazon.smithy.swift.codegen.SwiftWriter
import software.amazon.smithy.swift.codegen.integration.ProtocolGenerator
import software.amazon.smithy.swift.codegen.integration.SwiftIntegration
import software.amazon.smithy.swift.codegen.integration.middlewares.handlers.MiddlewareShapeUtils
import software.amazon.smithy.swift.codegen.middleware.MiddlewareRenderable
import software.amazon.smithy.swift.codegen.middleware.OperationMiddleware
import software.amazon.smithy.swift.codegen.model.expectShape
import software.amazon.smithy.swift.codegen.model.getTrait
import software.amazon.smithy.swift.codegen.model.shapes
import kotlin.jvm.optionals.getOrNull

class FlexibleChecksumsResponseIntegration : SwiftIntegration {
    override fun enabledForService(
        model: Model,
        settings: SwiftSettings,
    ): Boolean =
        model
            .shapes<OperationShape>()
            .any { it.hasTrait(HttpChecksumTrait::class.java) }

    override fun customizeMiddleware(
        ctx: ProtocolGenerator.GenerationContext,
        operationShape: OperationShape,
        operationMiddleware: OperationMiddleware,
    ) {
        val httpChecksumTrait = operationShape.getTrait(HttpChecksumTrait::class.java).orElse(null)
        val input = operationShape.input.orElse(null)?.let { ctx.model.expectShape<StructureShape>(it) }

        val useFlexibleChecksum =
            (httpChecksumTrait != null) &&
                (httpChecksumTrait.requestValidationModeMember?.orElse(null) != null) &&
                (input?.memberNames?.any { it == httpChecksumTrait.requestValidationModeMember.get() } == true)

        if (useFlexibleChecksum) {
            operationMiddleware.appendMiddleware(operationShape, FlexibleChecksumResponseMiddleware)
        }
    }
}

private object FlexibleChecksumResponseMiddleware : MiddlewareRenderable {
    override val name = "FlexibleChecksumResponseMiddleware"

    override fun renderMiddlewareInit(
        ctx: ProtocolGenerator.GenerationContext,
        writer: SwiftWriter,
        op: OperationShape,
    ) {
        val inputShapeName = MiddlewareShapeUtils.inputSymbol(ctx.symbolProvider, ctx.model, op).name
        val outputShapeName = MiddlewareShapeUtils.outputSymbol(ctx.symbolProvider, ctx.model, op).name
        val httpChecksumTrait = op.getTrait(HttpChecksumTrait::class.java).orElse(null)
        val validationModeMemberName = httpChecksumTrait?.requestValidationModeMember?.get()?.lowercaseFirstLetter()
        val validationModeHeaderName =
            httpChecksumTrait
                ?.requestValidationModeMember
                ?.getOrNull()
                ?.let {
                    ctx.model
                        .expectShape(op.inputShape)
                        .getMember(it)
                        .getOrNull()
                }?.getTrait<HttpHeaderTrait>()
                ?.value
                ?.let { ", validationModeHeaderName: \"$it\"" } ?: ""
        val checksumAlgosSupportedByResponse =
            httpChecksumTrait?.responseAlgorithms?.let {
                if (it.isEmpty()) {
                    ""
                } else {
                    ", algosSupportedByOperation: " +
                        it.joinToString(
                            prefix = "[\"",
                            postfix = "\"]",
                            separator = "\", \"",
                        )
                }
            } ?: ""

        writer.write(
            "\$N<\$L, \$L>(validationMode: input.\$L?.rawValue ?? \"unset\"\$L\$L)",
            AWSClientRuntimeTypes.Core.FlexibleChecksumsResponseMiddleware,
            inputShapeName,
            outputShapeName,
            validationModeMemberName,
            validationModeHeaderName,
            checksumAlgosSupportedByResponse,
        )
    }
}
