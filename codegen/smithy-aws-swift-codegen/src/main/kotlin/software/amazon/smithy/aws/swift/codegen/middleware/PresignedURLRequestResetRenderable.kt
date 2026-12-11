package software.amazon.smithy.aws.swift.codegen.middleware

import software.amazon.smithy.aws.swift.codegen.swiftmodules.AWSClientRuntimeTypes
import software.amazon.smithy.codegen.core.Symbol
import software.amazon.smithy.model.shapes.OperationShape
import software.amazon.smithy.swift.codegen.SwiftWriter
import software.amazon.smithy.swift.codegen.integration.ProtocolGenerator
import software.amazon.smithy.swift.codegen.middleware.MiddlewareRenderable

// Inserts `PresignedURLRequestReset` into a schema-based presign-URL operation, right after the
// client protocol serializes the input.  It removes the headers & body (and, unless `retainQueryItems`
// is set, the query items) so the presign-URL serializers that follow produce the same URL as legacy serde.
class PresignedURLRequestResetRenderable(
    private val inputSymbol: Symbol,
    private val retainQueryItems: Boolean,
) : MiddlewareRenderable {
    override val name = "PresignedURLRequestReset"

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
        writer.write(
            "\$N<\$N>(retainQueryItems: \$L)",
            AWSClientRuntimeTypes.Core.PresignedURLRequestReset,
            inputSymbol,
            retainQueryItems,
        )
    }
}
