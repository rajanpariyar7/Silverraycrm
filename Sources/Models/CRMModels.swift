import Foundation

enum UserRole: String, Codable {
    case superAdmin = "SUPER_ADMIN"
    case admin = "ADMIN"
    case salesperson = "SALESPERSON"

    var isAdminOrHigher: Bool {
        self == .superAdmin || self == .admin
    }

    var isSuperAdmin: Bool {
        self == .superAdmin
    }

    var displayLabel: String {
        switch self {
        case .superAdmin: return "Super Admin"
        case .admin: return "Admin"
        case .salesperson: return "Salesperson"
        }
    }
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
    var smtpApiKey: String = ""
    var smtpConfigured: Bool = false
    var enforceAustralianSpamAct: Bool = true
}

enum LeadStage: String, CaseIterable, Codable, Identifiable {
    case newLead = "NEW_LEAD"
    case contacted = "CONTACTED"
    case appraisalBooked = "APPRAISAL_BOOKED"
    case listed = "LISTED"
    case inspection = "INSPECTION"
    case negotiation = "NEGOTIATION"
    case underContract = "UNDER_CONTRACT"
    case settled = "SETTLED"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .newLead: return "New Lead"
        case .contacted: return "Contacted"
        case .appraisalBooked: return "Appraisal"
        case .listed: return "Listed"
        case .inspection: return "Inspection"
        case .negotiation: return "Negotiation"
        case .underContract: return "Contract"
        case .settled: return "Settled"
        }
    }

    var nextStage: LeadStage {
        let all = LeadStage.allCases
        guard let idx = all.firstIndex(of: self), idx + 1 < all.count else { return self }
        return all[idx + 1]
    }
}

enum TaskPriority: String, CaseIterable, Codable, Identifiable {
    case high = "HIGH"
    case medium = "MEDIUM"
    case low = "LOW"
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

struct CRMUser: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let email: String
    let role: UserRole
    let title: String
    var branch: String = "Geebung HQ, QLD"
}

struct ClientRecord: Identifiable, Codable, Hashable {
    let id: String
    var firstName: String
    var lastName: String
    var email: String
    var mobile: String
    var suburb: String
    var state: String
    var postcode: String
    var classification: String
    var interestedProperty: String
    var budgetRange: String
    var assignedSalespersonId: String
    var assignedSalespersonName: String
    var marketingConsent: Bool
    var dateOfBirth: String
    var notes: String = ""

    var fullName: String { "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces) }
}

struct LeadRecord: Identifiable, Codable, Hashable {
    let id: String
    var title: String
    var clientId: String
    var clientName: String
    var propertyAddress: String
    var estimatedValueAud: Int
    var stage: LeadStage
    var assignedSalespersonId: String
    var assignedSalespersonName: String
}

struct CRMTask: Identifiable, Codable, Hashable {
    let id: String
    var title: String
    var clientId: String
    var clientName: String
    var dueDate: String
    var dueTime: String
    var category: String
    var priority: TaskPriority
    var completed: Bool
    var assignedSalespersonId: String
    var assignedSalespersonName: String
}

struct BirthdayReminder: Identifiable, Hashable {
    var id: String { client.id }
    let client: ClientRecord
    let daysUntil: Int
    let nextBirthdayDisplay: String
    let turningAge: Int
}

struct CommunicationLog: Identifiable, Codable, Hashable {
    let id: String
    var clientId: String
    var clientName: String
    var channel: String
    var subject: String
    var summary: String
    var timestamp: String
    var staffName: String
}

struct EmailTemplateModel: Identifiable, Codable, Hashable {
    let id: String
    var name: String
    var category: String
    var subject: String
    var bodyHtml: String
    var imageUrl: String
    var imageLinkUrl: String
    var imageAlt: String
}

struct SMSTemplateModel: Identifiable, Codable, Hashable {
    let id: String
    var name: String
    var category: String
    var messageBody: String
}

enum BulkEmailProvider: String, CaseIterable, Identifiable {
    case brevo = "Brevo SMTP (CRM Relay)"
    case gmail = "Gmail Workspace OAuth"
    case resend = "Resend Bulk API"
    case sendgrid = "SendGrid Mail v3"
    case custom = "Custom Email API"
    var id: String { rawValue }
}

enum BulkSMSProvider: String, CaseIterable, Identifiable {
    case crmRelay = "CRM Verified SMS Relay"
    case twilio = "Twilio SMS"
    case messageMedia = "MessageMedia AU"
    case clickSend = "ClickSend AU"
    case custom = "Custom SMS API"
    var id: String { rawValue }
}

enum StaffRoster {
    static let superAdminEmail = "rajanpariyar.com.np@gmail.com"
    static let canonicalAdminEmail = "aroon.silverray@gmail.com"
    static let superAdminEmails: Set<String> = [
        "rajanpariyar.com.np@gmail.com",
        "aroon.silverray@gmail.com",
        "silverrayrealty@gmail.com",
    ]

