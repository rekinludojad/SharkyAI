import Foundation

enum SharkyAgentAction: String, Codable, CaseIterable, Sendable {
    case inspectProject
    case explainCode
    case proposeEdit
    case applyEdit
    case runBuild
}

enum SharkyAgentApproval: String, Codable, Sendable {
    case notRequired
    case required
    case approved
    case rejected
}

struct SharkyAgentStep: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var action: SharkyAgentAction
    var title: String
    var detail: String
    var approval: SharkyAgentApproval

    init(
        id: UUID = UUID(),
        action: SharkyAgentAction,
        title: String,
        detail: String,
        approval: SharkyAgentApproval = .notRequired
    ) {
        self.id = id
        self.action = action
        self.title = title
        self.detail = detail
        self.approval = approval
    }
}

/// A proposed change is reviewable before any project file is modified.
struct SharkyFileChange: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var relativePath: String
    var originalContent: String
    var proposedContent: String
    var approval: SharkyAgentApproval

    init(
        id: UUID = UUID(),
        relativePath: String,
        originalContent: String,
        proposedContent: String,
        approval: SharkyAgentApproval = .required
    ) {
        self.id = id
        self.relativePath = relativePath
        self.originalContent = originalContent
        self.proposedContent = proposedContent
        self.approval = approval
    }

    var hasChanges: Bool { originalContent != proposedContent }
}


/// A project-wide proposal. Every change remains pending until explicitly approved.
struct SharkyMultiFilePlan: Identifiable, Sendable {
    let id = UUID()
    let summary: String
    let explanation: String
    let changes: [SharkyFileChange]
}
