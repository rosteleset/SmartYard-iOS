//
//  HistoryDetailViewController.swift
//  SmartYard
//
//  Created by Александр Васильев on 24.04.2021.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import UIKit
import JGProgressHUD
import RxSwift
import RxCocoa
import RxDataSources

private final class MaxLengthTextFieldDelegate: NSObject, UITextFieldDelegate {
    let maxLength: Int

    init(maxLength: Int) {
        self.maxLength = maxLength
    }

    func textField(
        _ textField: UITextField,
        shouldChangeCharactersIn range: NSRange,
        replacementString string: String
    ) -> Bool {
        guard let currentText = textField.text,
              let range = Range(range, in: currentText) else {
            return true
        }

        let updated = currentText.replacingCharacters(in: range, with: string)
        return updated.count <= maxLength
    }
}

final class HistoryDetailViewController: BaseViewController, LoaderPresentable {
    var loader: JGProgressHUD?
    @IBOutlet private weak var fakeNavBar: FakeNavBar!
    
    @IBOutlet private weak var collectionView: UICollectionView!
    @IBOutlet private weak var emptyStateView: UIView!
    @IBOutlet private weak var emptyStateLabel: UILabel!
    fileprivate let viewModel: HistoryViewModel
    fileprivate var dataSource: RxCollectionViewSectionedAnimatedDataSource<HistorySectionModel>?
    fileprivate let selectItemOnLoad: HistoryDataItem?
    fileprivate var itemWasPointed = false
    
    private let loadDayTriger = PublishSubject<Date>()
    private var availableDays = BehaviorRelay<AvailableDays>(value: [:])
    private let isSoundOn = BehaviorRelay<Bool>(value: false)
    
    /// дни, которые есть в sectionModels, т.е. в таблице
    private var days: [Date] = []
    
    /// все дни какие есть на сервере для данной комбинации фильтров
    private var allAvailableDates: [Date] = []
    
    /// дни, которые есть на сервере, но их нет в sectionModels - чтобы они оказались в sectionModels, их надо запросить
    private var daysQueue: [Date] = []
    
    /// таблица соответствия objectId <-> url flussonic
    private var camMap: [APICamMap] = []
    
    var stopDynamicLoading = false
    
    var focusedCellIndexPath: IndexPath?
    
    private let addFaceTrigger = PublishSubject<APIPlog>()
    private let deleteFaceTrigger = PublishSubject<APIPlog>()
    private let displayHintTrigger = PublishSubject<Void>()
    private let trackEventTrigger = PublishSubject<(APIPlog, String)>()
    private let untrackEventTrigger = PublishSubject<APIPlog>()
    private let commentsTextFieldDelegate = MaxLengthTextFieldDelegate(maxLength: 30)
    private var trackedEvents: [String: APITrackedEvent] = [:]
    
    init(viewModel: HistoryViewModel, focusedOn: HistoryDataItem? = nil) {
        self.viewModel = viewModel
        self.selectItemOnLoad = focusedOn
        super.init(nibName: nil, bundle: nil)
    }
    
    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .default
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func configureUI() {
        emptyStateLabel.text = L10n.History.Detail.emptyStateMessage
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureUI()
        
        fakeNavBar.configueDarkNavBar()
        fakeNavBar.setText(L10n.History.Detail.title)
        emptyStateView.isHidden = true
        
        setupCollectionView()
        bind()
        
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        if !itemWasPointed {
            DispatchQueue.main.async {
                self.pointViewToSelectedItem()
                self.itemWasPointed = true
            }
        }
    }
    
    override func viewDidDisappear(_ animated: Bool) {
        for case let cell as HistoryCollectionViewCell in collectionView.visibleCells {
            cell.stopVideo()
        }
        super.viewDidDisappear(animated)
    }
    
