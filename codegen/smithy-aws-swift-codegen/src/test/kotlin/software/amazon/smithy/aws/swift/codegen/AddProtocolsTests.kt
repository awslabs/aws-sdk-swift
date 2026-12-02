/*
 * Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
 * SPDX-License-Identifier: Apache-2.0.
 */

package software.amazon.smithy.aws.swift.codegen

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import software.amazon.smithy.aws.swift.codegen.swiftmodules.AWSClientRuntimeTypes

class AddProtocolsTests {
    @Test
    fun `every AWS protocol generator uses the AWS clock skew error classifier`() {
        val generators = AddProtocols().protocolGenerators
        assertTrue(generators.size >= 7, "expected every AWS protocol to be registered")

        generators.forEach { generator ->
            assertEquals(
                AWSClientRuntimeTypes.Core.AWSClockSkewErrorClassifier,
                generator.clockSkewErrorClassifierSymbol,
                "${generator::class.simpleName} must classify clock skew errors with the AWS classifier",
            )
        }
    }
}
