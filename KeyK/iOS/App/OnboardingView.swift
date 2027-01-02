import SwiftUI

private let onboardingDefaults = UserDefaults(suiteName: AppFlavor.appGroup)

struct OnboardingView: View {
    let keyboardEnabled: Bool
    let onClose: () -> Void

    @State private var profile: OnboardingProfile?

    init(start: OnboardingFlow.Screen, keyboardEnabled: Bool, onClose: @escaping () -> Void) {
        self.keyboardEnabled = keyboardEnabled
        self.onClose = onClose
        _profile = State(initialValue: onboardingDefaults?.string(forKey: OnboardingFlow.profileKey)
            .flatMap(OnboardingProfile.init(rawValue:)))
    }

    var body: some View {
        NavigationStack {
            OnboardingChooseScreen(selected: profile, onPick: pick)
                .background(Color(.systemGroupedBackground).ignoresSafeArea())
                .toolbar { Button(L("Bỏ qua")) { finish() } }
                .tint(accentBlue)
        }
        .interactiveDismissDisabled()
    }

    private func pick(_ p: OnboardingProfile) {
        OnboardingSettings.apply(p, to: onboardingDefaults)
        profile = p
        finish()
    }

    private func finish() {
        OnboardingFlow.finish(onboardingDefaults)
        onClose()
    }
}

struct OnboardingChooseScreen: View {
    var selected: OnboardingProfile?
    let onPick: (OnboardingProfile) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Bạn thường gõ thế nào?"))
                    .font(.largeTitle.bold())
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("Chọn một, đổi lại lúc nào cũng được."))
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 6)
                ForEach(OnboardingProfile.allCases, id: \.self) { p in
                    Button { onPick(p) } label: { card(p) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }

    private func card(_ p: OnboardingProfile) -> some View {
        HStack(alignment: .center, spacing: 14) {
            ProfileBadge(profile: p)
            VStack(alignment: .leading, spacing: 4) {
                Text(L(p.titleKey)).font(.headline).foregroundStyle(.primary)
                Text("“\(p.example)”").font(.subheadline).italic().foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Image(systemName: selected == p ? "checkmark.circle.fill" : "chevron.right")
                .font(selected == p ? .title3 : .footnote.weight(.semibold))
                .foregroundStyle(selected == p ? AnyShapeStyle(accentBlue) : AnyShapeStyle(.tertiary))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 22)
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(selected == p ? accentBlue : Color.primary.opacity(0.06), lineWidth: selected == p ? 2 : 0.5))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected == p ? [.isButton, .isSelected] : .isButton)
    }
}

struct ProfileBadge: View {
    let profile: OnboardingProfile
    var body: some View {
        Text(profile == .vi ? "VI" : profile == .mixed ? "VI+EN" : "EN")
            .font(.system(size: profile == .mixed ? 11 : 15, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 46, height: 46)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(profile == .vi ? Color.red.opacity(0.85) : profile == .mixed ? Color.teal : accentBlue))
            .accessibilityHidden(true)
    }
}

struct MixedTypingTipCard: View {
    let onOpen: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "globe")
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.teal))
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Bạn hay gõ trộn Anh/Việt?")).font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(L("Xem nhóm Gõ lẫn tiếng Anh mới") + " ›").font(.footnote)
                        .foregroundStyle(accentBlue)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(L("Đóng"))
        }
        .padding(.vertical, 4)
    }
}
