package software.amazon.smithy.aws.swift.codegen.protocols.rpcv2json

import software.amazon.smithy.aws.swift.codegen.AWSHTTPProtocolCustomizations
import software.amazon.smithy.aws.swift.codegen.plugins.UnknownAWSHTTPServiceErrorPlugin
import software.amazon.smithy.model.traits.TimestampFormatTrait
import software.amazon.smithy.swift.codegen.SwiftWriter
import software.amazon.smithy.swift.codegen.integration.Plugin
import software.amazon.smithy.swift.codegen.swiftmodules.SmithyRPCv2JSONTypes

class AWSRpcV2JsonCustomizations : AWSHTTPProtocolCustomizations() {
    override val plugins: List<Plugin> = listOf(UnknownAWSHTTPServiceErrorPlugin())

    // rpcv2Json always uses epoch-seconds; the timestampFormat trait is ignored.
    override val defaultTimestampFormat = TimestampFormatTrait.Format.EPOCH_SECONDS

    override fun renderClientProtocol(writer: SwiftWriter): String = writer.format("\$N()", SmithyRPCv2JSONTypes.HTTPClientProtocol)
}
