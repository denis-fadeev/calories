import PhotosUI
import SwiftData
import SwiftUI
import UIKit

struct TodayView: View {
    let store: MealStore
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Meal.capturedAt, order: .reverse) private var allMeals: [Meal]
    @State private var path: [UUID] = []
    @State private var selectedDate: Date?
    @State private var showingSettings = false
    @State private var showingFirstSetup = false
    @State private var descriptionInput: DescriptionInput?
    @State private var showingPhotoPicker = false
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var pendingDescription: String?
    @State private var pendingPhoto: (attachment: PhotoAttachment, takenAt: Date)?
    @State private var showingCamera = false
    private let account = ChatGPTAccount.shared
    @State private var preparingPhoto = false
    @State private var mealSubmissionID: UUID?
    @AppStorage(ShortcutInstallation.hasSeenSetupKey) private var hasSeenSetup = false
    @State private var error: ErrorAlert?

    private enum DescriptionInput: Identifiable {
        case typing, dictation

        var id: Self { self }
    }

    private struct ErrorAlert {
        var title = "Calories"
        let message: String
        var canRetryAnalysis = false
        var retryMode: ManualAnalysis.InputMode = .photo
    }

    var body: some View {
        NavigationStack(path: $path) {
            TimelineView(.periodic(from: .now, by: 30)) { timeline in
                DayContentView(date: selectedDate ?? timeline.date, today: timeline.date,
                               allMeals: allMeals, store: store, submissionID: mealSubmissionID,
                               selectedDate: $selectedDate)
            }
            .navigationTitle(selectedDate.map { $0.formatted(.dateTime.month(.abbreviated).day().year().locale(AppFormat.locale)) } ?? "Today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if selectedDate != nil {
                        Button("Today") { selectedDate = nil }.accessibilityIdentifier("returnToToday")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    toolbarButton("Settings", symbol: "slider.horizontal.3", id: "settings") {
                        showingSettings = true
                    }
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .safeAreaBar(edge: .bottom, spacing: 0) {
                mealInputBar
            }
            .navigationDestination(for: UUID.self) { id in
                if let meal = allMeals.first(where: { $0.id == id }) {
                    MealDetailView(meal: meal, store: store) {
                        selectedDate = nil
                        path = []
                    }
                } else {
                    ContentUnavailableView("Meal deleted", image: "MealApple")
                }
            }
            .onOpenURL(perform: handleURL)
            .sheet(isPresented: $showingSettings) { SettingsView(store: store) }
            .sheet(isPresented: $showingFirstSetup) { NavigationStack { SetupView() } }
            .sheet(item: $descriptionInput, onDismiss: submitDescription) { input in
                DescribeMealView(startsDictation: input == .dictation) { description in
                    pendingDescription = description
                    descriptionInput = nil
                }
                .presentationDetents([.large])
            }
            .photosPicker(isPresented: $showingPhotoPicker, selection: $selectedPhoto,
                          matching: .images, preferredItemEncoding: .compatible)
            .fullScreenCover(isPresented: $showingCamera) {
                MealCameraView { photo, takenAt in
                    showingCamera = false
                    if let photo { Task { await submitCameraPhoto(photo, takenAt: takenAt) } }
                }
                .ignoresSafeArea()
            }
            .task(id: selectedPhoto) { await prepareSelectedPhoto() }
            .onChange(of: showingPhotoPicker) { _, isPresented in
                if !isPresented { submitPhotoIfReady() }
            }
            .overlay {
                if preparingPhoto {
                    ProgressView("Preparing photo…")
                        .padding(24)
                        .background(.regularMaterial, in: .rect(cornerRadius: 16))
                }
            }
            .onChange(of: AppNavigation.shared.mealID, initial: true) { _, _ in
                openNotifiedMeal()
            }
            .onChange(of: scenePhase, initial: true) { _, _ in
                if scenePhase == .active {
                    ManualAnalysis.handoff.purgeExpired()
                    Task {
                        await store.syncHealth()
                        await MealAnalysisQueue.shared.process(store: store)
                    }
                }
                openNotifiedMeal()
            }
            .onChange(of: account.isConnected) { _, isConnected in
                if isConnected { Task { await MealAnalysisQueue.shared.process(store: store) } }
            }
            .task {
                do { _ = try store.targets() } catch { self.error = ErrorAlert(message: error.localizedDescription) }
                if !hasSeenSetup {
                    hasSeenSetup = true
                    if allMeals.isEmpty && path.isEmpty && AppNavigation.shared.mealID == nil {
                        showingFirstSetup = true
                    }
                }
            }
            .alert(error?.title ?? "Calories", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                if error?.canRetryAnalysis == true {
                    Button("Try Again") {
                        let mode = error?.retryMode ?? .photo
                        error = nil
                        presentInput(mode)
                    }
                }
                Button("OK", role: .cancel) { error = nil }
            } message: { Text(error?.message ?? "") }
        }
        .ignoresSafeArea(descriptionInput == nil ? [] : .keyboard, edges: .bottom)
    }

    private var mealInputBar: some View {
        let buttonDiameter: CGFloat = 56
        return GlassEffectContainer(spacing: 14) {
            HStack(spacing: 4) {
                toolbarButton("Describe Meal", symbol: "text.bubble.fill", id: "describeMeal", diameter: buttonDiameter) {
                    presentInput(.text)
                }
                toolbarButton("Dictate Meal", symbol: "mic.fill", id: "dictateMeal", diameter: buttonDiameter) {
                    descriptionInput = .dictation
                }
                toolbarButton("Choose Photo", symbol: "photo.fill", id: "chooseMealPhoto", diameter: buttonDiameter) {
                    presentInput(.photo)
                }
                toolbarButton("Take Photo", symbol: "camera.fill", id: "takeMealPhoto",
                              diameter: buttonDiameter, action: showCamera)
            }
        }
        .disabled(preparingPhoto)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private func toolbarButton(_ title: String, symbol: String, id: String,
                               diameter: CGFloat = 48, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .font(.system(size: 18 * (diameter / 48), weight: .medium))
                .frame(width: diameter, height: diameter)
                .contentShape(.circle)
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func presentInput(_ mode: ManualAnalysis.InputMode) {
        switch mode {
        case .text: descriptionInput = .typing
        case .photo: showingPhotoPicker = true
        }
    }

    private func submitDescription() {
        guard let pendingDescription else { return }
        self.pendingDescription = nil
        do {
            try MealAnalysisQueue.shared.enqueue(text: pendingDescription, store: store)
            processPendingMeals()
        } catch {
            self.error = ErrorAlert(message: error.localizedDescription)
        }
    }

    private func prepareSelectedPhoto() async {
        guard let selectedPhoto else { return }
        preparingPhoto = true
        defer { preparingPhoto = false }
        do {
            guard let data = try await selectedPhoto.loadTransferable(type: Data.self) else {
                throw MealImportError.invalid("Couldn't load the photo. Please choose another image.")
            }
            // Render off the main thread, preserving detail without passing source metadata.
            let takenAt = Date.now
            let photo = try await Task.detached {
                try PhotoAttachment.prepare(data: data, filename: "Meal.jpg", capturedAt: takenAt,
                                            maxPixelSize: 2400)
            }.value
            try Task.checkCancellation()
            pendingPhoto = (photo, takenAt)
            submitPhotoIfReady()
        } catch is CancellationError {
            return
        } catch {
            self.error = ErrorAlert(message: error.localizedDescription)
            self.selectedPhoto = nil
        }
    }

    private func submitPhotoIfReady() {
        guard !showingPhotoPicker, let pendingPhoto else { return }
        self.pendingPhoto = nil
        selectedPhoto = nil
        do {
            try MealAnalysisQueue.shared.enqueue(photo: pendingPhoto.attachment, takenAt: pendingPhoto.takenAt, store: store)
            processPendingMeals()
        } catch {
            self.error = ErrorAlert(message: error.localizedDescription)
        }
    }

    private func showCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            error = ErrorAlert(message: "The camera is unavailable. You can choose a photo instead.")
            return
        }
        showingCamera = true
    }

    private func submitCameraPhoto(_ data: Data, takenAt: Date) async {
        preparingPhoto = true
        defer { preparingPhoto = false }
        do {
            let photo = try await Task.detached {
                try PhotoAttachment.prepare(data: data, filename: "Camera.jpg", capturedAt: takenAt, maxPixelSize: 2400)
            }.value
            try MealAnalysisQueue.shared.enqueue(photo: photo, takenAt: takenAt, store: store)
            processPendingMeals()
        } catch {
            self.error = ErrorAlert(message: error.localizedDescription)
        }
    }

    private func processPendingMeals() {
        selectedDate = nil
        path = []
        mealSubmissionID = UUID()
        if !account.isConnected { showingSettings = true }
        Task { await MealAnalysisQueue.shared.process(store: store) }
    }

    private func handleURL(_ url: URL) {
        guard url.scheme == "calories" else { return }
        Task { await MealActivityController.dismissFinishedActivity(openedFrom: url) }
        if url.host == "meal", let id = UUID(uuidString: String(url.path.dropFirst())) {
            AppNavigation.shared.mealID = id
            openNotifiedMeal()
            return
        }
        guard url.host == "manual" || url.host == "today" else { return }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        if url.host == "manual", let requestID = query?.first(where: { $0.name == "request" })?.value {
            ManualAnalysis.clearHandoff(requestID: requestID)
        }
        selectedDate = nil
        path = []
        showingSettings = false
        showingFirstSetup = false
        if url.path == "/error" {
            let mode = (query?.first(where: { $0.name == "entry" })?.value)
                .flatMap(ManualAnalysis.InputMode.init(rawValue:)) ?? .photo
            let message = query?.first(where: { $0.name == "errorMessage" })?.value?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let message, message.localizedCaseInsensitiveContains("ChatGPT"),
               message.localizedCaseInsensitiveContains("failed to process the request") {
                // Retry opens native input again; unfinished input is not retained.
                error = ErrorAlert(title: "Analysis failed",
                                   message: "ChatGPT couldn't analyze this meal, so it wasn't added. Try again and \(mode == .photo ? "choose the photo" : "enter your description") again. If it keeps failing, open Calories in Shortcuts and check the ChatGPT action.",
                                   canRetryAnalysis: true, retryMode: mode)
            } else {
                error = ErrorAlert(message: message.flatMap { $0.isEmpty ? nil : String($0.prefix(2_000)) }
                                   ?? "Shortcuts couldn't finish. Check that the updated shortcut is named Calories, then try again.")
            }
        }
    }

    private func openNotifiedMeal() {
        guard scenePhase == .active, let id = AppNavigation.shared.mealID else { return }
        showingSettings = false
        showingFirstSetup = false
        path = [id]
        AppNavigation.shared.mealID = nil
    }
}

