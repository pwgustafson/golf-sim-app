import SwiftData
import SwiftUI

struct RangeView: View {
    @Environment(\.modelContext) private var modelContext
    @StateObject private var model = RangeViewModel()
    @AppStorage(SettingsKey.targetSide) private var targetSide: TargetSide = .left
    @AppStorage(SettingsKey.shutter) private var shutter: ShutterSetting = .s2000
    @AppStorage(SettingsKey.club) private var clubRaw: String = Club.driver.rawValue

    var body: some View {
        HStack(spacing: 0) {
            cameraArea
            ShotPanel(model: model, clubRaw: $clubRaw)
                .frame(width: 290)
        }
        .onAppear {
            model.attach(modelContext)
            model.club = Club(rawValue: clubRaw) ?? .driver
            model.start(targetSide: targetSide, shutter: shutter)
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            model.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: targetSide) { _, newValue in model.apply(targetSide: newValue) }
        .onChange(of: shutter) { _, newValue in model.apply(shutter: newValue) }
        .onChange(of: clubRaw) { _, newValue in model.club = Club(rawValue: newValue) ?? .driver }
    }

    private var cameraArea: some View {
        ZStack(alignment: .topLeading) {
            CameraPreview(session: model.camera.session, overlay: model.overlay) { point in
                model.tap(devicePoint: point)
            }
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 8) {
                StatusPill(status: model.status)
                if let banner = model.banner {
                    Text(banner)
                        .font(.callout)
                        .padding(8)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
                }
                if model.cameraDenied {
                    Text("Camera access is off. Turn it on in the iPhone Settings app under GolfSim.")
                        .font(.callout).padding(8)
                        .background(Color.red.opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
                }
                if let problem = model.cameraProblem {
                    Text(problem)
                        .font(.callout).padding(8)
                        .background(Color.red.opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
                }
                Spacer()
                Text("\(Int(model.fps.rounded())) fps  \(model.formatSummary)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(model.fps > 0 && model.fps < 200 ? Color.orange : Color.secondary)
            }
            .padding(12)
        }
    }
}

struct StatusPill: View {
    let status: ShotDetector.Status

    private var color: Color {
        switch status {
        case .armed: return .green
        case .tracking, .cooldown: return .orange
        case .needsBall, .waitingForBall: return .yellow
        case .settling: return .blue
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(status.rawValue).font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
    }
}

struct ShotPanel: View {
    @ObservedObject var model: RangeViewModel
    @Binding var clubRaw: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Club", selection: $clubRaw) {
                    ForEach(Club.allCases) { club in
                        Text(club.displayName).tag(club.rawValue)
                    }
                }
                .pickerStyle(.menu)

                let shot = model.lastShot
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    MetricTile(title: "Ball speed",
                               value: shot.map { String(format: "%.0f", Units.mph($0.measurement.ballSpeed)) },
                               unit: "mph")
                    MetricTile(title: "Launch",
                               value: shot.map { String(format: "%.1f", $0.measurement.launchAngleDeg) },
                               unit: "deg")
                    MetricTile(title: "Carry",
                               value: shot.map { String(format: "%.0f", Units.yards($0.flight.carry)) },
                               unit: "yd")
                    MetricTile(title: "Apex",
                               value: shot.map { String(format: "%.0f", Units.feet($0.flight.apex)) },
                               unit: "ft")
                }

                ShotTraceView(flight: shot?.flight)
                    .frame(height: 110)

                if let shot {
                    Text("Spin assumed at \(Int(shot.spinRPM)) rpm for \(shot.club.displayName). Read from \(shot.measurement.pointsUsed) frames, confidence \(Int(shot.measurement.confidence * 100))%.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text("\(model.shotsThisSession) shots this session")
                    .font(.footnote)

                HStack {
                    Button("Reset ball") { model.resetBall() }
                    Spacer()
                    Button("New session") { model.newSession() }
                }
                .buttonStyle(.bordered)
            }
            .padding(12)
        }
        .background(Color(white: 0.08))
    }
}

struct MetricTile: View {
    let title: String
    let value: String?
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value ?? "--").font(.title2.weight(.bold).monospacedDigit())
                Text(unit).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color(white: 0.15), in: RoundedRectangle(cornerRadius: 8))
    }
}
