//
//  MotionEventCell.swift
//  SmartYard
//
//  Copyright © 2026 Sesameware. All rights reserved.
//

import UIKit

/// Сетка без собственной прокрутки: занимает высоту по содержимому внутри общего scroll view.
final class MotionEventsCollectionView: UICollectionView {

    var onLayout: (() -> Void)?

    override func awakeFromNib() {
        super.awakeFromNib()

        if let layout = collectionViewLayout as? UICollectionViewFlowLayout {
            layout.minimumLineSpacing = 12
            layout.minimumInteritemSpacing = 12
        }
    }

    override func layoutSubviews() {
        if let layout = collectionViewLayout as? UICollectionViewFlowLayout {
            let width = floor((bounds.width - layout.minimumInteritemSpacing) / 2)
            let size = CGSize(width: width, height: MotionEventCell.height(forWidth: width))

            if width > 0, layout.itemSize != size {
                layout.itemSize = size
            }
        }

        super.layoutSubviews()

        if bounds.height != intrinsicContentSize.height {
            invalidateIntrinsicContentSize()
        }

        onLayout?()
    }

    override var isHidden: Bool {
        didSet {
            invalidateIntrinsicContentSize()
        }
    }

    // Высота по layout, а не по contentSize: у коллекции нулевой высоты contentSize не пересчитывается.
    override var intrinsicContentSize: CGSize {
        let height = isHidden ? 0 : collectionViewLayout.collectionViewContentSize.height
        return CGSize(width: UIView.noIntrinsicMetric, height: height)
    }

}

final class MotionEventCell: UICollectionViewCell {

    private static let titleFont = UIFont.SourceSansPro.regular(size: 14)
    private static let selectedTitleFont = UIFont.SourceSansPro.bold(size: 14)
    private static let titleSpacing: CGFloat = 4

    private let previewImageView = UIImageView()
    private let titleLabel = UILabel()

    private var event: ArchiveMotionEvent?
    private var isPreviewRequested = false
    private var previewToken: MotionEventPreviewLoader.Token?
    private weak var previewLoader: MotionEventPreviewLoader?

    override init(frame: CGRect) {
        super.init(frame: frame)

        previewImageView.contentMode = .scaleAspectFill
        previewImageView.clipsToBounds = true
        previewImageView.layer.cornerRadius = 8
        previewImageView.backgroundColor = UIColor.SmartYard.backgroundColor
        previewImageView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = Self.titleFont
        titleLabel.textColor = UIColor.SmartYard.semiBlack
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        previewImageView.layer.borderColor = UIColor.SmartYard.blue.cgColor
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (cell: Self, _) in
            cell.previewImageView.layer.borderColor = UIColor.SmartYard.blue.cgColor
        }

        contentView.addSubview(previewImageView)
        contentView.addSubview(titleLabel)

        NSLayoutConstraint.activate([
            previewImageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            previewImageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            previewImageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            previewImageView.heightAnchor.constraint(equalTo: previewImageView.widthAnchor, multiplier: 9 / 16),
            titleLabel.topAnchor.constraint(equalTo: previewImageView.bottomAnchor, constant: Self.titleSpacing),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            titleLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    static func height(forWidth width: CGFloat) -> CGFloat {
        return ceil(width * 9 / 16) + titleSpacing + ceil(titleFont.lineHeight)
    }

    override var isSelected: Bool {
        didSet {
            updateSelectedState()
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        resetPreview()
        event = nil
    }

    private func updateSelectedState() {
        previewImageView.layer.borderWidth = isSelected ? 2 : 0
        titleLabel.font = isSelected ? Self.selectedTitleFont : Self.titleFont
    }

    func configure(with event: ArchiveMotionEvent) {
        resetPreview()
        self.event = event
        titleLabel.text = event.title
    }

    func loadPreviewIfNeeded(using loader: MotionEventPreviewLoader) {
        let scale = traitCollection.displayScale > 0 ? traitCollection.displayScale : 3
        let maxPixelSize = bounds.width * scale

        guard !isPreviewRequested, maxPixelSize > 0, let url = event?.previewURL, let type = event?.previewType else {
            return
        }

        isPreviewRequested = true
        previewLoader = loader
        previewToken = loader.load(url: url, type: type, maxPixelSize: maxPixelSize) { [weak self] image in
            self?.previewToken = nil
            self?.previewImageView.image = image
        }
    }

    /// Отменяет незавершённую загрузку, уже загруженное превью остаётся.
    func cancelPreviewLoading() {
        guard let previewToken else {
            return
        }

        previewLoader?.cancel(previewToken)
        self.previewToken = nil
        isPreviewRequested = false
    }

    private func resetPreview() {
        cancelPreviewLoading()
        isPreviewRequested = false
        previewImageView.image = nil
    }

}
