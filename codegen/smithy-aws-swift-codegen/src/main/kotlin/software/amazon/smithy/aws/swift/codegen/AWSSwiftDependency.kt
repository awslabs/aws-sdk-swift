/*
 * Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
 * SPDX-License-Identifier: Apache-2.0.
 */
package software.amazon.smithy.aws.swift.codegen
import software.amazon.smithy.swift.codegen.SwiftDependency

class AWSSwiftDependency {
    companion object {
        val AWS_SDK_CHECKSUMS = awsRuntimeDependency("AWSSDKChecksums")
        val AWS_SDK_IDENTITY_API = awsRuntimeDependency("AWSSDKIdentityAPI")
        val AWS_SDK_IDENTITY = awsRuntimeDependency("AWSSDKIdentity")
        val AWS_SDK_HTTP_AUTH = awsRuntimeDependency("AWSSDKHTTPAuth")
        val AWS_SDK_EVENT_STREAMS_AUTH = awsRuntimeDependency("AWSSDKEventStreamsAuth")
        val AWS_CLIENT_RUNTIME = awsRuntimeDependency("AWSClientRuntime")

        /**
         * A dependency on an AWS runtime package, distributed via Swift Package Registry in the
         * `aws-sdk-swift` scope (i.e. package ID `aws-sdk-swift.<name>`).
         *
         * The version here is a placeholder; codegen's `dependencyVersions` setting supplies the
         * actual version for the `aws-sdk-swift` scope.
         */
        private fun awsRuntimeDependency(name: String): SwiftDependency =
            SwiftDependency(
                name,
                "main",
                "0.0.1",
                "aws-sdk-swift",
                "../../../aws-sdk-swift",
                name,
                SwiftDependency.DistributionMethod.SPR,
            )
    }
}