private struct DayContentView: View {
    let date: Date
    let today: Date
    let allMeals: [Meal]
    let store: MealStore
    let submissionID: UUID?
    @Binding var selectedDate: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let queue = MealAnalysisQueue.shared
    @Query private var targets: [DailyTargets]
    @State private var summaryHeight: CGFloat = 0
    @State private var viewport = ScrollViewport()

    private struct ScrollViewport: Equatable {
        var height: CGFloat = 0
        var unobscuredHeight: CGFloat = 0
    }

    private var meals: [Meal] { allMeals.filter { DiaryDay.contains($0.capturedAt, inDayOf: date) } }
    private var entries: [MealEntry] {
        let savedIDs = Set(allMeals.map(\.id))
        return (meals.map(MealEntry.saved) + queue.pending.filter {
            $0.recalculation == nil && DiaryDay.contains($0.capturedAt, inDayOf: date) && !savedIDs.contains($0.id)
        }.map(MealEntry.pending)).sorted {
            if $0.capturedAt != $1.capturedAt { return $0.capturedAt > $1.capturedAt }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    private enum MealEntry: Identifiable {
        case saved(Meal)
        case pending(PendingMealAnalysis)

        var id: UUID {
            switch self {
            case .saved(let meal): meal.id
            case .pending(let meal): meal.id
            }
        }

        var capturedAt: Date {
            switch self {
            case .saved(let meal): meal.capturedAt
            case .pending(let meal): meal.capturedAt
            }
        }
    }
    private var consumed: Nutrition { meals.reduce(Nutrition()) { $0 + $1.nutrition } }
    private var dayTargets: DailyTargets? { DailyTargets.applicable(in: targets, on: date) }
    private var target: Nutrition { dayTargets?.nutrition ?? Nutrition(calories: 2100, protein: 120, fat: 70, carbs: 248) }
    private var history: DayHistory { DayHistory(allMeals.map { (date: $0.capturedAt, calories: $0.calories) }) }

    var body: some View {
        // Keep the scroll view at the root so its content can underlap the entire navigation bar.
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: 0) {
                    DailySummaryView(consumed: consumed, target: target,
                                     fiber: DailyFiberSummary(meals.map(\.fiber)),
                                     fiberTarget: dayTargets?.fiber ?? DailyTargets.defaultFiber)
                        .padding(.horizontal, 22).padding(.top, 24).padding(.bottom, 30)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .systemBackground))
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { summaryHeight = $0 }

                    mealSection
                        .id("meals")
                        .padding(.horizontal, 18).padding(.top, 24).padding(.bottom, 100)
                        .frame(maxWidth: .infinity, minHeight: max(0, viewport.unobscuredHeight - summaryHeight), alignment: .topLeading)
                        .background {
                            // Continue the lower background beyond the content during bottom bounce.
                            GeometryReader { section in
                                Color(uiColor: .systemGroupedBackground)
                                    .frame(height: section.size.height + viewport.height)
                            }
                        }
                }
                .contentShape(.rect)
                // Recognize on the content only, and cancel row taps once a horizontal pan begins.
                .gesture(DaySwipeGesture { forward in moveDay(forward: forward) })
            }
            .onScrollGeometryChange(for: ScrollViewport.self) { geometry in
                ScrollViewport(height: geometry.containerSize.height,
                               unobscuredHeight: max(0, geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom))
            } action: { _, viewport in
                self.viewport = viewport
            }
            .scrollEdgeEffectStyle(.hard, for: .top)
            .safeAreaBar(edge: .top, spacing: 0) {
                // Extend the system's scroll edge effect through the timeline; no separate material layer.
                VStack(spacing: 0) {
                    DayHistoryStrip(history: history, today: today, targets: targets, selectedDate: $selectedDate)
                    Divider()
                }
            }
            .background(Color(uiColor: .systemBackground).ignoresSafeArea())
            .onChange(of: submissionID) { _, _ in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                    scroll.scrollTo("meals", anchor: .top)
                }
            }
        }
    }

    private func moveDay(forward: Bool) {
        let calendar = Calendar.autoupdatingCurrent
        let current = DiaryDay.start(for: date, calendar: calendar)
        let todayStart = DiaryDay.start(for: today, calendar: calendar)
        let days = Set(history.caloriesByDay.keys.filter { $0 <= todayStart })
            .union([todayStart]).sorted()
        let next = forward ? days.first(where: { $0 > current }) : days.last(where: { $0 < current })
        guard let next else { return }
        selectedDate = next == todayStart ? nil : next
    }

    private var mealSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Meals · \(entries.count)")
                .font(.headline)
                .padding(.horizontal, 16)
            if entries.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Image(systemName: "camera").font(.title).foregroundStyle(.tertiary)
                    Text(allMeals.isEmpty ? "Your diary starts with a meal" : "No meals yet").font(.headline)
                    Text("Take a photo, choose one from your library, or describe your meal.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if allMeals.isEmpty {
                        NavigationLink {
                            SetupView()
                        } label: {
                            Text("Set Up Camera Automation")
                        }
                        .primaryActionStyle()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(20)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(entries) { entry in
                        Group {
                            switch entry {
                            case .saved(let meal):
                                NavigationLink(value: meal.id) { MealRow(meal: meal) }
                                    .buttonStyle(.plain)
                                    .onAppear { store.requestReferencePhoto(for: meal) }
                            case .pending(let meal):
                                PendingMealRow(meal: meal, store: store)
                            }
                        }
                        if entry.id != entries.last?.id {
                            Divider().padding(.horizontal, 16)
                        }
                    }
                }
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .clipShape(.rect(cornerRadius: 20))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: queue.pending.map(\.id))
            }
        }
    }
}

