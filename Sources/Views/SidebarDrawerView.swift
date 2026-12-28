import SwiftUI

struct SidebarDrawerView: View {
    let user: CrmUser
    let activeDestination: CRMMenuDestination
    let onSelect: (CRMMenuDestination) -> Void
    let onClose: () -> Void
    let onSignOut: () -> Void

    private var menuItems: [CRMMenuDestination] {
        CRMMenuDestination.visibleMenuItems(for: user.role)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                HStack {
                    Image("SilverRayLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 38)
                        .accessibilityLabel("Silver Ray Realty")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white.opacity(0.82))
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.1))
                        .clipShape(Circle())
                }
                .accessibilityLabel("Close menu")
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 12)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(menuItems) { item in
                        let selected = item == activeDestination
                        Button {
                            onSelect(item)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: item.systemImage)
                                    .font(.system(size: 16, weight: .medium))
                                    .frame(width: 22)
                                Text(item.title)
                                    .font(.subheadline.weight(selected ? .semibold : .medium))
                                    .lineLimit(1)
                                Spacer()
                            }
                            .foregroundColor(selected ? BrandTheme.slateInk : Color.white.opacity(0.88))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .background(selected ? BrandTheme.aquaPill : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }

            Divider()
                .overlay(Color.white.opacity(0.12))
                .padding(.horizontal, 12)

            VStack(alignment: .leading, spacing: 10) {
                Button(action: onSignOut) {
                    HStack {
                        Text("Logout (\(user.firstName))")
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Color(hex: 0xFB7185))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.14), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 2) {
                    Text("silverray.com.au · QLD 4034")
                        .font(.caption.weight(.medium))
                        .foregroundColor(.white.opacity(0.75))
                    Text("Timezone: Australia/Brisbane")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.55))
                    Text("Spam Act 2003 Compliant")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.55))
                }
                .padding(.horizontal, 4)
            }
            .padding(14)
        }
        .frame(width: 280)
        .frame(maxHeight: .infinity)
        .background(BrandTheme.slateInk.ignoresSafeArea(edges: .vertical))
    }
}
