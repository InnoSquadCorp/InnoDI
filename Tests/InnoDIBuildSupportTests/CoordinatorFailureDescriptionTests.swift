import Foundation
import InnoDIWorkspaceAnalysis
import Testing

@testable import InnoDIBuildSupport

/// `InnoDI-DAGValidationCoordinator` prints `Error: <text>` and exits 1 when
/// a run stops before validation. The text is the error's description, as the
/// graph CLI prints it, not a raw value such as `unknownOption("--x")`.
@Suite("Coordinator failure description")
struct CoordinatorFailureDescriptionTests {
    private enum UndescribedError: Error {
        case failedToCreateCaptureFile(String)
    }

    @Test("Argument errors print their description")
    func argumentError() throws {
        do {
            _ = try parseValidationCoordinatorArguments(["--bogus"], environment: [:])
            Issue.record("An unknown option must fail")
        } catch {
            #expect(validationCoordinatorFailureDescription(error) == "Unknown option --bogus.")
            #expect("\(error)" == #"unknownOption("--bogus")"#)
        }
    }

    @Test("Workspace and manifest errors print their description")
    func workspaceErrors() throws {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("innodi-coordinator-missing-\(UUID().uuidString)")
        do {
            _ = try loadWorkspaceSourceSnapshot(rootPath: missing.path)
            Issue.record("A missing root must fail")
        } catch {
            let text = validationCoordinatorFailureDescription(error)
            #expect(text.hasPrefix("Workspace root does not exist: '\(missing.path)'"))
            #expect(!text.contains("missingRoot("))
        }

        let ownership = WorkspaceAnalysisManifestError.duplicateSourceOwnership(
            filePath: "/work/Shared.swift",
            firstTarget: WorkspaceTargetID(rawValue: "xcode:Demo:App"),
            secondTarget: WorkspaceTargetID(rawValue: "xcode:Demo:Ext")
        )
        #expect(validationCoordinatorFailureDescription(ownership)
            == "Workspace source '/work/Shared.swift' is owned by both 'xcode:Demo:App' and 'xcode:Demo:Ext'.")
    }

    @Test("Lock and Foundation errors print their description")
    func lockAndFoundationErrors() throws {
        let lock = POSIXLockError(code: ENOENT, path: "/state/lock")
        #expect(validationCoordinatorFailureDescription(lock) == lock.errorDescription)

        let missingFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("innodi-coordinator-missing-\(UUID().uuidString).json")
        do {
            _ = try Data(contentsOf: missingFile)
            Issue.record("Reading a missing file must fail")
        } catch {
            #expect(validationCoordinatorFailureDescription(error) == error.localizedDescription)
            #expect(!validationCoordinatorFailureDescription(error).hasPrefix("Error Domain="))
        }
    }

    @Test("A Swift error without a description keeps its value")
    func undescribedError() {
        let error = UndescribedError.failedToCreateCaptureFile("/tmp/capture")
        #expect(validationCoordinatorFailureDescription(error)
            == #"failedToCreateCaptureFile("/tmp/capture")"#)
    }
}
