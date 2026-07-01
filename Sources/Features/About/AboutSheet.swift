import SwiftUI

/// External links surfaced in the About sheet and App Store listing.
/// Hosted on GitHub Pages (repo wstaempfli/scooter-scouter-site). TODO before
/// submission: drop the dedicated support email into the support page.
enum AppLinks {
    static let privacyPolicy = URL(string: "https://wstaempfli.github.io/scooter-scouter-site/privacy.html")!
    static let support = URL(string: "https://wstaempfli.github.io/scooter-scouter-site/support.html")!
    /// Public source repository (open source, MIT).
    static let sourceCode = URL(string: "https://github.com/wstaempfli/scooter-scouter")!
}

/// About / attribution / legal sheet. Carries the open-data attribution required
/// by the data licences and the operator trademark disclaimer (see
/// AppStore/LICENSING_BRIEF.md), plus the privacy-policy and support links.
struct AboutSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                header

                Section("Data & attribution") {
                    para("Vehicle and station data: “Shared mobility — locations and availability” (GBFS), Swiss Federal Office of Energy (SFOE), via the Open Data Platform Mobility Switzerland (opentransportdata.swiss). Used under “Open use — must provide the source.”")
                    para("Live battery and range data via MobiData-BW (api.mobidata-bw.de) and the operators’ public GBFS feeds.")
                }

                Section("Operators") {
                    para("Operator names and brand colours — Lime, Voi, Bolt, Bird, Dott, nextbike, Donkey Republic, PubliBike/Velospot, carvelo and others — are trademarks of their respective owners. Scooter Scouter is an independent app and is not affiliated with, endorsed by, or operated by any of them.")
                }

                Section("Maps") {
                    para("Maps © Apple. Map data from Apple Maps and its data providers.")
                }

                Section("Legal") {
                    Link(destination: AppLinks.privacyPolicy) {
                        Label("Privacy Policy", systemImage: "hand.raised")
                    }
                    Link(destination: AppLinks.support) {
                        Label("Support", systemImage: "questionmark.circle")
                    }
                }

                Section("Open source") {
                    Link(destination: AppLinks.sourceCode) {
                        Label("Source code on GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    para("Scooter Scouter is open source under the MIT license.")
                }

                Section {
                    Text("Scooter Scouter \(Self.version)")
                        .font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var header: some View {
        Section {
            VStack(spacing: 10) {
                Image("BrandMark")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: 76, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
                Text("Scooter Scouter").font(.title3.weight(.semibold))
                Text("Every shared scooter & e-bike in Switzerland, on one map.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowBackground(Color.clear)
        }
    }

    private func para(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary)
    }

    private static var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "v\(v) (\(b))"
    }
}
