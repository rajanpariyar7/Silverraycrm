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

enum CRMMenuDestination: String, CaseIterable, Identifiable {
    case dashboard
    case clients
    case leads
    case tasks
    case birthdays
    case sendEmail
    case emailTemplates
    case emailCampaigns
    case history
    case reports
    case bulkSms
    case birthdayEmails
    case salespeople
    case emailSettings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .clients: return "Clients"
        case .leads: return "Leads"
        case .tasks: return "My Tasks"
        case .birthdays: return "Birthdays"
        case .sendEmail: return "Send Email"
        case .emailTemplates: return "Email Templates"
        case .emailCampaigns: return "Email Campaigns"
        case .history: return "Communication History"
        case .reports: return "Reports"
        case .bulkSms: return "Bulk SMS & Offers"
        case .birthdayEmails: return "Birthday Emails"
        case .salespeople: return "Salespeople"
        case .emailSettings: return "Email & SMTP Settings"
        }
    }

    var bottomBarTitle: String {
        switch self {
        case .dashboard: return "Home"
        case .clients: return "Clients"
        case .leads: return "Pipeline"
        case .tasks: return "Tasks"
        case .sendEmail: return "Send Email"
        default: return title
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: return "square.grid.2x2"
        case .clients: return "person.2"
        case .leads: return "chart.bar.xaxis"
        case .tasks: return "checkmark.square"
        case .birthdays: return "gift"
        case .sendEmail: return "envelope"
        case .emailTemplates: return "doc.text"
        case .emailCampaigns: return "paperplane"
        case .history: return "clock.arrow.circlepath"
        case .reports: return "chart.bar"
        case .bulkSms: return "bubble.left"
        case .birthdayEmails: return "envelope.badge"
        case .salespeople: return "person.3"
        case .emailSettings: return "gearshape"
        }
    }

    static var bottomBarTabs: [CRMMenuDestination] {
        [.dashboard, .clients, .leads, .tasks, .sendEmail]
    }

    static func visibleMenuItems(for role: UserRole) -> [CRMMenuDestination] {
        allCases.filter { item in
            switch item {
            case .bulkSms, .birthdayEmails, .emailSettings:
                return role.isSuperAdmin
            case .salespeople:
                return role.isAdminOrHigher
            default:
                return true
            }
        }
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

    var firstName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.split(separator: " ").first.map(String.init) ?? trimmed
    }

    var initials: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0).uppercased() } ?? "S"
    }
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
    var suppressed: Bool = false
}

struct CrmLead: Identifiable, Equatable {
    var id: String = ""
    var clientId: String = ""
    var clientName: String = ""
    var title: String = ""
    var stage: String = "New"
    var status: String = "Active"
    var propertyInterest: String = ""
    var estimatedValue: String = ""
    var assignedSalespersonId: String = ""
    var assignedSalespersonName: String = ""
    var updatedAt: String = ""
}

struct CrmTask: Identifiable, Equatable {
    var id: String = ""
    var title: String = ""
    var description: String = ""
    var clientId: String = ""
    var clientName: String = ""
    var dueDate: String = ""
    var priority: String = "Medium"
    var status: String = "Open"
    var assignedSalespersonId: String = ""
    var assignedSalespersonName: String = ""
}

struct CrmEmailLog: Identifiable, Equatable {
    var id: String = ""
    var batchId: String = ""
    var clientId: String = ""
    var clientName: String = ""
    var recipientEmail: String = ""
    var subject: String = ""
    var provider: String = "Brevo"
    var status: String = "sent"
    var senderUid: String = ""
    var senderName: String = ""
    var assignedSalespersonId: String = ""
    var reason: String = ""
    var error: String = ""
    var timestamp: String = ""
    var timestampEpochMs: TimeInterval = 0
}

struct ExternalEmailRecipient: Identifiable, Equatable, Hashable {
    var id: String { email }
    let email: String
    let displayName: String

    var firstName: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed.split(separator: " ").first.map(String.init) ?? trimmed
        }
        let local = email.split(separator: "@").first.map(String.init) ?? "Valued Client"
        let cleaned = local.replacingOccurrences(of: "[._+-]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let first = cleaned.split(separator: " ").first.map(String.init) ?? "Valued Client"
        return first.prefix(1).uppercased() + first.dropFirst()
    }
}

struct SkippedRecipient: Equatable {
    let email: String
    let displayName: String
    let reason: String
}

