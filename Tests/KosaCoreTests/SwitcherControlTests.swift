import Foundation
import Testing
@testable import KosaCore

@Suite struct SwitcherControlTests {
    @Test func legacySettingsUseExplicitConservativeDefaults() throws {
        let value = try JSONDecoder().decode(AutomationSettings.self, from: Data("{}".utf8))
        #expect(value.controlPermissions.permits(.init()))
        #expect(value.controlPermissions.permits(.init(kind: .preview)))
        #expect(!value.controlPermissions.permits(.init(kind: .program, index: 1)))
        #expect(!value.controlPermissions.permits(.init(kind: .aux)))
        #expect(!value.controlPermissions.allowMacros)
        #expect(value.rehearsalRoutes == [.init()])
    }
    @Test func programAutoRequiresPreviewOwnership() {
        let permissions = SwitcherControlPermissions(managedRoutes: [.init()])
        #expect(permissions.permits(.source(inputID: 2, route: .init(), transition: .cut, frames: 0)))
        #expect(!permissions.permits(.source(inputID: 2, route: .init(), transition: .mix, frames: 20)))
        #expect(!permissions.permits(.macro(index: 0)))
    }
    @Test func recordingRoutesAreIndependentAndPersist() throws {
        var project = ShowProject.demo()
        project.settings.controlPermissions = .init(managedRoutes: [], allowMacros: false)
        project.settings.rehearsalRoutes = [.init(kind: .preview, index: 2), .init(kind: .aux, index: 3)]
        let restored = try JSONDecoder().decode(ShowProject.self, from: JSONEncoder().encode(project))
        #expect(restored == project)
        #expect(restored.settings.controlPermissions.managedRoutes.isEmpty)
        #expect(restored.settings.rehearsalRoutes.count == 2)
    }
    @Test func snapshotsExposeEveryActualOutputAndCheckBounds() {
        let snapshot = ATEMSnapshot(model: "Test", inputs: [], program: [1, 2], preview: [3, 4], aux: [5, 6, 7])
        #expect(snapshot.outputRoutes.count == 7)
        #expect(snapshot.input(on: .init(kind: .aux, index: 2)) == 7)
        #expect(snapshot.input(on: .init(kind: .program, index: -1)) == nil)
        #expect(snapshot.input(on: .init(kind: .preview, index: 3)) == nil)
    }
}
