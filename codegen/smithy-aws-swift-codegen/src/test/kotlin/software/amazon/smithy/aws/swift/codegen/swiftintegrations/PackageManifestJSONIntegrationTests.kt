/*
 * Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
 * SPDX-License-Identifier: Apache-2.0.
 */

package software.amazon.smithy.aws.swift.codegen.swiftintegrations

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import software.amazon.smithy.aws.swift.codegen.AWSSwiftDependency
import software.amazon.smithy.aws.swift.codegen.newTestContext
import software.amazon.smithy.aws.swift.codegen.protocols.restjson.AWSRestJson1ProtocolGenerator
import software.amazon.smithy.aws.swift.codegen.toSmithyModel
import software.amazon.smithy.swift.codegen.SwiftDependency
import software.amazon.smithy.swift.codegen.core.GenerationContext
import kotlin.jvm.optionals.getOrNull

class PackageManifestJSONIntegrationTests {
    private val model =
        """
        namespace com.test

        use aws.api#service

        @service(sdkId: "Example")
        service Example {
            version: "1.0.0"
        }
        """.toSmithyModel()

    @Test
    fun `it lists AWS runtime dependencies distributed via registry`() {
        val contents =
            dependenciesJSON(
                AWSSwiftDependency.AWS_CLIENT_RUNTIME,
                AWSSwiftDependency.AWS_SDK_IDENTITY,
                SwiftDependency.CLIENT_RUNTIME,
            )
        val expected = """{
  "modelPath": "codegen/sdk-codegen/aws-models/example.json",
  "dependencies": [
    "AWSClientRuntime",
    "AWSSDKIdentity",
    "ClientRuntime"
  ]
}
"""
        assertEquals(expected, contents)
    }

    @Test
    fun `it writes the same dependencies whether or not they are distributed via registry`() {
        val registryContents =
            dependenciesJSON(
                AWSSwiftDependency.AWS_CLIENT_RUNTIME,
                AWSSwiftDependency.AWS_SDK_IDENTITY,
                SwiftDependency.CLIENT_RUNTIME,
            )
        val gitContents =
            dependenciesJSON(
                gitDependency("AWSClientRuntime"),
                gitDependency("AWSSDKIdentity"),
                SwiftDependency.CLIENT_RUNTIME,
            )
        assertEquals(gitContents, registryContents)
    }

    // The same AWS runtime dependency, but distributed via Git instead of registry.
    private fun gitDependency(name: String): SwiftDependency =
        SwiftDependency(name, "main", "0.0.1", "aws-sdk-swift", "../../../aws-sdk-swift", name)

    private fun dependenciesJSON(vararg dependencies: SwiftDependency): String {
        val context = model.newTestContext("com.test#Example", AWSRestJson1ProtocolGenerator())
        val codegenContext =
            GenerationContext(
                context.ctx.model,
                context.ctx.symbolProvider,
                context.ctx.settings,
                context.manifest,
                AWSRestJson1ProtocolGenerator(),
            )
        context.ctx.delegator.useFileWriter("xyz.swift") { writer ->
            dependencies.forEach { writer.addDependency(it) }
        }
        PackageManifestJSONIntegration().writeAdditionalFiles(codegenContext, context.ctx, context.ctx.delegator)
        context.ctx.delegator.flushWriters()
        val path = context.manifest.files.first { it.toString().endsWith("Dependencies.json") }
        return context.manifest.getFileString(path).getOrNull()!!
    }
}
