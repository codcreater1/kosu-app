import KosuCore
import MapKit
import Network
import SwiftUI

/// The 3D tour: the camera flies along the route while the character runs it.
struct FlyoverView: View {
    let path: FlyoverPath
    let stage: Int

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var progress = 0.0
    @State private var isPlaying = false
    @State private var isLoading = true
    @State private var isOnline = true
    @State private var camera = MapCameraPosition.automatic
    @State private var lastTick: Date?
    @AppStorage("tourShowsSatellite") private var showsSatellite = false

    private static let cameraDistance = 600.0
    private static let cameraPitch = 65.0
    private static let background = Color(red: 0.06, green: 0.07, blue: 0.10)

    var body: some View {
        Group {
            if isOnline { map } else { plainRoute }
        }
        .ignoresSafeArea()
        .background(Self.background.ignoresSafeArea())
        .overlay {
            if isLoading, isOnline, !isPlaying {
                ProgressView("Harita yükleniyor…")
                    .padding(20)
                    .background(.ultraThinMaterial, in: .rect(cornerRadius: 18))
            }
        }
        .safeAreaInset(edge: .top) { header }
        .safeAreaInset(edge: .bottom) { controls }
        .environment(\.colorScheme, .dark)
        .background { ticker }
        .task { await followConnection() }
        .task { await begin() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { isPlaying = false }
        }
    }

    private var accent: Color { CharacterPalette(stage: stage).accent }
    private var isFinished: Bool { progress >= 1 }

    // MARK: Map

