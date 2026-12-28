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

enum SharkyFileChangeOperation: String, Codable, Hashable, Sendable {
    case replace
    case create
}

/// A proposed change is reviewable before any project file is modified.
struct SharkyFileChange: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var relativePath: String
    var originalContent: String
    var proposedContent: String
    var operation: SharkyFileChangeOperation
    var expectedManifestFileOrder: [String]?
    var approval: SharkyAgentApproval

    init(
        id: UUID = UUID(),
        relativePath: String,
        originalContent: String,
        proposedContent: String,
        operation: SharkyFileChangeOperation = .replace,
        expectedManifestFileOrder: [String]? = nil,
        approval: SharkyAgentApproval = .required
    ) {
        self.id = id
        self.relativePath = relativePath
        self.originalContent = originalContent
        self.proposedContent = proposedContent
        self.operation = operation
        self.expectedManifestFileOrder = expectedManifestFileOrder
        self.approval = approval
    }

    private enum CodingKeys: String, CodingKey {
        case id, relativePath, originalContent, proposedContent, operation, expectedManifestFileOrder, approval
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decode(UUID.self, forKey: .id),
            relativePath: try values.decode(String.self, forKey: .relativePath),
            originalContent: try values.decode(String.self, forKey: .originalContent),
            proposedContent: try values.decode(String.self, forKey: .proposedContent),
            operation: try values.decodeIfPresent(SharkyFileChangeOperation.self, forKey: .operation) ?? .replace,
            expectedManifestFileOrder: try values.decodeIfPresent([String].self, forKey: .expectedManifestFileOrder),
            approval: try values.decode(SharkyAgentApproval.self, forKey: .approval)
        )
    }

    var hasChanges: Bool {
        switch operation {
        case .replace: originalContent != proposedContent
        case .create: true
        }
    }
}


/// A project-wide proposal. Every change remains pending until explicitly approved.
struct SharkyMultiFilePlan: Identifiable, Sendable {
    let id = UUID()
    let summary: String
    let explanation: String
    let changes: [SharkyFileChange]
}
