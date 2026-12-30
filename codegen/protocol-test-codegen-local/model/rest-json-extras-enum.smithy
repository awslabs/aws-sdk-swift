$version: "2.0"

namespace aws.protocoltests.restjson

// The same as StringEnum in smithy-aws-protocol-tests, which this project doesn't depend on.
// It's in its own file because rest-json-extras.smithy is IDL 1.0, which has no enum shapes.
enum StringEnum {
    V = "enumvalue"
}