    fileprivate func pointViewToSelectedItem() {
        guard let indexPath = { () -> IndexPath? in
            
            guard let dataSource = dataSource else {
                return nil
            }
            
            // Если мы попали в этот контроллер без указания элемнта на какой надо спозиционироваться, то позиционируемся на самый первый.
            if self.selectItemOnLoad == nil,
               !dataSource.sectionModels.isEmpty,
               !dataSource.sectionModels.first!.items.isEmpty {
                return IndexPath(item: 0, section: 0)
            }
            
            for (sectionIndex, section) in dataSource.sectionModels.enumerated() {
                for (row, item) in section.items.enumerated() where item == self.selectItemOnLoad {
                    return IndexPath(item: row, section: sectionIndex)
                }
            }
            return nil
        }() else {
            return
        }
        
        collectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: false)
        focusedCellIndexPath = indexPath
        if let focusedCellIndexPath = focusedCellIndexPath {
            onItemFocused(indexPath: focusedCellIndexPath)
        }
    }
    
    fileprivate func setupCollectionView() {
        collectionView.register(nibWithCellClass: HistoryCollectionViewCell.self)
        
        collectionView.contentInset = UIEdgeInsets(top: 0, left: 11, bottom: 0, right: 11)
        collectionView.decelerationRate = .fast
        
        if let flowLayout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout {
            flowLayout.scrollDirection = .horizontal
        }
        
        dataSource = RxCollectionViewSectionedAnimatedDataSource<HistorySectionModel>(
            configureCell: { [weak self] _, collectionView, indexPath, item in
                guard let self else { return UICollectionViewCell() }

                let cell: HistoryCollectionViewCell = collectionView.dequeueReusableCell(withClass: HistoryCollectionViewCell.self, for: indexPath)

                let camera: APICamMap?
                if let eId = item.value.entranceId {
                    camera = self.camMap.first { $0.entranceId == eId }
                } else {
                    camera = self.camMap.first { $0.id == item.value.objectId }
                }

                let access = viewModel.apiWrapper.accessService
                cell.configure(
                    value: item.value,
                    using: imagesCache,
                    camera: camera?.playbackCamera(
                        using: viewModel.apiWrapper,
                        name: ""
                    ),
                    trackedEvent: ParanoidEventTracking.key(for: item.value).flatMap { self.trackedEvents[$0] },
                    isEventTrackingEnabled: access.eventsTrackingEnabled,
                    faceGroupsEnabled: access.faceGroupsEnabled
                )

                cell.itsMeTrigger
                    .drive(addFaceTrigger)
                    .disposed(by: cell.disposeBag)

                cell.itsNotMeTrigger
                    .drive(deleteFaceTrigger)
                    .disposed(by: cell.disposeBag)

                cell.displayHintTrigger
                    .drive(displayHintTrigger)
                    .disposed(by: cell.disposeBag)

                self.bindSound(to: cell)

                cell.trackingToggleChanged
                    .drive(
                        onNext: { [weak self] event, isOn in
                            self?.handleTrackingToggle(event: event, isOn: isOn)
                        }
                    )
                    .disposed(by: cell.disposeBag)

                return cell
            }
        )
    }
    func onItemFocused(indexPath: IndexPath) {
        collectionView.layoutIfNeeded()
        let cell = collectionView.cellForItem(at: indexPath) as? HistoryCollectionViewCell
        
        cell?.playVideo()
    }
    func onItemLostFocus(indexPath: IndexPath) {
        collectionView.layoutIfNeeded()
        let cell = collectionView.cellForItem(at: indexPath) as? HistoryCollectionViewCell
        
        cell?.stopVideo()
    }
    func bind() {
        let trigger = PublishSubject<Void>()
        
        let input = HistoryViewModel.InputDetail(
            backTrigger: fakeNavBar.rx.backButtonTap.asDriver(),
            updateSections: trigger.asDriver(onErrorJustReturn: ()),
            loadDay: loadDayTriger.asDriverOnErrorJustComplete(),
            addFaceTrigger: addFaceTrigger.asDriverOnErrorJustComplete(),
            deleteFaceTrigger: deleteFaceTrigger.asDriverOnErrorJustComplete(),
            displayHintTrigger: displayHintTrigger.asDriverOnErrorJustComplete(),
            trackEventTrigger: trackEventTrigger.asDriverOnErrorJustComplete(),
            untrackEventTrigger: untrackEventTrigger.asDriverOnErrorJustComplete()
        )
        
        let output = viewModel.transform(input)
        
        output.isLoading
            .debounce(.milliseconds(25))
            .drive(
                onNext: { [weak self] isLoading in
                    guard let self else { return }

                    updateLoader(isEnabled: isLoading, detailText: nil)
                    if isLoading { emptyStateView.isHidden = true }
                }
            )
            .disposed(by: disposeBag)
        
        output.sections // отсюда притетает свежий [HistorySectionModels] для DataSource таблицы
            .do(
                onNext: { [weak self] sectionModels in
                    guard let self else { return }

                    days = sectionModels.map { $0.day }
                }
            )
            .drive(collectionView.rx.items(dataSource: dataSource!))
            .disposed(by: disposeBag)
        
        bindCalendarAndDetails(output)
    }

    private func bindCalendarAndDetails(_ output: HistoryViewModel.OutputDetail) {
        output.availableDays
            .drive(
                onNext: { [weak self] arg in
                    guard let self else { return }

                    availableDays.accept(arg)
                    emptyStateView.isHidden = !arg.isEmpty
                }
            )
            .disposed(by: disposeBag)
        
        output.camMap
            .drive { [weak self] data in
                guard let self = self else { return }

                self.camMap = data
            }
            .disposed(by: disposeBag)

        output.trackedEvents
            .drive(
                onNext: { [weak self] trackedEvents in
                    self?.trackedEvents = trackedEvents
                    self?.collectionView.reloadData()
                }
            )
            .disposed(by: disposeBag)
        
        availableDays.asDriverOnErrorJustComplete()
            .drive { [weak self] in
                guard let self else { return }

                // со всех квартир собираем все дни, убираем дубли, сортируем от поздних к ранним
                daysQueue = $0.flatMap { $0.value }
                    .map { $0.day }
                    .withoutDuplicates()
                    .sorted(by: >)
                
                // сохраняем список всех имеющихся дат на будущее - пригодятся.
                allAvailableDates = self.daysQueue

                // загружаем самый первый день
                guard let firstDay = daysQueue.first else {
                    return
                }
                daysQueue.remove(at: 0)
                loadDayTriger.onNext(firstDay)

            }
            .disposed(by: disposeBag)
    }
}

