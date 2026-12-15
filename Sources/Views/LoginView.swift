import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var vm: CRMViewModel
    @State private var email = ""
    @State private var password = ""
    @State private var showPassword = false

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(
                    colors: [SilverRayTheme.inkBlack, SilverRayTheme.inkTeal],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        Spacer(minLength: 36)

                        VStack(spacing: 18) {
                            Image("SilverRayLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(height: 64)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(SilverRayTheme.borderMint, lineWidth: 1)
                                )

                            VStack(spacing: 4) {
                                Text("Sign in to Silver Ray CRM")
                                    .font(.title3.bold())
                                    .foregroundStyle(SilverRayTheme.inkBlack)
                                Text("Enter your account credentials to continue")
                                    .font(.subheadline)
                                    .foregroundStyle(SilverRayTheme.textMuted)
                            }

                            if let err = vm.errorMessage {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "exclamationmark.circle.fill")
                                        .foregroundStyle(.red)
                                    Text(err)
                                        .font(.caption)
                                        .foregroundStyle(Color(red: 0.6, green: 0.1, blue: 0.1))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.red.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }

                            if !vm.statusMessage.isEmpty {
                                Text(vm.statusMessage)
                                    .font(.caption)
                                    .foregroundStyle(SilverRayTheme.deepTeal)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(SilverRayTheme.aquaSoft)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }

                            VStack(alignment: .leading, spacing: 12) {
                                Text("Email Address")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(SilverRayTheme.inkBlack)
                                TextField("name@silverray.com.au", text: $email)
                                    .textInputAutocapitalization(.never)
                                    .keyboardType(.emailAddress)
                                    .autocorrectionDisabled()
                                    .padding(12)
                                    .background(SilverRayTheme.surfaceMint)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(SilverRayTheme.borderMint, lineWidth: 1)
                                    )

                                HStack {
                                    Text("Password")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(SilverRayTheme.inkBlack)
                                    Spacer()
                                    Button("Forgot password?") {
                                        Task { await vm.sendPasswordReset(email: email) }
                                    }
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(SilverRayTheme.deepTeal)
                                }

                                HStack {
                                    Group {
                                        if showPassword {
                                            TextField("Enter your password", text: $password)
                                        } else {
                                            SecureField("Enter your password", text: $password)
                                        }
                                    }
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()

                                    Button {
                                        showPassword.toggle()
                                    } label: {
                                        Image(systemName: showPassword ? "eye.slash" : "eye")
                                            .foregroundStyle(SilverRayTheme.textMuted)
                                    }
                                }
                                .padding(12)
                                .background(SilverRayTheme.surfaceMint)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(SilverRayTheme.borderMint, lineWidth: 1)
                                )
                            }

                            Button {
                                Task { await vm.signIn(email: email, password: password) }
                            } label: {
                                HStack {
                                    if vm.isLoading {
                                        ProgressView().tint(SilverRayTheme.aquaMint)
                                    }
                                    Text(vm.isLoading ? "Signing In..." : "Sign In")
                                        .fontWeight(.semibold)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(SilverRayTheme.inkBlack)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .disabled(email.isEmpty || password.isEmpty || vm.isLoading)
                        }
                        .padding(24)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .shadow(color: .black.opacity(0.25), radius: 18, y: 10)

                        Text("Silver Ray Realty · Geebung, QLD")
                            .font(.caption)
                            .foregroundStyle(SilverRayTheme.aquaMint.opacity(0.85))
                    }
                    .padding()
                }
            }
        }
    }
}
