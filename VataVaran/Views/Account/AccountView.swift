// Views/Account/AccountView.swift
// The Account sheet: sign-in/create-account when signed out; profile, your
// ghost reports, data sources and sign-out when signed in.

import SwiftUI

struct AccountView: View {
    @Binding var session: AuthSession?
    @Environment(\.dismiss) private var dismiss

    @State private var reports: LoadState<[GhostReport]> = .loading
    @State private var sessionNotice: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let session {
                        signedIn(session)
                    } else {
                        SignInForm(session: $session)
                            .card(fill: Color.white)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .navigationTitle(session == nil ? "Sign in" : "Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { loadReports() }
            .onChange(of: session) { loadReports() }
        }
        .tint(Theme.link)
    }

    // MARK: Signed in

    private func signedIn(_ session: AuthSession) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(session.email ?? "Signed in")
                    .font(AppFont.sectionTitle)
                    .foregroundStyle(Theme.ink)
                Pill(text: "Signed in", background: Theme.goodBackground, foreground: Theme.goodText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(fill: Color.white)

            if let sessionNotice {
                Label(sessionNotice, systemImage: "exclamationmark.circle.fill")
                    .font(AppFont.secondary)
                    .foregroundStyle(Theme.danger)
            }

            reportsSection
            linksSection
            signOutButton
        }
    }

    @ViewBuilder
    private var reportsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("My ghost reports")
                .font(AppFont.sectionTitle)
                .foregroundStyle(Theme.ink)
            switch reports {
            case .loading:
                reportRows([nil, nil])
                    .redacted(reason: .placeholder)
            case .loaded(let reports):
                if reports.isEmpty {
                    Text("No reports yet")
                        .font(AppFont.secondary)
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                } else {
                    reportRows(reports.map { Optional($0) })
                }
            case .failed(let message):
                ErrorCard(title: "Can't load your reports", message: message, retry: loadReports)
            }
        }
    }

    private func reportRows(_ reports: [GhostReport?]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(reports.enumerated()), id: \.offset) { index, report in
                if let report {
                    reportRow(report)
                } else {
                    reportRow(GhostReport.placeholder)
                }
                if index < reports.count - 1 { Divider() }
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(fill: Color.white, padding: 0)
    }

    private func reportRow(_ report: GhostReport) -> some View {
        HStack(alignment: .center, spacing: 12) {
            RouteBadge(text: report.route)
                .scaleEffect(0.75)
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(report.stopName ?? "Stop \(report.stopId ?? "—")")
                    .font(AppFont.body)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text("Waited \(report.waitMinutes) min · \(report.createdAt, style: .relative) ago")
                    .font(AppFont.caption)
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
    }

    private var linksSection: some View {
        NavigationLink {
            DataSourcesView()
        } label: {
            HStack {
                Text("Data sources")
                    .font(AppFont.body)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(fill: Color.white)
        }
        .buttonStyle(.plain)
    }

    private var signOutButton: some View {
        Button {
            guard let session else { return }
            AuthService.signOut(session: session) { _ in }
            self.session = nil
        } label: {
            Text("Sign out")
                .font(AppFont.body.weight(.semibold))
                .foregroundStyle(Theme.danger)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: Loading

    private func loadReports() {
        guard let session else {
            reports = .loading
            return
        }
        reports = .loading
        AuthService.validSession(session) { result in
            switch result {
            case .success(let fresh):
                self.session = fresh
                GhostReportService.fetchMine(session: fresh) { fetchResult in
                    switch fetchResult {
                    case .success(let reports): self.reports = .loaded(reports)
                    case .failure(let error): self.reports = .failed(APIError.message(for: error))
                    }
                }
            case .failure:
                self.session = nil
                sessionNotice = "Your session expired. Sign in again."
            }
        }
    }
}

extension GhostReport {
    /// Gray row shown (blurred) while reports load.
    static let placeholder = GhostReport(
        id: UUID(), route: "00", stopId: "0", stopName: "Nearby stop",
        waitMinutes: 10, note: nil, createdAt: Date()
    )
}
