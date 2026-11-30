/*
 * Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
 * SPDX-License-Identifier: Apache-2.0.
 */

package software.amazon.smithy.aws.swift.codegen.protocols.ec2query

import software.amazon.smithy.aws.swift.codegen.AWSHTTPProtocolCustomizations
import software.amazon.smithy.aws.swift.codegen.plugins.UnknownAWSHTTPServiceErrorPlugin
import software.amazon.smithy.swift.codegen.SwiftWriter
import software.amazon.smithy.swift.codegen.aws.protocols.ec2query.EC2QueryPlugin
import software.amazon.smithy.swift.codegen.integration.Plugin
import software.amazon.smithy.swift.codegen.integration.ProtocolGenerator
import software.amazon.smithy.swift.codegen.swiftmodules.SmithyEC2QueryTypes

class EC2QueryCustomizations : AWSHTTPProtocolCustomizations() {
    override val plugins: List<Plugin> = listOf(EC2QueryPlugin(), UnknownAWSHTTPServiceErrorPlugin())

    // Every request carries the service's version.
    override fun renderClientProtocol(
        ctx: ProtocolGenerator.GenerationContext,
        writer: SwiftWriter,
    ): String = writer.format("\$N(version: \$S)", SmithyEC2QueryTypes.HTTPClientProtocol, ctx.service.version)
}
