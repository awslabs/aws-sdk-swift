package software.amazon.smithy.aws.swift.codegen.customization.s3

import software.amazon.smithy.aws.swift.codegen.swiftmodules.AWSClientRuntimeTypes
import software.amazon.smithy.codegen.core.Symbol
import software.amazon.smithy.model.Model
import software.amazon.smithy.model.shapes.ServiceShape
import software.amazon.smithy.swift.codegen.StructureGenerator
import software.amazon.smithy.swift.codegen.SwiftSettings
import software.amazon.smithy.swift.codegen.integration.SectionWriter
import software.amazon.smithy.swift.codegen.integration.SectionWriterBinding
import software.amazon.smithy.swift.codegen.integration.SwiftIntegration
import software.amazon.smithy.swift.codegen.model.expectShape
import software.amazon.smithy.swift.codegen.swiftmodules.SwiftTypes

/**
 * S3's errors conform to `AWSS3ServiceError`, and read its `x-amz-id-2` request ID from the HTTP response.
 */
class S3ErrorIntegration : SwiftIntegration {
    override val order: Byte
        get() = 127

    override fun enabledForService(
        model: Model,
        settings: SwiftSettings,
    ): Boolean = model.expectShape<ServiceShape>(settings.service).isS3

    override val sectionWriters: List<SectionWriterBinding>
        get() =
            listOf(
                SectionWriterBinding(StructureGenerator.AdditionalErrorMembers, s3Members),
            )

    private val s3Members =
        SectionWriter { writer, _ ->
            writer.write("public var requestID2: \$T { httpResponse.requestID2 }", SwiftTypes.String)
        }

    override fun serviceErrorProtocolSymbol(): Symbol? = AWSClientRuntimeTypes.RestXML.S3.AWSS3ServiceError
}
