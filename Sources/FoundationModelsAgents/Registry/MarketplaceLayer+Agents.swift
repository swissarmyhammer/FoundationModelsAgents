import Foundation
import FoundationModelsExtras
import Marketplace

extension MarketplaceLayer {
    /// The layer that holds the agents of this marketplace and their
    /// partials. Its root is ``MarketplaceLayer/marketplaceRoot``.
    ///
    /// The root is the same folder as the root of ``MarketplaceLayer/layer``,
    /// but not for a local folder with no `path`: there the skills are in
    /// `<folder>/skills`, and the agents are in `<folder>/agents`.
    ///
    /// The scan, the render and the watcher use this one layer. The render
    /// finds the document of an agent only in the layer that the scan read.
    var agentsLayer: DotfolderStack.Layer {
        DotfolderStack.Layer(source: layer.source, root: marketplaceRoot)
    }

    /// The folders to watch for the agents of this marketplace: the agents
    /// folder and the partials folder. A folder can be absent.
    ///
    /// The root itself is not in the list. It can be a git work tree, and a
    /// watcher follows each folder under its roots, also `.git`.
    var agentsWatchedRoots: [URL] {
        [Self.agentsDirectoryName, MarketplaceLayout.defaultPartialsDirectoryName].map { name in
            marketplaceRoot.appendingPathComponent(name, isDirectory: true)
        }
    }
}