struct EmailBatchPlan: Equatable {
    let eligibleClients: [CrmClient]
    let eligibleExternal: [ExternalEmailRecipient]
    let skipped: [SkippedRecipient]
    let totalAcceptedCount: Int
    let truncatedByCapCount: Int
}

struct EmailDispatchOutcome: Equatable {
    let sentCount: Int
    let failedCount: Int
    let skippedCount: Int
    let message: String
    let skipReasons: [String]

    var isAllSkippedWarning: Bool {
        sentCount == 0 && skippedCount > 0
    }
}

struct SmsCampaign: Identifiable, Equatable {
    var id: String = ""
    var name: String = ""
    var message: String = ""
    var status: String = "Completed"
    var createdAt: String = ""
}

struct BirthdayEmailConfig: Equatable {
    var enabled: Bool = false
    var subject: String = "Happy Birthday from Silver Ray Realty!"
    var senderName: String = "Silver Ray Realty Australia"
    var senderEmail: String = "noreply@updates.silverray.com.au"
    var provider: String = "Brevo"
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
    var companyAddress: String = "Shop 2, 347 Newman Road, Geebung QLD 4034"
    var companyPhone: String = "(07) 35446165"
    var companyEmail: String = "info@silverray.com.au"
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
    var storedKeyMasked: String = ""
    var storedKeyType: String = ""
    var storedKeySource: String = ""
    var lastSyncedAt: String = ""
    var hideRemainingEmailQuota: Bool = true
    var emailSignatureHtml: String = ""
    var emailSignatureEnabled: Bool = true
}

struct StoredBrevoSecrets: Equatable {
    var brevoApiKey: String = ""
    var smtpPassword: String = ""
    var apiBaseUrl: String = ""
    var sourceDoc: String = ""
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
    static let agencySuperAdminEmail = "silverrayrealty@gmail.com"

    static let superAdminEmails: Set<String> = [
        superAdminEmail,
        canonicalAdminEmail,
        agencySuperAdminEmail
    ]

    static func isSuperAdminEmail(_ email: String?) -> Bool {
        guard let norm = email?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !norm.isEmpty else { return false }
        return superAdminEmails.contains(norm)
    }

    static let entries: [CanonicalStaffEntry] = [
        CanonicalStaffEntry(
            canonicalUid: "user_admin_rajan",
            name: "Rajan Pariyar",
            email: superAdminEmail,
            role: .superAdmin,
            title: "Super Admin & Principal",
            branch: "Geebung HQ, QLD",
            phone: "(07) 35446165"
        ),
        CanonicalStaffEntry(
            canonicalUid: "user_sales_aroon",
            name: "Aroon Rajbhandari",
            email: canonicalAdminEmail,
            role: .superAdmin,
            title: "Super Admin",
            branch: "Geebung HQ, QLD",
            phone: "(07) 35446165"
        ),
        CanonicalStaffEntry(
            canonicalUid: "user_sales_silverrayrealty",
            name: "Silver Ray Realty Team",
            email: agencySuperAdminEmail,
            role: .superAdmin,
            title: "Super Admin",
            branch: "Geebung HQ, QLD",
            phone: "(07) 35446165"
        ),
        CanonicalStaffEntry(canonicalUid: "user_sales_rental", name: "Rental Silver Ray", email: "rental.silverray@gmail.com", role: .salesperson, title: "Property & Rental Consultant", branch: "Geebung HQ, QLD", phone: "+61 400 100 002"),
        CanonicalStaffEntry(canonicalUid: "user_sales_marcus", name: "Salesperson Silver Ray", email: "salesperson.silverray@gmail.com", role: .salesperson, title: "Property Sales Consultant", branch: "Geebung HQ, QLD", phone: "+61 400 100 003"),
        CanonicalStaffEntry(canonicalUid: "user_sales_nabin", name: "Nabin (REA1)", email: "rea1.silverray@gmail.com", role: .salesperson, title: "Real Estate Agent", branch: "Geebung HQ, QLD", phone: "+61 400 100 004"),
        CanonicalStaffEntry(canonicalUid: "user_sales_jatinder", name: "Jatinder (REA)", email: "rea.silverray@gmail.com", role: .salesperson, title: "Real Estate Agent", branch: "Geebung HQ, QLD", phone: "+61 400 100 005"),
        CanonicalStaffEntry(canonicalUid: "user_sales_jasprincii", name: "Jasprincii BDM Head", email: "bdmhead.silverray@gmail.com", role: .salesperson, title: "BDM Head & Salesperson", branch: "Geebung HQ, QLD", phone: "+61 400 100 006"),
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
