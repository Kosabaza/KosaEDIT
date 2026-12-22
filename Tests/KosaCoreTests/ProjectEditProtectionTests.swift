import Foundation
import Testing
@testable import KosaCore

@Suite("Project password verifier") struct ProjectEditProtectionTests {
    @Test func randomSaltProducesDifferentVerifiers() throws {
        let a = try ProjectEditProtection.make(password: "private-fixture-123")
        let b = try ProjectEditProtection.make(password: "private-fixture-123")
        #expect(a.salt != b.salt && a.verifier != b.verifier)
        #expect(try a.verifies(password: "private-fixture-123"))
        #expect(try !a.verifies(password: "private-fixture-124"))
    }
    @Test func roundTripNeverStoresPlaintextAndStillVerifies() throws {
        let value = try ProjectEditProtection.make(password: "sample-fixture-123")
        let data = try JSONEncoder().encode(value)
        #expect(!String(decoding: data, as: UTF8.self).contains("sample-fixture-123"))
        let decoded = try JSONDecoder().decode(ProjectEditProtection.self, from: data)
        #expect(value == decoded && decoded.iterations == 600_000)
        #expect(try decoded.verifies(password: "sample-fixture-123"))
    }
    @Test func independentlyCalculatedUtf8AndEmbeddedNullVectorMatches() throws {
        let fields: [String: Any] = ["version": 1, "iterations": 600_000,
            "salt": Data("0123456789abcdef".utf8).base64EncodedString(),
            "verifier": "QPTNpsCcGsgkyj4+QueOgMeeSMNm4JR3TADGXBmBqNs="]
        let value = try JSONDecoder().decode(ProjectEditProtection.self, from: JSONSerialization.data(withJSONObject: fields))
        #expect(try value.verifies(password: "PBKDF2-test-Łódź\u{0}tail"))
        #expect(try !value.verifies(password: "PBKDF2-test-Łódź"))
    }
    @Test func emptyShortAndOversizedPasswordsAreRejected() throws {
        #expect(throws: ProjectProtectionError.invalidPassword) { try ProjectEditProtection.make(password: "short") }
        #expect(throws: ProjectProtectionError.invalidPassword) { try ProjectEditProtection.make(password: String(repeating: "x", count: 1025)) }
        let value = try ProjectEditProtection.make(password: "sample-long-enough")
        #expect(try !value.verifies(password: ""))
        #expect(try !value.verifies(password: String(repeating: "x", count: 1025)))
    }
    @Test func malformedOrExpensiveRecordsCannotSilentlyDisableProtection() throws {
        let valid: [String: Any] = ["version": 1, "iterations": 600_000,
            "salt": Data(repeating: 0, count: 16).base64EncodedString(), "verifier": Data(repeating: 0, count: 32).base64EncodedString()]
        for (key, value) in [("version", 2 as Any), ("iterations", 2_000_001 as Any), ("iterations", 0 as Any),
            ("salt", Data().base64EncodedString() as Any), ("verifier", Data(repeating: 0, count: 31).base64EncodedString() as Any)] {
            var corrupt = valid; corrupt[key] = value
            #expect(throws: (any Error).self) { try JSONDecoder().decode(ProjectEditProtection.self, from: JSONSerialization.data(withJSONObject: corrupt)) }
        }
    }
    @Test func legacyProjectWithoutProtectionRemainsUnprotected() throws {
        var fields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ShowProject.demo())) as! [String: Any]
        fields.removeValue(forKey: "editProtection")
        let project = try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: fields))
        #expect(project.editProtection == nil)
    }
    @Test func protectedProjectRoundTripsItsCredential() throws {
        var project = ShowProject.demo()
        project.editProtection = try .make(password: "project-fixture-123")
        let decoded = try JSONDecoder().decode(ShowProject.self, from: JSONEncoder().encode(project))
        #expect(project == decoded)
    }
}
