import EditRunKit

/// One pinned catalog shared by SDK installation and Appwright's compiler/build paths.
enum AppCatalog {
    static let shared = SDKCatalog.Catalog.bundled
}
