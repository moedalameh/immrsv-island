// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

/// The first thing the island shows after who made it: a hello, and what it may do. It stays until you press the button,
/// comes back if you click elsewhere first, and what you leave off stays off.
struct WelcomePage: View {
    static let height: CGFloat = 392
    let model: IslandModel
    let done: () -> Void
    @State private var isIn = false

    var body: some View {
        HStack(spacing: 18) {
            hello.frame(width: 196)
            VStack(spacing: 6) {
                ForEach(Array(Permission.allCases.enumerated()), id: \.element) { i, p in
                    PermissionCard(permission: p).modifier(Arrive(isIn: isIn, order: i + 2))
                }
            }
        }
        .padding(.leading, 14).padding(.trailing, 16).padding(.top, 8).padding(.bottom, 18)
        .frame(height: Self.height)
        .background(alignment: .topLeading) {
            // A warm light behind the hello, like the one behind the logo.
            RadialGradient(colors: [Color(nsColor: Brand.brass).opacity(0.3), .clear], center: .center, startRadius: 0, endRadius: 190)
                .frame(width: 380, height: 380).offset(x: -82, y: -96).opacity(isIn ? 1 : 0).animation(.easeOut(duration: 1.1), value: isIn).allowsHitTesting(false)
        }
        .coordinateSpace(.named("page"))
        .onChange(of: model.showsWelcome, initial: true) { _, on in isIn = on }
        .accessibilityElement(children: .contain).accessibilityLabel("Welcome to Island")
    }

    private var hello: some View {
        VStack(spacing: 0) {
            PetScene(kind: model.settings.pet ?? .leo, place: .room, mood: .hello, isActive: model.showsWelcome, isCentered: true).allowsHitTesting(false)
                .frame(height: 112).accessibilityHidden(true).modifier(Arrive(isIn: isIn, order: 0))
            VStack(spacing: 8) {
                VStack(spacing: 0) {
                    Text("Welcome to").font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                    Text("Island").font(.system(size: 34, weight: .bold, design: .rounded))
                }
                Text("Choose what it may do.\nAll of it is off until you say so.")
                    .font(.system(size: 11.5)).lineSpacing(1.5).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 6).padding(.top, 12).modifier(Arrive(isIn: isIn, order: 1))
            Spacer(minLength: 12)
            VStack(spacing: 9) {
                Button(action: done) {
                    Text("Get started").font(.system(size: 13, weight: .semibold)).foregroundStyle(.black).frame(maxWidth: .infinity).frame(height: 36).background(.white, in: .capsule)
                }
                .buttonStyle(IslandButtonStyle(radius: 18))
                Text("Island asks GitHub once a day if there\nis an update. Change it all in Settings.").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)).multilineTextAlignment(.center).fixedSize()
            }
            .modifier(Arrive(isIn: isIn, order: 7))
        }
    }
}

/// One thing after the other, so the eye knows where to start.
private struct Arrive: ViewModifier {
    let isIn: Bool
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.opacity(isIn ? 1 : 0).offset(y: isIn || still ? 0 : 16)
            .animation(isIn ? .spring(response: 0.5, dampingFraction: 0.82).delay(0.12 + Double(order) * 0.06) : nil, value: isIn)
    }
}

/// The whole card is the switch.
private struct PermissionCard: View {
    let permission: Permission
    @State private var hovering = false
    var body: some View {
        let on = permission.isOn
        let error = permission == .login ? Settings.shared.launchError : nil
        Button { withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) { on.wrappedValue.toggle() } } label: {
            HStack(spacing: 11) {
                Image(systemName: permission.icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(on.wrappedValue ? .white : permission.tint)
                    .frame(width: 32, height: 32).background(permission.tint.opacity(on.wrappedValue ? 1 : 0.18), in: .rect(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(permission.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                    Text(error ?? permission.brief).font(.system(size: 10.5)).foregroundStyle(error == nil ? .white.opacity(0.6) : .red)
                        .lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)
                IslandSwitch(isOn: on.wrappedValue)
            }
            .padding(.horizontal, 11).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white.opacity(hovering ? 0.12 : on.wrappedValue ? 0.09 : 0.055), in: .rect(cornerRadius: 16, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain).onHover { hovering = $0 }.animation(.easeOut(duration: 0.12), value: hovering)
        .accessibilityLabel("\(permission.title). \(permission.detail)").accessibilityValue(on.wrappedValue ? "On" : "Off").accessibilityAddTraits(.isToggle)
    }
}

/// The system's own switch looks switched off in a window that is never in front, which the island never is.
struct IslandSwitch: View {
    let isOn: Bool
    var body: some View {
        Capsule().fill(isOn ? Color.green : .white.opacity(0.2)).frame(width: 36, height: 21)
            .overlay(alignment: isOn ? .trailing : .leading) { Circle().fill(.white).padding(2).shadow(color: .black.opacity(0.25), radius: 1, y: 0.5) }
    }
}
