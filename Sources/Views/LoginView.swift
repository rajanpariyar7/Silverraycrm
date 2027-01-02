import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var vm: CRMViewModel
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var showPassword: Bool = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Spacer(minLength: 24)

                Image("SilverRayLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 170, height: 74)
                    .accessibilityLabel("Silver Ray Realty")

                Text("Silver Ray Realty")
                    .font(.title2.weight(.bold))
                    .foregroundColor(BrandTheme.slateInk)

                Text("Login")
                    .font(.headline.weight(.semibold))
                    .foregroundColor(BrandTheme.tealDeep)

                VStack(spacing: 12) {
                    if let error = vm.errorMessage, !error.isEmpty {
                        Text(error)
                            .font(.footnote)
                            .foregroundColor(BrandTheme.errorCrimson)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(BrandTheme.errorContainer)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    if let status = vm.statusBanner, !status.isEmpty {
                        Text(status)
                            .font(.footnote)
                            .foregroundColor(BrandTheme.emeraldAccent)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(BrandTheme.successContainer)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    TextField("", text: $email, prompt: Text("Email Address").foregroundColor(BrandTheme.slateMuted))
                        .foregroundColor(BrandTheme.slateInk)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(BrandTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(BrandTheme.mintBorder, lineWidth: 1)
                        )

                    HStack {
                        Group {
                            if showPassword {
                                TextField("", text: $password, prompt: Text("Password").foregroundColor(BrandTheme.slateMuted))
                            } else {
                                SecureField("", text: $password, prompt: Text("Password").foregroundColor(BrandTheme.slateMuted))
                            }
                        }
                        .foregroundColor(BrandTheme.slateInk)
                        .textContentType(.password)

                        Button {
                            showPassword.toggle()
                        } label: {
                            Image(systemName: showPassword ? "eye.slash" : "eye")
                                .foregroundColor(BrandTheme.slateMuted)
                        }
                        .accessibilityLabel(showPassword ? "Hide password" : "Show password")
                    }
                    .padding(12)
                    .background(BrandTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(BrandTheme.mintBorder, lineWidth: 1)
                    )

                    HStack {
                        Spacer()
                        Button("Forgot Password?") {
                            vm.sendPasswordReset(email)
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(BrandTheme.tealDeep)
                        .disabled(vm.isLoading)
                    }

                    Button {
                        vm.signInWithEmail(email, password)
                    } label: {
                        HStack {
                            if vm.isLoading {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("Login")
                                    .fontWeight(.semibold)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(BrandTheme.tealPrimary)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .disabled(vm.isLoading)

                    Text("or")
                        .font(.footnote)
                        .foregroundColor(BrandTheme.slateMuted)

                    Button {
                        vm.signInWithGoogle()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "g.circle.fill")
                                .font(.title3)
                                .foregroundColor(BrandTheme.tealDeep)
                            Text("Sign in with Google")
                                .fontWeight(.semibold)
                                .foregroundColor(BrandTheme.slateInk)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(BrandTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(BrandTheme.mintBorder, lineWidth: 1)
                        )
                    }
                    .disabled(vm.isLoading)
                }
                .padding(20)
                .background(BrandTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(BrandTheme.mintBorder, lineWidth: 1)
                )
                .frame(maxWidth: 480)

                Text("Authorized Silver Ray Realty staff account required.")
                    .font(.caption)
                    .foregroundColor(BrandTheme.slateMuted)
                    .multilineTextAlignment(.center)
            }
            .padding(20)
        }
        .background(BrandTheme.backdropGradient.ignoresSafeArea())
    }
}