private extension HistoryDetailViewController {
    func bindSound(to cell: HistoryCollectionViewCell) {
        isSoundOn
            .distinctUntilChanged()
            .subscribe(with: cell) { owner, isSoundOn in
                owner.setSoundEnabled(isSoundOn)
            }
            .disposed(by: cell.disposeBag)

        cell.soundToggleTrigger
            .asObservable()
            .subscribe(with: self) { owner, _ in
                owner.isSoundOn.accept(!owner.isSoundOn.value)
            }
            .disposed(by: cell.disposeBag)
    }

    func handleTrackingToggle(event: APIPlog, isOn: Bool) {
        if !isOn {
            untrackEventTrigger.onNext(event)
        } else if event.event == .face {
            trackEventTrigger.onNext((event, ""))
        } else {
            showTrackingCommentDialog(for: event)
        }
    }

    func showTrackingCommentDialog(for event: APIPlog) {
        let alert = UIAlertController(
            title: L10n.History.EventTracking.Comment.title,
            message: nil,
            preferredStyle: .alert
        )

        alert.addTextField { [commentsTextFieldDelegate = self.commentsTextFieldDelegate] textField in
            textField.placeholder = String.localizedStringWithFormat(
                L10n.History.EventTracking.Comment.placeholderFormat,
                commentsTextFieldDelegate.maxLength
            )
            textField.delegate = commentsTextFieldDelegate
            textField.clearButtonMode = .whileEditing
        }

        let cancelAction = UIAlertAction(title: L10n.Common.cancel, style: .cancel) { [weak self] _ in
            self?.collectionView.reloadData()
        }

        let okAction = UIAlertAction(title: L10n.Common.ok, style: .default) { [weak self, weak alert] _ in
            let text = alert?.textFields?.first?.text ?? ""
            self?.trackEventTrigger.onNext((event, String(text.prefix(30))))
        }

        alert.addAction(cancelAction)
        alert.addAction(okAction)

        present(alert, animated: true)
    }
}

extension HistoryDetailViewController: UICollectionViewDelegateFlowLayout {
    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        
        return CGSize(width: collectionView.width - 32, height: collectionView.height)
    }
    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        insetForSectionAt section: Int
    ) -> UIEdgeInsets {
            return UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        }
    
    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        minimumLineSpacingForSectionAt section: Int
    ) -> CGFloat {
        return 0
    }
    
    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        minimumInteritemSpacingForSectionAt section: Int
    ) -> CGFloat {
        return 0
    }
    
    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        if stopDynamicLoading {
            return
        }
        
        // тут мы будем динамически подгружать данные
        guard let dataSource = dataSource else {
            return
        }
        let section = dataSource.sectionModels[indexPath.section]
        
        // получаем время секции
        let day = section.day
        
        // ищем день, который будет отображаться
        guard let willDisplayDayIndex = allAvailableDates.firstIndex(of: day) else {
            return
        }
        
        // если предыдущий не загружен - загружаем
        if  willDisplayDayIndex + 1 < allAvailableDates.count {
            let nextDay = allAvailableDates[willDisplayDayIndex + 1]
            if daysQueue.contains(nextDay) {
                daysQueue.removeAll(nextDay)
                loadDayTriger.onNext(nextDay)
            }
        }
        // если следующий не загружен - загружаем
        if willDisplayDayIndex - 1 >= 0 {
            let previousDay = allAvailableDates[willDisplayDayIndex - 1]
            if daysQueue.contains(previousDay) {
                daysQueue.removeAll(previousDay)
                loadDayTriger.onNext(previousDay)
            }
        }
    }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        let center = self.view.convert(self.collectionView.center, to: self.collectionView)
        
        guard let indexPath = collectionView!.indexPathForItem(at: center) else {
            return
        }
        
        if indexPath != focusedCellIndexPath {
            if let focusedCellIndexPath = focusedCellIndexPath {
                onItemLostFocus(indexPath: focusedCellIndexPath)
            }
            focusedCellIndexPath = indexPath
        }
        onItemFocused(indexPath: indexPath)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        didEndDisplaying cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        (cell as? HistoryCollectionViewCell)?.stopVideo()
    }
}
