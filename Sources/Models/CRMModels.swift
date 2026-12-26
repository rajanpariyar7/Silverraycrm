import Foundation

enum UserRole: String, Codable, Equatable {
    case superAdmin = "SUPER_ADMIN"
    case admin = "ADMIN"
    case salesperson = "SALESPERSON"

    var displayLabel: String {
        switch self {
        case .superAdmin: return "SUPER ADMIN"
        case .admin: return "ADMIN"
        case .salesperson: return "SALESPERSON"
        }
    }

    var isAdminOrHigher: Bool {
        self == .superAdmin || self == .admin
    }

    var isSuperAdmin: Bool {
        self == .superAdmin
    }

    static func fromRaw(_ raw: String?) -> UserRole? {
        guard let normalized = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
              !normalized.isEmpty else { return nil }
        return UserRole(rawValue: normalized)
    }
}

struct CrmUser: Identifiable, Equatable {
    var id: String { uid }
    let uid: String
    let name: String
    let email: String
    let role: UserRole
    let status: String
    var title: String = ""
    var branch: String = "Geebung HQ, QLD"
    var phone: String = ""
}

struct CrmClient: Identifiable, Equatable, Hashable {
    var id: String = ""
    var firstName: String = ""
    var lastName: String = ""
    var fullName: String = ""
    var email: String = ""
    var mobile: String = ""
    var altPhone: String = ""
    var dateOfBirth: String = ""
    var birthdayReminderEnabled: Bool = true
    var suburb: String = ""
    var state: String = "QLD"
    var postcode: String = ""
    var classification: String = "Buyer"
    var status: String = "Active"
    var priority: String = "Medium"
    var interestedProperty: String = ""
    var budgetRange: String = ""
    var notes: String = ""
    var assignedSalespersonId: String = ""
    var assignedSalespersonName: String = ""
    var marketingConsent: Bool = true
    var emailSubscriptionStatus: String = "Subscribed"
}

struct EmailTemplate: Identifiable, Equatable, Hashable {
    var id: String = ""
    var name: String = ""
    var category: String = "Custom Templates"
    var subject: String = ""
    var body: String = ""
    var imageUrl: String = ""
    var isMarketing: Bool = true
    var status: String = "Active"
}

struct SmsTemplate: Identifiable, Equatable, Hashable {
    var id: String = ""
    var name: String = ""
    var category: String = "Custom Templates"
    var message: String = ""
    var isMarketing: Bool = true
    var status: String = "Active"
}

struct CrmEmailSettings: Equatable {
    var companyName: String = "Silver Ray Realty Pty Ltd"
    var emailProvider: String = "Brevo"
    var senderName: String = "Silver Ray Realty Australia"
    var senderEmail: String = "noreply@updates.silverray.com.au"
    var replyToEmail: String = "info@silverray.com.au"
    var smtpHost: String = "smtp-relay.brevo.com"
    var smtpPort: Int = 587
    var smtpSecure: Bool = false
    var smtpUser: String = "c52c87001@smtp-brevo.com"
    var smtpConfigured: Bool = false
    var enforceAustralianSpamAct: Bool = true
    var apiBaseUrl: String = ""
    var hasBrevoApiKey: Bool = false
    var hasSmtpPassword: Bool = false
}

struct StoredBrevoSecrets: Equatable {
    var brevoApiKey: String = ""
    var smtpPassword: String = ""
    var apiBaseUrl: String = ""
}

struct CanonicalStaffEntry {
    let canonicalUid: String
    let name: String
    let email: String
    let role: UserRole
    let title: String
    let branch: String
    let phone: String
}

enum CanonicalRoster {
    static let superAdminEmail = "rajanpariyar.com.np@gmail.com"
    static let canonicalAdminEmail = "aroon.silverray@gmail.com"

    static let entries: [CanonicalStaffEntry] = [
        CanonicalStaffEntry(
            canonicalUid: "user_admin_rajan",
            name: "Rajan Pariyar",
            email: superAdminEmail,
            role: .superAdmin,
            title: "Super Admin & Principal",
            branch: "Geebung HQ, QLD",
            phone: "+61 400 100 001"
        ),
        CanonicalStaffEntry(
            canonicalUid: "user_sales_aroon",
            name: "Aroon Rajbhandari",
            email: canonicalAdminEmail,
            role: .admin,
            title: "CRM Administrator",
            branch: "Geebung HQ, QLD",
            phone: "+61 400 100 012"
        ),
        CanonicalStaffEntry(canonicalUid: "user_sales_rental", name: "Rental Silver Ray", email: "rental.silverray@gmail.com", role: .salesperson, title: "Property & Rental Consultant", branch: "Geebung HQ, QLD", phone: "+61 400 100 002"),
        CanonicalStaffEntry(canonicalUid: "user_sales_marcus", name: "Salesperson Silver Ray", email: "salesperson.silverray@gmail.com", role: .salesperson, title: "Property Sales Consultant", branch: "Geebung HQ, QLD", phone: "+61 400 100 003"),
        CanonicalStaffEntry(canonicalUid: "user_sales_nabin", name: "Nabin (REA1)", email: "rea1.silverray@gmail.com", role: .salesperson, title: "Real Estate Agent", branch: "Geebung HQ, QLD", phone: "+61 400 100 004"),
        CanonicalStaffEntry(canonicalUid: "user_sales_jatinder", name: "Jatinder (REA)", email: "rea.silverray@gmail.com", role: .salesperson, title: "Real Estate Agent", branch: "Geebung HQ, QLD", phone: "+61 400 100 005"),
        CanonicalStaffEntry(canonicalUid: "user_sales_jasprincii", name: "Jasprincii BDM Head", email: "bdmhead.silverray@gmail.com", role: .salesperson, title: "BDM Head & Salesperson", branch: "Geebung HQ, QLD", phone: "+61 400 100 006"),
        CanonicalStaffEntry(canonicalUid: "user_sales_silverrayrealty", name: "Silver Ray Realty Team", email: "silverrayrealty@gmail.com", role: .salesperson, title: "Property Sales Consultant", branch: "Geebung HQ, QLD", phone: "+61 400 100 007"),
        CanonicalStaffEntry(canonicalUid: "user_sales_liam", name: "Salesperson 1", email: "salesperson1.silverray@gmail.com", role: .salesperson, title: "Property Sales Consultant", branch: "Geebung HQ, QLD", phone: "+61 400 100 008"),
        CanonicalStaffEntry(canonicalUid: "user_sales_robin", name: "Salesperson 2", email: "salesperson2.silverray@gmail.com", role: .salesperson, title: "Property Sales Consultant", branch: "Geebung HQ, QLD", phone: "+61 400 100 009"),
        CanonicalStaffEntry(canonicalUid: "user_sales_ash", name: "Ash BDM", email: "bdm.silverray@gmail.com", role: .salesperson, title: "Business Development Manager", branch: "Geebung HQ, QLD", phone: "+61 400 100 010"),
        CanonicalStaffEntry(canonicalUid: "user_sales_sarah", name: "Sales Director", email: "salesdirector.silverray@gmail.com", role: .salesperson, title: "Sales Director", branch: "Geebung HQ, QLD", phone: "+61 400 100 011")
    ]

    static func findByEmail(_ email: String?) -> CanonicalStaffEntry? {
        guard let norm = email?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !norm.isEmpty else { return nil }
        return entries.first { $0.email == norm }
    }
}