    private var map: some View {
        Map(position: $camera, interactionModes: isPlaying ? [] : .all) {
            ForEach(path.segments.indices, id: \.self) { index in
                MapPolyline(coordinates: path.segments[index].map(\.coordinate))
                    .stroke(.white.opacity(0.55), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            let travelled = path.travelled(until: progress)
            ForEach(travelled.indices, id: \.self) { index in
                MapPolyline(coordinates: travelled[index].map(\.coordinate))
                    .stroke(accent, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
            }
            Annotation("", coordinate: path.state(at: progress).coordinate, anchor: .bottom) {
                AnimatedCharacterView(mood: isFinished ? .dancing : isPlaying ? .running : .awake, stage: stage)
                    .frame(width: 96, height: 96)
            }
        }
        // The drawn map has raised buildings in more cities than the satellite pictures.
        .mapStyle(showsSatellite
            ? .hybrid(elevation: .realistic, pointsOfInterest: .excludingAll)
            : .standard(elevation: .realistic, pointsOfInterest: .excludingAll))
        .mapControlVisibility(.hidden)
    }

    /// Without a connection there are no map pictures, so only the line is drawn.
    private var plainRoute: some View {
        VStack(spacing: 24) {
            Canvas { context, size in
                let places = path.segments.joined()
                let scale = cos((places.first?.latitude ?? 0) * .pi / 180)
                let xs = places.map { $0.longitude * scale }, ys = places.map(\.latitude)
                guard let left = xs.min(), let right = xs.max(), let bottom = ys.min(), let top = ys.max() else { return }
                // Leaves room for the round line ends.
                let zoom = (min(size.width, size.height) - 10) / max(right - left, top - bottom, 1e-9)
                let edge = CGPoint(x: (size.width - (right - left) * zoom) / 2, y: (size.height - (top - bottom) * zoom) / 2)
                func draw(_ lines: [[RoutePlace]], _ color: Color, _ width: Double) {
                    for line in lines {
                        var shape = Path()
                        shape.addLines(line.map {
                            CGPoint(x: edge.x + ($0.longitude * scale - left) * zoom, y: edge.y + (top - $0.latitude) * zoom)
                        })
                        context.stroke(shape, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                    }
                }
                draw(path.segments, .white.opacity(0.3), 5)
                draw(path.travelled(until: progress), accent, 8)
            }
            .aspectRatio(1, contentMode: .fit)
            Text("Harita için internet gerekiyor. Şimdilik rotan böyle.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Controls

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                Text(RunFormat.kilometers(path.state(at: progress).distanceMeters))
                    .font(.system(.largeTitle, design: .rounded, weight: .black))
                    .monospacedDigit()
                Text("kilometre")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: .rect(cornerRadius: 18))
            .accessibilityElement(children: .combine)
            Spacer()
            VStack(spacing: 12) {
                roundButton("xmark", "Kapat") { dismiss() }
                if isOnline {
                    roundButton(
                        showsSatellite ? "building.2.fill" : "globe.europe.africa.fill",
                        showsSatellite ? "3D binaları göster" : "Uydu görüntüsünü göster"
                    ) { showsSatellite.toggle() }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private func roundButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.headline)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: .circle)
        }
        .tint(.white)
        .accessibilityLabel(label)
    }

    private var controls: some View {
        HStack(spacing: 16) {
            Button(action: togglePlaying) {
                Image(systemName: isPlaying ? "pause.fill" : isFinished ? "arrow.counterclockwise" : "play.fill")
                    .font(.title2)
                    .foregroundStyle(.black)
                    .frame(width: 52, height: 52)
                    .background(accent, in: .circle)
            }
            .accessibilityLabel(isPlaying ? "Durdur" : isFinished ? "Baştan oynat" : "Oynat")

            Slider(value: Binding(get: { progress }, set: { seek(to: $0) }))
                .tint(accent)
                .accessibilityLabel("Turdaki yer")

            Button("Atla", action: showWholeRoute)
                .tint(.white)
                .disabled(isFinished)
        }
        .padding(12)
        .background(.ultraThinMaterial, in: .rect(cornerRadius: 28))
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    // MARK: Playing

    /// Moves the tour forward on every frame while it plays.
    private var ticker: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isPlaying)) { timeline in
            Color.clear.onChange(of: timeline.date) { _, now in advance(to: now) }
        }
    }

    private func begin() async {
        if reduceMotion { camera = overview } else { follow() }
        await loadPictures()
        isLoading = false
        // The user may have pressed play or moved the slider meanwhile.
        guard !Task.isCancelled, progress == 0 else { return }
        // Showing the finished route only now matters: the map drops the character
        // when its place is already final at the first layout.
        if reduceMotion { showWholeRoute() } else { isPlaying = true }
    }

    /// Fetches the map along the route, so the tour does not fly over an empty grid.
    /// Gives up after a few seconds on a slow connection.
    private func loadPictures() async {
        let stops = min(10, max(2, Int(path.state(at: 1).distanceMeters / 300)))
        let (answers, answer) = AsyncStream.makeStream(of: Void.self)
        let timeout = Task {
            try await Task.sleep(for: .seconds(6))
            answer.finish()
        }
        defer { timeout.cancel() }
        var nextAnswer = answers.makeAsyncIterator()
        // One at a time: many at once can lock up the map's own threads for good.
        for stop in 0..<stops {
            let state = path.state(at: Double(stop) / Double(stops))
            let options = MKMapSnapshotter.Options()
            options.camera = MKMapCamera(
                lookingAtCenter: state.cameraTarget.coordinate,
                fromDistance: Self.cameraDistance, pitch: Self.cameraPitch, heading: state.heading
            )
            options.size = CGSize(width: 400, height: 870)
            options.preferredConfiguration = showsSatellite
                ? MKHybridMapConfiguration(elevationStyle: .realistic)
                : MKStandardMapConfiguration(elevationStyle: .realistic)
            options.traitCollection = UITraitCollection(userInterfaceStyle: .dark)
            Self.loadPicture(options) { answer.yield() }
            guard await nextAnswer.next() != nil else { return }
        }
    }

    /// Never cancels: `cancel()` waits for the map's threads and can freeze the app.
    /// The request keeps itself alive until it is answered, away from the main thread.
    private nonisolated static func loadPicture(_ options: MKMapSnapshotter.Options, done: @escaping @Sendable () -> Void) {
        nonisolated(unsafe) let snapshotter = MKMapSnapshotter(options: options)
        snapshotter.start(with: .global(qos: .userInitiated)) { _, _ in
            withExtendedLifetime(snapshotter) { done() }
        }
    }

    private func advance(to now: Date) {
        defer { lastTick = now }
        guard isPlaying, let lastTick else { return }
        // A long gap means the app was busy or away. Do not jump ahead.
        progress = min(1, progress + min(now.timeIntervalSince(lastTick), 0.1) / path.duration)
        if isFinished { showWholeRoute() } else { follow() }
    }

    private func togglePlaying() {
        if !isPlaying, isFinished { progress = 0 }
        isPlaying.toggle()
        lastTick = nil
        if isPlaying { follow() }
    }

    private func seek(to newProgress: Double) {
        isPlaying = false
        progress = newProgress
        follow()
    }

    private func follow() {
        let state = path.state(at: progress)
        camera = .camera(MapCamera(
            centerCoordinate: state.cameraTarget.coordinate, distance: Self.cameraDistance,
            heading: state.heading, pitch: Self.cameraPitch
        ))
    }

    private var overview: MapCameraPosition {
        let points = path.segments.joined().map { MKMapPoint($0.coordinate) }
        let route = points.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: $1, size: MKMapSize(width: 0, height: 0))) }
        let margin = max(route.width, route.height) * 0.35
        return .rect(route.insetBy(dx: -margin, dy: -margin))
    }

    private func showWholeRoute() {
        isPlaying = false
        progress = 1
        if reduceMotion { camera = overview } else { withAnimation(.easeInOut(duration: 2)) { camera = overview } }
    }

    private func followConnection() async {
        #if targetEnvironment(simulator)
        // The simulator shares the Mac's connection, so `-fakeOffline YES` stands in for none.
        if UserDefaults.standard.bool(forKey: "fakeOffline") {
            isOnline = false
            return
        }
        #endif
        for await connection in NWPathMonitor() {
            isOnline = connection.status == .satisfied
        }
    }
}

private extension RoutePlace {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

private extension FlyoverState {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}
