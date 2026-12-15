package software.amazon.smithy.aws.swift.codegen.customization

import software.amazon.smithy.codegen.core.Symbol
import software.amazon.smithy.model.shapes.IntegerShape
import software.amazon.smithy.model.shapes.ListShape
import software.amazon.smithy.model.shapes.Shape
import software.amazon.smithy.model.shapes.ShapeId
import software.amazon.smithy.model.shapes.TimestampShape
import software.amazon.smithy.model.traits.HttpQueryTrait
import software.amazon.smithy.swift.codegen.Middleware
import software.amazon.smithy.swift.codegen.SwiftWriter
import software.amazon.smithy.swift.codegen.integration.ProtocolGenerator
import software.amazon.smithy.swift.codegen.integration.serde.SerdeUtils
import software.amazon.smithy.swift.codegen.model.getTrait
import software.amazon.smithy.swift.codegen.model.isEnum
import software.amazon.smithy.swift.codegen.swiftmodules.SmithyHTTPAPITypes
import software.amazon.smithy.swift.codegen.swiftmodules.SmithyTypes
import software.amazon.smithy.swift.codegen.swiftmodules.SwiftTypes

class InputTypeGETQueryItemMiddleware(
    private val ctx: ProtocolGenerator.GenerationContext,
    val inputSymbol: Symbol,
    outputSymbol: Symbol,
    outputErrorSymbol: Symbol,
    val inputShape: Shape,
    private val writer: SwiftWriter,
) : Middleware(writer, inputSymbol) {
    override val typeName = "${inputSymbol.name}GETQueryItemMiddleware"

    override fun renderExtensions() {
        writer.openBlock(
            "extension \$L: \$N {",
            "}",
            typeName,
            SmithyTypes.RequestMessageSerializer,
        ) {
            writer.write("public typealias InputType = \$L", inputSymbol.name)
            writer.write("public typealias RequestType = \$N", SmithyHTTPAPITypes.HTTPRequest)
            writer.write("")
            writer.openBlock(
                "public func apply(input: InputType, builder: \$N, attributes: \$N) throws {",
                "}",
                SmithyHTTPAPITypes.HTTPRequestBuilder,
                SmithyTypes.Context,
            ) {
                writer.write("\${C|}", Runnable { renderApplyBody() })
            }
        }
    }

    private fun renderApplyBody() {
        if (SerdeUtils.useSchemaBased(ctx)) {
            // With schema-based serde, the schema serializer runs before this one and writes the
            // input to the request body, along with its Content-Type.  A presigned URL carries the input
            // in its query string instead, and is sent without a body or Content-Type, so remove both
            // before they get signed.
            writer.write("builder.withBody(.noStream)")
            writer.write("builder.headers.remove(name: \"Content-Type\")")
        }
        for (member in inputShape.members()) {
            val memberName = ctx.symbolProvider.toMemberName(member)
            val queryKey = member.getTrait<HttpQueryTrait>()?.value ?: member.memberName

            val memberTargetShape = ctx.model.expectShape(member.target)
            if (memberTargetShape is IntegerShape || memberTargetShape is TimestampShape) {
                continue
            }
            writer.openBlock("if let $memberName = input.$memberName {", "}") {
                when (memberTargetShape) {
                    is ListShape -> {
                        val rawValueIfNeeded = rawValueIfNeeded(memberTargetShape.member.target)
                        val queryValue = "item$rawValueIfNeeded"
                        writer.openBlock("$memberName.forEach { item in ", "}") {
                            writeRenderItem(queryKey, queryValue)
                        }
                    }
                    else -> {
                        val rawValueIfNeeded = rawValueIfNeeded(member.target)
                        val queryValue = "${memberName}$rawValueIfNeeded"
                        writeRenderItem(queryKey, queryValue)
                    }
                }
            }
        }
    }

    private fun rawValueIfNeeded(shapeId: ShapeId): String = if (ctx.model.expectShape(shapeId).isEnum) ".rawValue" else ""

    private fun writeRenderItem(
        queryKey: String,
        queryValue: String,
    ) {
        writer.write(
            "let queryItem = \$N(name: \$S.urlPercentEncoding(), value: \$N(\$L).urlPercentEncoding())",
            SmithyTypes.URIQueryItem,
            queryKey,
            SwiftTypes.String,
            queryValue,
        )
        writer.write("builder.withQueryItem(queryItem)")
    }

    override fun generateInit() {
        writer.write("public init() {}")
    }
}
