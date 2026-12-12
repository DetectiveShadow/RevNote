import SwiftUI
import SwiftData
import PhotosUI
import VisionKit
import UniformTypeIdentifiers
import QuickLook

/// An attachment being edited in a form: either an existing stored one or new data.
struct DraftAttachment: Identifiable {
    let id = UUID()
    var existing: Attachment?
    var filename: String
    var contentType: String
    var data: Data

    init(existing: Attachment) {
        self.existing = existing
        filename = existing.filename
        contentType = existing.contentType
        data = existing.data ?? Data()
    }
    init(filename: String, contentType: String, data: Data) {
        self.filename = filename
        self.contentType = contentType
        self.data = data
    }
    var image: UIImage? { contentType.hasPrefix("image") ? UIImage(data: data) : nil }

    /// Applies the drafts to a model's attachment list: deletes removed ones, inserts new ones.
    static func sync(_ drafts: [DraftAttachment], current: [Attachment], context: ModelContext,
                     attach: (Attachment) -> Void) {
        let keep = Set(drafts.compactMap { $0.existing?.persistentModelID })
        for a in current where !keep.contains(a.persistentModelID) { context.delete(a) }
        for d in drafts where d.existing == nil {
            let a = Attachment(filename: d.filename, contentType: d.contentType, data: d.data)
            context.insert(a)
            attach(a)
        }
    }
}

/// Presentation state for attachment sources. Presentations live on the Form
/// (via `.attachmentPickers`), because presenting from inside a Form row is unreliable.
@Observable
final class AttachmentPicker {
    var showCamera = false
    var showPhotos = false
    var showScanner = false
    var showFiles = false
    var previewURL: URL?

    /// Opens the best capture source for a paper receipt: document scanner, then camera, then photo library.
    func startCapture() {
        if VNDocumentCameraViewController.isSupported { showScanner = true }
        else if UIImagePickerController.isSourceTypeAvailable(.camera) { showCamera = true }
        else { showPhotos = true }
    }
}

struct AttachmentsSection: View {
    @Binding var drafts: [DraftAttachment]
    let picker: AttachmentPicker
    var title = "Receipts & Photos"

    var body: some View {
        Section(title) {
            if !drafts.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(drafts) { d in
                            AttachmentThumb(draft: d)
                                .onTapGesture { picker.previewURL = Self.writeTemp(d) }
                                .overlay(alignment: .topTrailing) {
                                    Button { drafts.removeAll { $0.id == d.id } } label: {
                                        Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, .black.opacity(0.6))
                                    }
                                    .buttonStyle(.plain)
                                    .padding(3)
                                    .accessibilityLabel("Remove attachment")
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            Menu {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { picker.showCamera = true } label: { Label("Take Photo", systemImage: "camera") }
                }
                if VNDocumentCameraViewController.isSupported {
                    Button { picker.showScanner = true } label: { Label("Scan Document", systemImage: "doc.viewfinder") }
                }
                Button { picker.showPhotos = true } label: { Label("Photo Library", systemImage: "photo.on.rectangle") }
                Button { picker.showFiles = true } label: { Label("Files (PDF or Image)", systemImage: "folder") }
            } label: {
                Label("Add Receipt or Photo", systemImage: "paperclip")
            }
        }
    }

    static func writeTemp(_ d: DraftAttachment) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(d.filename.isEmpty ? "attachment" : d.filename)
        try? d.data.write(to: url)
        return url
    }
}

struct AttachmentThumb: View {
    let draft: DraftAttachment
    var body: some View {
        Group {
            if let img = draft.image {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                ZStack {
                    Color.secondary.opacity(0.15)
                    VStack {
                        Image(systemName: "doc.richtext").font(.title)
                        Text("PDF").font(.caption2)
                    }
                }
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// Read-only gallery for detail screens.
struct AttachmentGallery: View {
    let attachments: [Attachment]
    @State private var previewURL: URL?
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(attachments) { a in
                    AttachmentThumb(draft: DraftAttachment(existing: a))
                        .onTapGesture { previewURL = AttachmentsSection.writeTemp(DraftAttachment(existing: a)) }
                }
            }
        }
        .quickLookPreview($previewURL)
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onImage(img) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

struct DocumentScanner: UIViewControllerRepresentable {
    var onScan: ([UIImage]) -> Void
    @Environment(\.dismiss) private var dismiss
    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController()
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: VNDocumentCameraViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: DocumentScanner
        init(_ p: DocumentScanner) { parent = p }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            parent.onScan((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
            parent.dismiss()
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { parent.dismiss() }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { parent.dismiss() }
    }
}

/// Banner offering to apply OCR results to a form.
struct OCRSuggestion: View {
    let result: ReceiptOCR.Result
    let currency: String
    let apply: () -> Void
    let dismiss: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Found on Receipt", systemImage: "text.viewfinder").font(.subheadline.bold())
            if let t = result.total { Text("Total: \(Fmt.money(t, currency))").font(.footnote) }
            if let d = result.date { Text("Date: \(Fmt.date(d))").font(.footnote) }
            if let v = result.vendor { Text("Vendor: \(v)").font(.footnote) }
            HStack {
                Button("Use These", action: apply).buttonStyle(.borderedProminent)
                Button("Ignore", action: dismiss).buttonStyle(.bordered)
            }
            .controlSize(.small)
        }
    }
}

struct AttachmentPickersModifier: ViewModifier {
    @Bindable var picker: AttachmentPicker
    @Binding var drafts: [DraftAttachment]
    var onNewImage: ((UIImage) -> Void)?
    @State private var photoItems: [PhotosPickerItem] = []

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $picker.showPhotos, selection: $photoItems, matching: .images)
            .onChange(of: photoItems) { _, items in
                guard !items.isEmpty else { return }
                Task {
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                            add(image: img)
                        }
                    }
                    photoItems = []
                }
            }
            .fullScreenCover(isPresented: $picker.showCamera) {
                CameraPicker { img in add(image: img) }.ignoresSafeArea()
            }
            .fullScreenCover(isPresented: $picker.showScanner) {
                DocumentScanner { images in images.forEach { add(image: $0) } }.ignoresSafeArea()
            }
            .fileImporter(isPresented: $picker.showFiles, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result else { return }
                for url in urls {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    guard let data = try? Data(contentsOf: url) else { continue }
                    if UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true {
                        drafts.append(DraftAttachment(filename: url.lastPathComponent, contentType: "application/pdf", data: data))
                    } else if let img = UIImage(data: data) {
                        add(image: img)
                    }
                }
            }
            .quickLookPreview($picker.previewURL)
    }

    private func add(image: UIImage) {
        guard let data = image.jpegForStorage() else { return }
        let name = "Receipt-\(Date.now.formatted(.iso8601.year().month().day()))-\(drafts.count + 1).jpg"
        drafts.append(DraftAttachment(filename: name, contentType: "image/jpeg", data: data))
        onNewImage?(image)
    }
}

extension View {
    func attachmentPickers(_ picker: AttachmentPicker, drafts: Binding<[DraftAttachment]>,
                           onNewImage: ((UIImage) -> Void)? = nil) -> some View {
        modifier(AttachmentPickersModifier(picker: picker, drafts: drafts, onNewImage: onNewImage))
    }
}
