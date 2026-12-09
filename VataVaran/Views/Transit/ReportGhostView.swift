// Views/Transit/ReportGhostView.swift
// The "Report a ghost bus" sheet: a scheduled bus that never showed. Requires a
// signed-in session (row-level security); signed-out riders see a sign-in form
// in place of the report form.

import SwiftUI

struct ReportGhostView: View {
    @Binding var session: AuthSession?
    let stop: MuniStop?
    let routes: [String]
    var initialRoute: String?
    var onSubmitted: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    @State private var route: String
    @State private var waitMinutes = 10
    @State private var note = ""
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var sent = false

    init(session: Binding<AuthSession?>, stop: MuniStop?, routes: [String], initialRoute: String? = nil, onSubmitted: @escaping () -> Void = {}) {
        self._session = session
        self.stop = stop
        self.routes = routes
        self.initialRoute = initialRoute
        self.onSubmitted = onSubmitted
        _route = State(initialValue: initialRoute ?? routes.first ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Report a ghost bus")
                        .font(AppFont.sectionTitle)
                        .foregroundStyle(Theme.ink)
                    Text("A bus on the schedule, not on the street.")
                        .font(AppFont.secondary)
                        .foregroundStyle(Theme.muted)

                    if let session {
                        form(session)
                    } else {
                        SignInForm(session: $session, prompt: "Sign in to report a ghost bus")
                            .card(fill: Color.white)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .navigationTitle("Ghost report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .tint(Theme.link)
    }

    @ViewBuilder
    private func form(_ session: AuthSession) -> some View {
        if sent {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.goodText)
                    .accessibilityHidden(true)
                Text("Thanks — your report helps other riders.")
                    .font(AppFont.rowTitle)
                    .foregroundStyle(Theme.ink)
                Button("Done") { dismiss() }
                    .font(AppFont.body.weight(.semibold))
                    .foregroundStyle(Theme.link)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(fill: Theme.goodBackground)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Route")
                        .font(AppFont.caption)
                        .foregroundStyle(Theme.muted)
                    if routes.count > 1 {
                        Picker("Route", selection: $route) {
                            ForEach(routes, id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.menu)
                    } else {
                        Text(route.isEmpty ? "—" : route)
                            .font(AppFont.body)
                            .foregroundStyle(Theme.ink)
                    }
                    if let stop {
                        Text(stop.name)
                            .font(AppFont.secondary)
                            .foregroundStyle(Theme.muted)
                    }
                }

                Stepper("Waited \(waitMinutes) min", value: $waitMinutes, in: 1...120)
                    .font(AppFont.body)
                    .foregroundStyle(Theme.ink)

                VStack(alignment: .trailing, spacing: 4) {
                    TextField("Anything else? (optional)", text: $note, axis: .vertical)
                        .font(AppFont.body)
                        .padding(12)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .onChange(of: note) {
                            if note.count > 280 { note = String(note.prefix(280)) }
                        }
                    Text("\(note.count)/280")
                        .font(AppFont.tiny)
                        .foregroundStyle(Theme.muted)
                }

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                        .font(AppFont.secondary)
                        .foregroundStyle(Theme.danger)
                }

                Button { submit(session) } label: {
                    HStack(spacing: 8) {
                        if isSending { ProgressView().tint(Color.white) }
                        Text("Submit report").font(AppFont.body.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(Color.white)
                    .background(Theme.ink, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(route.trimmingCharacters(in: .whitespaces).isEmpty || isSending)
                .opacity(route.trimmingCharacters(in: .whitespaces).isEmpty ? 0.45 : 1)
            }
        }
    }

    private func submit(_ session: AuthSession) {
        errorMessage = nil
        isSending = true
        let draft = GhostReportDraft(
            agency: stop?.agency ?? "SF",
            route: route,
            stopId: stop?.id,
            stopName: stop?.name,
            waitMinutes: waitMinutes,
            note: note
        )
        AuthService.validSession(session) { result in
            switch result {
            case .success(let fresh):
                self.session = fresh
                GhostReportService.submit(draft, session: fresh) { submitResult in
                    isSending = false
                    switch submitResult {
                    case .success:
                        sent = true
                        onSubmitted()
                    case .failure(let error):
                        errorMessage = APIError.message(for: error)
                    }
                }
            case .failure:
                isSending = false
                self.session = nil
                errorMessage = "Your session expired. Sign in again."
            }
        }
    }
}
