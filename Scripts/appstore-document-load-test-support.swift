// Legacy fixture bodies use a scoped synchronous scheduler for document reads.
// Only the generated harness inserts this branch; production always detaches IO.
// Decoder, validation, revision/session guards and installation remain unchanged.
// New background regressions call the ordinary APIs with this flag disabled.
@MainActor private var synchronousDocumentReadsForTests = false
@MainActor extension AppStore {
    func testLoadAndWait(_ url: URL, recordRecent: Bool = true) {
        let previous = synchronousDocumentReadsForTests; synchronousDocumentReadsForTests = true
        defer { synchronousDocumentReadsForTests = previous }
        load(url, recordRecent: recordRecent)
    }
    func testRestoreLastSessionAndWait() {
        let previous = synchronousDocumentReadsForTests; synchronousDocumentReadsForTests = true
        defer { synchronousDocumentReadsForTests = previous }
        restoreLastSessionIfNeeded()
    }
    func testRestoreRecoveryAndWait() {
        let previous = synchronousDocumentReadsForTests; synchronousDocumentReadsForTests = true
        defer { synchronousDocumentReadsForTests = previous }
        restoreRecovery()
    }
}
