import Photos
import SwiftUI
import UIKit

private struct AssetImage: View {
    let asset: PHAsset
    let side: CGFloat
    let mode: PHImageContentMode
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.white.opacity(0.08)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: mode == .aspectFill ? .fill : .fit)
            }
        }
        .task(id: asset.localIdentifier) {
            image = nil
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestImage(for: asset,
                                                  targetSize: CGSize(width: side, height: side),
                                                  contentMode: mode,
                                                  options: options) { result, _ in
                guard let result else { return }
                DispatchQueue.main.async { image = result }
            }
        }
    }
}

struct PhotosAppView: View {
    @State private var assets: [PHAsset] = []
    @State private var selected: Int?
    @State private var isDenied = false

    private let columns = [GridItem(.adaptive(minimum: 84), spacing: 4)]

    var body: some View {
        Group {
            if isDenied {
                ContentUnavailableView("No photo access", systemImage: "photo",
                                       description: Text("Allow access in Settings."))
            } else if let selected, assets.indices.contains(selected) {
                viewer(selected)
            } else if assets.isEmpty {
                ContentUnavailableView("No photos", systemImage: "photo")
            } else {
                grid
            }
        }
        .padding(8)
        .task { await load() }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(assets.enumerated()), id: \.element.localIdentifier) { index, asset in
                    Color.clear
                        .aspectRatio(1, contentMode: .fit)
                        .overlay { AssetImage(asset: asset, side: 250, mode: .aspectFill) }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                        .onTapGesture { selected = index }
                        .handTap { selected = index }
                }
            }
        }
        .handClipping()
    }

    private func viewer(_ index: Int) -> some View {
        VStack(spacing: 8) {
            AssetImage(asset: assets[index], side: 1600, mode: .aspectFit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 8) {
                PadButton(symbol: "chevron.left") { selected = max(0, index - 1) }
                PadButton(symbol: "square.grid.2x2") { selected = nil }
                PadButton(symbol: "chevron.right") { selected = min(assets.count - 1, index + 1) }
            }
            .environment(\.layoutDirection, .leftToRight)
            .frame(height: 44)
        }
    }

    private func load() async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else {
            isDenied = true
            return
        }
        isDenied = false
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 300
        let result = PHAsset.fetchAssets(with: .image, options: options)
        assets = result.objects(at: IndexSet(integersIn: 0..<result.count))
    }
}