private struct DaySwipeGesture: UIGestureRecognizerRepresentable {
    let onSwipe: (Bool) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.cancelsTouchesInView = true
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        guard recognizer.state == .ended else { return }
        let translation = recognizer.translation(in: recognizer.view)
        guard abs(translation.x) >= 60, abs(translation.x) > abs(translation.y) * 1.5 else { return }
        onSwipe(translation.x < 0)
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) * 1.5
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // The enclosing vertical scroll view can track the same touch, but row taps cannot.
            guard let scrollView = otherGestureRecognizer.view as? UIScrollView else { return false }
            return otherGestureRecognizer === scrollView.panGestureRecognizer
        }
    }
}

private struct DailySummaryView: View {
    let consumed: Nutrition
    let target: Nutrition
    let fiber: DailyFiberSummary
    let fiberTarget: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var totalsSize = 15.0
    private var remaining: Double { target.calories - consumed.calories }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 7) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(remaining >= 0 ? "REMAINING" : "OVER TARGET")
                        .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Text("\(remaining.formatted(.number.locale(AppFormat.locale).precision(.fractionLength(0))).replacingOccurrences(of: "-", with: "−")) kcal")
                        .font(.tabularSystem(size: 64, weight: .medium, design: .rounded))
                        .minimumScaleFactor(0.6).lineLimit(1)
                        .contentTransition(.numericText())
                        .accessibilityIdentifier("remainingCalories")
                        .accessibilityValue("\(Int(remaining.rounded()))".replacingOccurrences(of: "-", with: "−"))
                }
                VStack(spacing: 10) {
                    TargetProgressBar(consumed: consumed.calories, target: target.calories)
                        .accessibilityLabel("Daily calorie target")
                    HStack(alignment: .firstTextBaseline) {
                        TargetValueText(value: Int(consumed.calories.rounded()).formatted(.number.locale(AppFormat.locale)),
                                        target: Int(target.calories.rounded()).formatted(.number.locale(AppFormat.locale)), unit: "kcal")
                            .font(.tabularSystem(size: totalsSize, weight: .medium))
                            .accessibilityIdentifier("consumedCalories")
                        Spacer()
                    }
                }
            }
            if dynamicTypeSize.isAccessibilitySize {
                Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 18) {
                    GridRow { protein; fat }
                    GridRow { carbs; fiberProgress }
                }
            } else {
                HStack(alignment: .top, spacing: 14) { protein; fat; carbs; fiberProgress }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: consumed)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: fiber)
    }

    private var protein: some View { MacroProgress(title: "Protein", consumed: consumed.protein, target: target.protein, identifier: "dailyProtein") }
    private var fat: some View { MacroProgress(title: "Fat", consumed: consumed.fat, target: target.fat, identifier: "dailyFat") }
    private var carbs: some View { MacroProgress(title: "Carbs", consumed: consumed.carbs, target: target.carbs, identifier: "dailyCarbs") }
    private var fiberProgress: some View {
        MacroProgress(title: "Fiber", consumed: fiber.isPartial ? nil : fiber.grams, target: fiberTarget, identifier: "dailyFiber")
    }
}

