import SwiftUI
import UniformTypeIdentifiers
import DeckKit

public struct FileChips: View {
	@Binding var files: [SharedFile]

	public init(files: Binding<[SharedFile]>) { _files = files }

	public var body: some View {
		ForEach(files) { file in
			HStack {
				VStack(alignment: .leading) {
					Text(file.name).lineLimit(1).truncationMode(.middle)
					Text(ByteCountFormatter.string(fromByteCount: Int64(file.byteCount), countStyle: .file))
						.foregroundStyle(.secondary)
				}
				Button {
					files.removeAll { $0.id == file.id }
				} label: {
					Image(systemName: "xmark.circle.fill")
				}
				.buttonStyle(.plain)
				.accessibilityLabel("Remove \(file.name)")
			}
			.font(.caption)
			.frame(maxWidth: 200)
			.padding(8)
			.background(.quaternary, in: RoundedRectangle(cornerRadius: DeckStyle.Radius.control))
		}
	}
}

public enum ComposerFile: Sendable {
	case file(SharedFile)
	case image(DeckImage)
	case failure(String)

	public static let remoteReason = "Remote sessions can’t access files on the deck host."

	public static func read(_ url: URL, remote: Bool, count: Int, suggestedName: String? = nil) -> Self {
		let scoped = url.startAccessingSecurityScopedResource()
		defer { if scoped { url.stopAccessingSecurityScopedResource() } }
		let name = suggestedName ?? url.lastPathComponent
		do {
			let info = try url.resourceValues(forKeys: [.contentTypeKey, .fileSizeKey])
			if info.contentType?.conforms(to: .image) == true {
				guard let image = ImagePaste.image(from: try Data(contentsOf: url)) else {
					return .failure("Couldn’t attach \(name)")
				}
				return .image(image)
			}
			if remote { return .failure(remoteReason) }
			if let reason = ShareLimits.rejection(name: name, bytes: info.fileSize ?? 0, existingCount: count) {
				return .failure(reason)
			}
			return .file(SharedFile(name: name, data: try Data(contentsOf: url)))
		} catch {
			return .failure("Couldn’t attach \(name). \(error.localizedDescription)")
		}
	}

	public static func isFile(_ provider: NSItemProvider) -> Bool {
		if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) { return true }
		guard let type = provider.registeredTypeIdentifiers.compactMap({ UTType($0) }).first(where: { $0.conforms(to: .data) }),
			!type.conforms(to: .url), !type.conforms(to: .image) else { return false }
		if type.conforms(to: .text) {
			return provider.suggestedName?.contains(".") == true
		}
		return type == .pdf || provider.suggestedName != nil || type == .data || type.preferredFilenameExtension != nil
	}

	public static func load(_ provider: NSItemProvider, remote: Bool, count: Int) async -> Self {
		if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
			let url: URL? = await withCheckedContinuation { continuation in
				_ = provider.loadObject(ofClass: URL.self) { url, _ in continuation.resume(returning: url) }
			}
			if let url, url.isFileURL { return read(url, remote: remote, count: count) }
		}
		let name = provider.suggestedName
		guard let type = provider.registeredContentTypes.first(where: { $0.conforms(to: .data) && !$0.conforms(to: .url) })
		else { return .failure("Couldn’t attach \(name ?? "file")") }
		let filename = name ?? "attachment." + (type.preferredFilenameExtension ?? "bin")
		return await withCheckedContinuation { continuation in
			// The temporary file disappears when this callback returns.
			provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
				guard let url else { return continuation.resume(returning: .failure("Couldn’t attach \(name ?? "file")")) }
				continuation.resume(returning: read(url, remote: remote, count: count, suggestedName: filename))
			}
		}
	}
}

#if os(macOS)
import AppKit

extension ComposerFile {
	public static func pasteItems(_ items: [NSPasteboardItem]) -> [NSItemProvider] {
		items.compactMap { item in
			if let string = item.string(forType: .fileURL), let url = URL(string: string), url.isFileURL {
				return NSItemProvider(object: url as NSURL)
			}
			guard item.availableType(from: [.rtf, .rtfd]) == nil else { return nil }
			for type in item.types {
				guard let content = UTType(type.rawValue), content.conforms(to: .data),
					!content.conforms(to: .text), !content.conforms(to: .url),
					content.conforms(to: .image) || (item.string(forType: .string) == nil && content.preferredFilenameExtension != nil),
					let data = item.data(forType: type) else { continue }
				return NSItemProvider(item: data as NSData, typeIdentifier: type.rawValue)
			}
			return nil
		}
	}
}
#endif