    static func isSuperAdminEmail(_ email: String) -> Bool {
        superAdminEmails.contains(email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    static let allStaff: [CRMUser] = [
        CRMUser(id: "user_admin_rajan", name: "Rajan Pariyar", email: superAdminEmail, role: .superAdmin, title: "Super Admin & Principal"),
        CRMUser(id: "user_sales_aroon", name: "Aroon Rajbhandari", email: canonicalAdminEmail, role: .superAdmin, title: "Super Administrator"),
        CRMUser(id: "user_sales_rental", name: "Rental Silver Ray", email: "rental.silverray@gmail.com", role: .salesperson, title: "Property & Rental Consultant"),
        CRMUser(id: "user_sales_marcus", name: "Salesperson Silver Ray", email: "salesperson.silverray@gmail.com", role: .salesperson, title: "Property Sales Consultant"),
        CRMUser(id: "user_sales_nabin", name: "Nabin (REA1)", email: "rea1.silverray@gmail.com", role: .salesperson, title: "Real Estate Agent"),
        CRMUser(id: "user_sales_jatinder", name: "Jatinder (REA)", email: "rea.silverray@gmail.com", role: .salesperson, title: "Real Estate Agent"),
        CRMUser(id: "user_sales_jasprincii", name: "Jasprincii BDM Head", email: "bdmhead.silverray@gmail.com", role: .salesperson, title: "BDM Head & Salesperson"),
        CRMUser(id: "user_sales_silverrayrealty", name: "Silver Ray Realty", email: "silverrayrealty@gmail.com", role: .superAdmin, title: "Super Administrator"),
        CRMUser(id: "user_sales_liam", name: "Salesperson 1", email: "salesperson1.silverray@gmail.com", role: .salesperson, title: "Property Sales Consultant"),
        CRMUser(id: "user_sales_robin", name: "Salesperson 2", email: "salesperson2.silverray@gmail.com", role: .salesperson, title: "Property Sales Consultant"),
        CRMUser(id: "user_sales_ash", name: "Ash BDM", email: "bdm.silverray@gmail.com", role: .salesperson, title: "Business Development Manager"),
        CRMUser(id: "user_sales_sarah", name: "Sales Director", email: "salesdirector.silverray@gmail.com", role: .salesperson, title: "Sales Director"),
    ]

    static func resolveByEmail(_ email: String) -> CRMUser? {
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return allStaff.first { $0.email.lowercased() == normalized }
    }
}

enum DefaultTemplatesCatalog {
    static let emailTemplates: [EmailTemplateModel] = [
        EmailTemplateModel(
            id: "tpl_offer_buy_sell_rent",
            name: "Exclusive Buy, Sell & Rent Offers",
            category: "Offers & Discounts",
            subject: "Exclusive Silver Ray Offer for {{firstName}} — Buy, Sell or Lease",
            bodyHtml: "<p>Hi {{firstName}},</p><p>Save on your next move across North Brisbane & QLD with Silver Ray Realty.</p><p>Warm regards,<br/>{{salespersonName}} — Silver Ray Realty</p>",
            imageUrl: "https://silverray.com.au/wp-content/uploads/offer-banner.jpg",
            imageLinkUrl: "https://silverray.com.au/offers",
            imageAlt: "Silver Ray Realty Property Offers"
        ),
        EmailTemplateModel(
            id: "tpl_new_listings",
            name: "North Brisbane New Listings",
            category: "Listings",
            subject: "Just Listed in Geebung & North Brisbane for {{firstName}}",
            bodyHtml: "<p>Hi {{firstName}},</p><p>Preview our newest residential listings across Geebung, Chermside & North Brisbane before open homes.</p><p>Warm regards,<br/>{{salespersonName}}</p>",
            imageUrl: "https://silverray.com.au/wp-content/uploads/listings-banner.jpg",
            imageLinkUrl: "https://silverray.com.au/listings",
            imageAlt: "Silver Ray Realty New Listings"
        ),
        EmailTemplateModel(
            id: "tpl_birthday_wishes",
            name: "Warm Client Birthday Wishes",
            category: "Birthday",
            subject: "Happy Birthday {{firstName}} from Silver Ray Realty!",
            bodyHtml: "<p>Dear {{firstName}},</p><p>Wishing you a wonderful birthday and year ahead! Thank you for being part of the Silver Ray Realty community.</p><p>Warmest wishes,<br/>{{salespersonName}}</p>",
            imageUrl: "https://silverray.com.au/wp-content/uploads/birthday-banner.jpg",
            imageLinkUrl: "https://silverray.com.au",
            imageAlt: "Happy Birthday from Silver Ray Realty"
        ),
        EmailTemplateModel(
            id: "tpl_festival_greetings",
            name: "Season & Festival Greetings",
            category: "Festival",
            subject: "Warm Festive Wishes {{firstName}} — Silver Ray Realty",
            bodyHtml: "<p>Dear {{firstName}},</p><p>Wishing you and your family health, joy and prosperity this festive season.</p><p>Warm regards,<br/>{{salespersonName}}</p>",
            imageUrl: "https://silverray.com.au/wp-content/uploads/festival-banner.jpg",
            imageLinkUrl: "https://silverray.com.au",
            imageAlt: "Silver Ray Realty Festive Greetings"
        )
    ]

    static let smsTemplates: [SMSTemplateModel] = [
        SMSTemplateModel(id: "sms_buy_offer", name: "Buyers Discount & Pre-Market Offer", category: "Buy Offer", messageBody: "Hi {{firstName}}, Silver Ray Realty has exclusive off-market QLD homes with reduced buyer settlement incentives this month. Call {{salespersonName}} today. Reply STOP to opt out."),
        SMSTemplateModel(id: "sms_sell_offer", name: "Sell With Zero Marketing Package", category: "Sell Offer", messageBody: "Hi {{firstName}}, thinking of selling in Geebung or Brisbane North? List this month with $0 upfront photography & marketing bonus via Silver Ray Realty! Reply STOP to opt out."),
        SMSTemplateModel(id: "sms_rent_offer", name: "Rental Appraisal & Management Offer", category: "Rent Offer", messageBody: "Hi {{firstName}}, landlords: enjoy 2 months fee-free rental management + free rental yield appraisal with Silver Ray Realty. Reply STOP to opt out."),
        SMSTemplateModel(id: "sms_birthday", name: "Birthday Wishes SMS", category: "Birthday", messageBody: "Happy Birthday {{firstName}}! Wishing you health, joy and success from {{salespersonName}} & Silver Ray Realty Australia. Reply STOP to opt out."),
        SMSTemplateModel(id: "sms_dashain", name: "Dashain Festival Greetings", category: "Festival", messageBody: "Happy Vijaya Dashami {{firstName}}! May Goddess Durga bless you & your family with peace & prosperity — Silver Ray Realty. Reply STOP to opt out."),
        SMSTemplateModel(id: "sms_tihar", name: "Tihar / Deepawali Wishes", category: "Festival", messageBody: "Happy Tihar & Deepawali {{firstName}}! Wishing your home light, happiness and prosperity from Silver Ray Realty. Reply STOP to opt out."),
        SMSTemplateModel(id: "sms_christmas", name: "Christmas Greetings", category: "Festival", messageBody: "Merry Christmas {{firstName}}! Wishing you & your family a joyful festive season from Silver Ray Realty QLD. Reply STOP to opt out."),
        SMSTemplateModel(id: "sms_intl_ny", name: "International New Year", category: "New Year", messageBody: "Happy New Year {{firstName}}! Wishing you fresh opportunities & dream homes in the year ahead — Silver Ray Realty. Reply STOP to opt out."),
        SMSTemplateModel(id: "sms_nepali_ny", name: "Nepali New Year (Nawa Barsha)", category: "New Year", messageBody: "Nawa Barsha ko Subhakamana {{firstName}}! Wishing you joy & prosperity this Nepali New Year from Silver Ray Realty. Reply STOP to opt out.")
    ]
}
