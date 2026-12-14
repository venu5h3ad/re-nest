//
//  HomeMenuView.swift
//  reNest
//
//  The home's menu from the old app: a plain list of rows, each with a round light-blue icon.
//  Only rows that mean something in reNest are here.
//

import SwiftUI

struct HomeMenuView: View {
    @Environment(SecureStore.self) private var secure
    @AppStorage("setupComplete") private var setupComplete = false

    @State private var showProducts = false
    @State private var showAddProduct = false
    @State private var showLocation = false

    @AppStorage("homeName") private var storedName = ""
    private var homeName: String { secure.config?.homeName ?? (storedName.isEmpty ? "My Home" : storedName) }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                group {
                    Button { showProducts = true } label: { accountLabel }
                        .buttonStyle(.plain)
                    divider
                    NavigationLink {
                        LegalView()
                    } label: {
                        rowLabel("hammer.fill", "Legal")
                    }
                    .buttonStyle(.plain)
                }
                group {
                    row("location.fill", "Home name and location") { showLocation = true }
                    divider
                    row("plus", "Add product") { showAddProduct = true }
                    divider
                    row("arrow.counterclockwise", "Run setup again") { setupComplete = false }
                }
            }
            .padding(.top, 24)
        }
        .background(NestTheme.listBackground.ignoresSafeArea())
        .navigationTitle(homeName)
        .navigationBarTitleDisplayMode(.inline)
        .nestBlueBar(NestTheme.navGray)
        .sheet(isPresented: $showProducts) { SettingsView() }
        .sheet(isPresented: $showLocation) { HomeLocationView() }
        .fullScreenCover(isPresented: $showAddProduct) {
            SetupFlowView(startAtProducts: true) { showAddProduct = false }
        }
    }

    // MARK: Pieces

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0, content: content)
            .background(.white)
            .overlay(alignment: .top) { Rectangle().fill(NestTheme.rowLine).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(NestTheme.rowLine).frame(height: 1) }
    }

    private var divider: some View {
        Rectangle().fill(NestTheme.rowLine).frame(height: 1).padding(.leading, 72)
    }

    /// The first row: who you are, with a bigger round avatar like the original.
    private var accountLabel: some View {
        HStack(spacing: 16) {
            Text("re")
                .font(.nest(22, .medium))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(LinearGradient(colors: [Color(hex: 0x3E4A44), Color(hex: 0x1F2622)], startPoint: .top, endPoint: .bottom)))
            Text("Account")
                .font(.nest(18))
                .foregroundStyle(Color(hex: 0x3F4150))
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(hex: 0xB5BBC4))
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .contentShape(Rectangle())
    }

    private func row(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(symbol, title) }
            .buttonStyle(.plain)
    }

    private func rowLabel(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(NestTheme.iconDisc))
            Text(title)
                .font(.nest(18))
                .foregroundStyle(Color(hex: 0x3F4150))
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(hex: 0xB5BBC4))
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .contentShape(Rectangle())
    }
}

private struct LegalView: View {
    var body: some View {
        ScrollView {
            Text("reNest is an unofficial app and isn't affiliated with Google or Nest. It controls your own hardware through servers you run: NoLongerEvil for Gen 1/2 thermostats, Nest Accfactory's Google Home sign-in for cameras, and nest-secure-resurrection for Nest Secure. Those are community projects with no warranty, and none of this is a certified alarm system. Keep working smoke and CO alarms.\n\nThe direct camera connection is a port of the camera logic in homebridge-nest-accfactory, which is Apache-2.0 licensed.")
                .font(.nest(16))
                .foregroundStyle(Color(hex: 0x3F4150))
                .padding(20)
        }
        .background(.white)
        .navigationTitle("Legal")
        .navigationBarTitleDisplayMode(.inline)
        .nestBlueBar()
    }
}
