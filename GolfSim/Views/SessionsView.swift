import SwiftData
import SwiftUI

struct SessionsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \PracticeSession.startedAt, order: .reverse) private var sessions: [PracticeSession]

    var body: some View {
        NavigationStack {
            Group {
                if sessions.isEmpty {
                    ContentUnavailableView("No sessions yet",
                                           systemImage: "figure.golf",
                                           description: Text("Hit a few balls on the Range tab."))
                } else {
                    List {
                        ForEach(sessions) { session in
                            NavigationLink {
                                SessionDetailView(session: session)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                                    Text(summary(for: session))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { modelContext.delete(sessions[index]) }
                            try? modelContext.save()
                        }
                    }
                }
            }
            .navigationTitle("Sessions")
        }
    }

    private func summary(for session: PracticeSession) -> String {
        let clubs = Set(session.shots.map { $0.club.displayName }).sorted().joined(separator: ", ")
        return "\(session.shots.count) shots" + (clubs.isEmpty ? "" : " · \(clubs)")
    }
}

struct SessionDetailView: View {
    let session: PracticeSession

    private var shots: [Shot] { session.shots.sorted { $0.timestamp > $1.timestamp } }
    private var stats: [ClubStats] { ClubStats.make(from: session.shots) }

    var body: some View {
        List {
            Section("By club") {
                ForEach(stats) { stat in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(stat.club.displayName): \(stat.count) shots").font(.headline)
                        Text(String(format: "Avg carry %.0f yd (best %.0f) · %.0f mph · %.1f°",
                                    stat.avgCarryYards, stat.bestCarryYards,
                                    stat.avgBallSpeedMPH, stat.avgLaunchDeg))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section("Shots") {
                ForEach(shots) { shot in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(shot.club.displayName)
                            Text(shot.timestamp.formatted(date: .omitted, time: .standard))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(String(format: "%.0f yd · %.0f mph · %.1f°",
                                    Units.yards(shot.carryMeters),
                                    Units.mph(shot.ballSpeedMPS),
                                    shot.launchAngleDeg))
                            .font(.callout.monospacedDigit())
                    }
                }
            }
        }
        .navigationTitle(session.startedAt.formatted(date: .abbreviated, time: .shortened))
    }
}
