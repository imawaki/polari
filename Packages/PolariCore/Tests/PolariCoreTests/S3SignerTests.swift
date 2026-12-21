import XCTest
@testable import PolariCore

final class S3SignerTests: XCTestCase {
    func testPathStyleCanonicalURIAndAuthorizationHeader() {
        let config = S3Configuration(
            endpoint: URL(string: "https://s3.example.test")!,
            region: "ap-northeast-1",
            bucket: "meters",
            accessKey: "AKID",
            secretKey: "SECRET",
            pathStyle: true
        )
        let headers = S3Signer.signedHeaders(
            method: "PUT",
            configuration: config,
            key: "polari/catalog/phone/index.json",
            payload: Data("{}".utf8),
            contentType: "application/json",
            now: Date(timeIntervalSince1970: 0)
        )
        XCTAssertEqual(S3Signer.canonicalURI(bucket: "meters", key: "polari/a.json", pathStyle: true), "/meters/polari/a.json")
        XCTAssertTrue(headers["authorization"]?.contains("Credential=AKID/19700101/ap-northeast-1/s3/aws4_request") == true)
        XCTAssertEqual(headers["x-amz-date"], "19700101T000000Z")
    }

    func testListKeyParsing() {
        let xml = """
        <ListBucketResult>
          <Contents><Key>polari/catalog/a.json</Key></Contents>
          <Contents><Key>polari/catalog/b.json</Key></Contents>
        </ListBucketResult>
        """
        XCTAssertEqual(S3Client.parseListKeys(Data(xml.utf8)), ["polari/catalog/a.json", "polari/catalog/b.json"])
    }
}