private struct MacroProgress: View {
    let title: String
    let consumed: Double?
    let target: Double
    let identifier: String
    @ScaledMetric(relativeTo: .footnote) private var amountSize = 13.0

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: amountSize)).foregroundStyle(.secondary)
            TargetValueText(value: consumed.map(NutritionDisplay.wholeGrams) ?? "—",
                            target: NutritionDisplay.wholeGrams(target), unit: "g")
                .font(.tabularSystem(size: amountSize, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.7).accessibilityIdentifier(identifier)
            TargetProgressBar(consumed: consumed, target: target)
                .accessibilityLabel("\(title) target progress")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TargetProgressBar: View {
    let consumed: Double?
    let target: Double

    private var ratio: Double { target > 0 ? max(0, consumed ?? 0) / target : 0 }

    var body: some View {
        GeometryReader { geometry in
            // Below target the width represents the target, and above target it represents consumption.
            let targetFraction = min(ratio, 1) / max(ratio, 1)
            let excessFraction = min(ratio, 1) - targetFraction
            HStack(spacing: 0) {
                Color.primary.frame(width: geometry.size.width * targetFraction)
                Color.red.frame(width: geometry.size.width * excessFraction)
            }
        }
        .frame(height: 5)
        .background(.primary.opacity(0.10))
        .clipShape(.capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityValue(consumed == nil
                            ? Text("Unavailable")
                            : Text(ratio, format: .percent.precision(.fractionLength(0))))
    }
}

private struct TargetValueText: View {
    let value: String
    let target: String
    let unit: String

    private var text: AttributedString {
        var result = AttributedString(value)
        var goal = AttributedString(" / \(target) \(unit)")
        goal.foregroundColor = .secondary
        result.append(goal)
        return result
    }

    var body: some View { Text(text) }
}

private struct MealRow: View {
    let meal: Meal
    private let queue = MealAnalysisQueue.shared
    @ScaledMetric(relativeTo: .caption) private var caloriesSize = 12.0

    var body: some View {
        let job = queue.recalculation(for: meal)
        MealRowLayout(photo: meal.displayPhotoData, capturedAt: job == nil ? nil : meal.capturedAt,
                      needsReview: job == nil && meal.clarification != nil, subtitleLines: 2) {
            Text(meal.name)
        } subtitle: {
            if let job {
                MealRecalculationStatus(job: job)
            } else {
                let calories = Text("\(Int(meal.calories.rounded())) kcal")
                    .font(.tabularSystem(size: caloriesSize, weight: .regular))
                    .foregroundColor(.primary)
                let time = Text(meal.capturedAt, style: .time)
                let timestamp = Text("· \(time)").foregroundColor(.secondary)
                Text("\(calories) \(timestamp)")
            }
        }
    }
}

struct MealPhoto: View {
    let data: Data?
    var body: some View {
        if let data, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill().accessibilityHidden(true)
        } else {
            Rectangle().fill(.quaternary).overlay {
                Image("MealApple").resizable().scaledToFit()
                    .frame(width: 24, height: 28).foregroundStyle(.secondary)
            }
                .accessibilityHidden(true)
        }
    }
}
