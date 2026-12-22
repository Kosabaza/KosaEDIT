import Foundation
import Darwin

private struct TrustedToolFailure: Error, CustomStringConvertible {
    var description: String
}
private func requireTrustedTool(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw TrustedToolFailure(description: message) }
}

@main private enum TrustedMediaToolsRegression {
    static func main() throws {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier,
              namespace.hasPrefix("pl.kosa.KosaEdit.tests.TrustedMediaTools.") else { exit(1) }
        if CommandLine.arguments.count > 2, CommandLine.arguments[1] == "--restart-check" {
            let unknown = CommandLine.arguments[2]
            MediaToolLocator.initializeTrustedPaths()
            try requireTrustedTool(MediaToolLocator.projectSelection().ffprobePath == unknown, "Restart lost the inert project hint")
            try requireTrustedTool(UserDefaults.standard.string(forKey: "mediaTools.ffprobe") == nil,
                                   "Restart promoted a project hint to runnable configuration")
            try requireTrustedTool(MediaToolLocator.url("ffprobe")?.path != unknown,
                                   "Restart made an unknown project tool executable")
            let ledger = UserDefaults.standard.dictionary(forKey: "mediaTools.trustedPaths.v1") as? [String: [String]] ?? [:]
            try requireTrustedTool(!(ledger["ffprobe"] ?? []).contains(unknown), "Restart trusted an imported project hint")
            print("PASS fresh process keeps an unknown project tool untrusted")
            return
        }
        UserDefaults.standard.removePersistentDomain(forName: namespace)
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KosaTrustedTools-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        var checked = 0, failed = 0
        func test(_ title: String, _ operation: () throws -> Void) {
            checked += 1
            do { try operation(); print("PASS " + title) }
            catch { failed += 1; print("FAIL \(title): \(error)") }
        }
        func fixture(_ folder: String, tool: String) throws -> URL {
            let folderURL = directory.appendingPathComponent(folder)
            try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
            let result = folderURL.appendingPathComponent(tool)
            // Inert executable: no hardware, sound, environment reads or other processes.
            try Data("#!/bin/sh\nexit 0\n".utf8).write(to: result)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: result.path)
            return result
        }
        let a = try fixture("A", tool: "ffmpeg"), ap = try fixture("A", tool: "ffprobe")
        let b = try fixture("B", tool: "ffmpeg"), bp = try fixture("B", tool: "ffprobe")
        let withoutProbe = try fixture("no-probe", tool: "ffmpeg")
        let unknown = try fixture("unknown", tool: "ffprobe")
        let unknownMarker = directory.appendingPathComponent("unknown-was-executed")
        // No shell is used to invoke this file; the literal marker path contains
        // only a generated UUID and is checked to remain absent throughout.
        try Data("#!/bin/sh\ntouch '\(unknownMarker.path)'\nexit 0\n".utf8).write(to: unknown)
        test("existing locally configured FFmpeg and ffprobe are migrated once") {
            UserDefaults.standard.set(a.path, forKey: "mediaTools.ffmpeg")
            UserDefaults.standard.set(ap.path, forKey: "mediaTools.ffprobe")
            MediaToolLocator.initializeTrustedPaths()
            try requireTrustedTool(MediaToolLocator.url("ffmpeg") == a && MediaToolLocator.url("ffprobe") == ap, "Legacy local choices were lost")
            try requireTrustedTool(MediaToolLocator.projectSelection() == .init(ffmpegPath: a.path, ffprobePath: ap.path), "Legacy choices were not captured for project saving")
        }
        test("explicit local selection registers canonical tool paths") {
            MediaToolLocator.configure(ffmpeg: b)
            try requireTrustedTool(MediaToolLocator.projectSelection() == .init(ffmpegPath: b.path, ffprobePath: bp.path), "New local selection was not recorded")
            try requireTrustedTool(MediaToolLocator.url("ffmpeg") == b && MediaToolLocator.url("ffprobe") == bp, "Configured tools were not selected")
        }
        test("project A can restore its earlier trusted local tool choices") {
            MediaToolLocator.restoreProjectSelection(ffmpegPath: a.path, ffprobePath: ap.path)
            try requireTrustedTool(MediaToolLocator.url("ffmpeg") == a && MediaToolLocator.url("ffprobe") == ap, "Project A inherited B tools")
        }
        test("project B independently restores its own trusted tool choices") {
            MediaToolLocator.restoreProjectSelection(ffmpegPath: b.path, ffprobePath: bp.path)
            try requireTrustedTool(MediaToolLocator.url("ffmpeg") == b && MediaToolLocator.url("ffprobe") == bp, "Project B inherited A tools")
        }
        test("only an accepted inert local fixture can be invoked by the locator") {
            guard let tool = MediaToolLocator.url("ffmpeg") else { throw TrustedToolFailure(description: "Missing accepted fixture") }
            try requireTrustedTool(tool == b, "Execution fixture was not the known local test executable")
            let result = try MediaProcess.run(executable: tool, arguments: [])
            try requireTrustedTool(result.status == 0 && result.stdout.isEmpty && result.stderr.isEmpty, "Inert fixture failed")
        }
        let ledger = UserDefaults.standard.dictionary(forKey: "mediaTools.trustedPaths.v1") ?? [:]
        test("an unknown executable from a project is preserved only as an inert hint") {
            MediaToolLocator.restoreProjectSelection(ffmpegPath: unknown.path, ffprobePath: unknown.path)
            try requireTrustedTool(MediaToolLocator.projectSelection() == .init(ffmpegPath: unknown.path, ffprobePath: unknown.path), "Portable project hints were lost")
            try requireTrustedTool(UserDefaults.standard.string(forKey: "mediaTools.ffmpeg") == nil && UserDefaults.standard.string(forKey: "mediaTools.ffprobe") == nil, "Unknown executable entered runnable keys")
            try requireTrustedTool(MediaToolLocator.url("ffmpeg")?.path != unknown.path && MediaToolLocator.url("ffprobe")?.path != unknown.path, "Unknown executable was returned for execution")
            try requireTrustedTool(NSDictionary(dictionary: UserDefaults.standard.dictionary(forKey: "mediaTools.trustedPaths.v1") ?? [:]).isEqual(to: ledger), "Project restore registered trust")
            try requireTrustedTool(!FileManager.default.fileExists(atPath: unknownMarker.path), "Unknown executable was run")
        }
        test("another initialization cannot migrate an untrusted project hint") {
            MediaToolLocator.initializeTrustedPaths()
            try requireTrustedTool(UserDefaults.standard.string(forKey: "mediaTools.ffprobe") == nil && MediaToolLocator.url("ffprobe")?.path != unknown.path, "Repeated initialization promoted a project tool")
        }
        test("a fresh process does not trust the saved project hint") {
            UserDefaults.standard.synchronize()
            let result = try MediaProcess.run(executable: Bundle.main.executableURL!, arguments: ["--restart-check", unknown.path])
            try requireTrustedTool(result.status == 0, "Fresh-process trust check failed: \(String(data: result.stderr, encoding: .utf8) ?? "")")
            try requireTrustedTool(!FileManager.default.fileExists(atPath: unknownMarker.path), "Restart executed the unknown tool")
        }
        test("trust is bound to the ffmpeg or ffprobe role") {
            MediaToolLocator.restoreProjectSelection(ffmpegPath: ap.path, ffprobePath: a.path)
            try requireTrustedTool(UserDefaults.standard.string(forKey: "mediaTools.ffmpeg") == nil && UserDefaults.standard.string(forKey: "mediaTools.ffprobe") == nil, "Trusted tool was accepted for a different executable role")
        }
        test("clearing selected tools removes project hints and chooses normal fallback") {
            MediaToolLocator.restoreProjectSelection(ffmpegPath: nil, ffprobePath: nil)
            try requireTrustedTool(MediaToolLocator.projectSelection() == .init(ffmpegPath: nil, ffprobePath: nil), "Cleared selection retained project hints")
            try requireTrustedTool(UserDefaults.standard.string(forKey: "mediaTools.ffmpeg") == nil && UserDefaults.standard.string(forKey: "mediaTools.ffprobe") == nil, "Cleared selection retained configured executable")
            let fallback = MediaToolLocator.url("ffmpeg")
            try requireTrustedTool(fallback != a && fallback != b && fallback != unknown, "Fallback retained a project's private choice")
        }
        test("selecting FFmpeg without a sibling probe clears the previous configured probe") {
            MediaToolLocator.configure(ffmpeg: b)
            MediaToolLocator.configure(ffmpeg: withoutProbe)
            try requireTrustedTool(MediaToolLocator.url("ffmpeg") == withoutProbe && MediaToolLocator.projectSelection().ffprobePath == nil, "FFmpeg choice or cleared probe was lost")
            try requireTrustedTool(UserDefaults.standard.string(forKey: "mediaTools.ffprobe") == nil && MediaToolLocator.url("ffprobe") != bp, "Previous project probe leaked into the new selection")
        }
        test("symlinks to a trusted canonical file resolve without creating another trust entry") {
            let alias = directory.appendingPathComponent("trusted-alias")
            try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: a)
            MediaToolLocator.restoreProjectSelection(ffmpegPath: alias.path, ffprobePath: nil)
            try requireTrustedTool(MediaToolLocator.url("ffmpeg") == a && MediaToolLocator.projectSelection().ffmpegPath == alias.path, "Canonical trust or portable hint resolution failed")
        }
        test("a retargeted symlink cannot make an unknown executable trusted") {
            let alias = directory.appendingPathComponent("trusted-alias")
            try FileManager.default.removeItem(at: alias)
            try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: unknown)
            MediaToolLocator.restoreProjectSelection(ffmpegPath: alias.path, ffprobePath: nil)
            try requireTrustedTool(UserDefaults.standard.string(forKey: "mediaTools.ffmpeg") == nil && MediaToolLocator.url("ffmpeg")?.path != unknown.path, "Retargeted symlink bypassed canonical trust")
            try requireTrustedTool(!FileManager.default.fileExists(atPath: unknownMarker.path), "Retargeted symlink was executed")
        }
        test("relative malformed and unavailable project paths stay inert") {
            for path in ["ffmpeg", "/missing/fixture/ffmpeg", "/fixture\0/ffmpeg", directory.path] {
                MediaToolLocator.restoreProjectSelection(ffmpegPath: path, ffprobePath: nil)
                try requireTrustedTool(UserDefaults.standard.string(forKey: "mediaTools.ffmpeg") == nil, "Invalid project path became executable")
            }
        }
        print("Trusted media tools regressions: \(checked) checks, \(failed) failures")
        if failed > 0 { exit(1) }
    }
}
