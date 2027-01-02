import Foundation

enum EmailContentFormatter {
    static let enforcedSenderName = "Silver Ray Realty Australia"
    static let enforcedSenderEmail = "noreply@updates.silverray.com.au"
    static let defaultCompanyName = "Silver Ray Realty Pty Ltd"
    static let defaultCompanyAddress = "Shop 2, 347 Newman Road, Geebung QLD 4034"
    static let defaultCompanyPhone = "(07) 35446165"
    static let defaultCompanyEmail = "info@silverray.com.au"
    static let defaultPublicBaseUrl = "https://silverray.com.au/crm"
    static let maxBatchRecipients = 250

    private static let signatureMarkerAttr = "data-sr-signature=\"true\""
    private static let signatureMarkerComment = "<!-- sr-signature -->"
    private static let footerMarkerAttr = "data-sr-footer=\"true\""

    static func defaultProfessionalSignatureHtml(
        companyName: String = defaultCompanyName,
        companyAddress: String = defaultCompanyAddress,
        companyPhone: String = defaultCompanyPhone,
        companyEmail: String = defaultCompanyEmail
    ) -> String {
        """
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="border-collapse:collapse;margin-top:20px;border-top:2px solid #0d9488;padding-top:14px;font-family:Arial,Helvetica,sans-serif;color:#1e293b;">
          <tr>
            <td style="padding:14px 0 4px 0;">
              <div style="font-size:15px;font-weight:700;color:#0f172a;">{{salespersonName}}</div>
              <div style="font-size:13px;font-weight:600;color:#0d9488;margin-top:2px;">\(escapeHtml(companyName))</div>
              <div style="font-size:12px;color:#475569;margin-top:6px;line-height:1.5;">
                Phone: <a href="tel:\(escapeHtml(companyPhone))" style="color:#0d9488;text-decoration:none;">\(escapeHtml(companyPhone))</a> &nbsp;|&nbsp;
                Email: <a href="mailto:\(escapeHtml(companyEmail))" style="color:#0d9488;text-decoration:none;">\(escapeHtml(companyEmail))</a><br/>
                \(escapeHtml(companyAddress))
              </div>
            </td>
          </tr>
        </table>
        """
    }

    static func normalizeEmailImageUrl(_ rawUrl: String) -> String {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("data:image/") { return trimmed }
        if lower.contains("localhost") || lower.contains("127.0.0.1") || lower.contains("0.0.0.0") {
            return ""
        }
        if lower.hasPrefix("https://") || lower.hasPrefix("http://") { return trimmed }
        if trimmed.hasPrefix("./assets/") {
            return "\(defaultPublicBaseUrl)/\(trimmed.dropFirst(2))"
        }
        if trimmed.hasPrefix("/assets/") {
            return "\(defaultPublicBaseUrl)\(trimmed)"
        }
        if trimmed.hasPrefix("assets/") {
            return "\(defaultPublicBaseUrl)/\(trimmed)"
        }
        return trimmed
    }

    static func buildResponsiveImageTable(
        url: String,
        alt: String = "Silver Ray Realty",
        widthPercent: Int = 100
    ) -> String {
        let normalized = normalizeEmailImageUrl(url)
        guard !normalized.isEmpty else { return "" }
        let clamped = min(100, max(25, widthPercent))
        let safeUrl = escapeHtml(normalized)
        let safeAlt = escapeHtml(alt.isEmpty ? "Silver Ray Realty" : alt)
        return """
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="width:100%;border-collapse:collapse;margin:0 0 16px 0;">
          <tr>
            <td align="center" style="padding:0;text-align:center;">
              <img src="\(safeUrl)" alt="\(safeAlt)" width="\(clamped)%" style="width:\(clamped)%;max-width:600px;height:auto;display:block;border:0;margin:0 auto;" />
            </td>
          </tr>
        </table>
        """
    }

    static func normalizeEmailHtmlImages(_ html: String) -> String {
        guard !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
        guard let imgRegex = try? NSRegularExpression(pattern: #"<img\b([^>]*)>"#, options: [.caseInsensitive]),
              let srcRegex = try? NSRegularExpression(pattern: #"\bsrc\s*=\s*['"]([^'"]+)['"]"#, options: [.caseInsensitive]),
              let altRegex = try? NSRegularExpression(pattern: #"\balt\s*=\s*['"]([^'"]*)['"]"#, options: [.caseInsensitive]) else {
            return html
        }

        let nsHtml = html as NSString
        let matches = imgRegex.matches(in: html, options: [], range: NSRange(location: 0, length: nsHtml.length))
        guard !matches.isEmpty else { return html }

        var result = html
        for match in matches.reversed() {
            let attrsRange = match.range(at: 1)
            let attrs = nsHtml.substring(with: attrsRange)
            let nsAttrs = attrs as NSString
            let srcMatch = srcRegex.firstMatch(in: attrs, options: [], range: NSRange(location: 0, length: nsAttrs.length))
            let rawSrc = srcMatch.map { nsAttrs.substring(with: $0.range(at: 1)) } ?? ""
            let normalizedSrc = normalizeEmailImageUrl(rawSrc)
            guard let fullRange = Range(match.range, in: result) else { continue }
            if normalizedSrc.isEmpty {
                result.replaceSubrange(fullRange, with: "")
                continue
            }
            let altMatch = altRegex.firstMatch(in: attrs, options: [], range: NSRange(location: 0, length: nsAttrs.length))
            let altText = altMatch.map { nsAttrs.substring(with: $0.range(at: 1)) } ?? "Silver Ray Realty"
            let replacement = buildResponsiveImageTable(url: normalizedSrc, alt: altText, widthPercent: 100)
            result.replaceSubrange(fullRange, with: replacement)
        }
        return result
    }

    static func appendSignatureOnce(_ html: String, signatureHtml: String) -> String {
        let trimmedSig = signatureHtml.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSig.isEmpty else { return html }
        if html.contains(signatureMarkerAttr) || html.contains(signatureMarkerComment) {
            return html
        }
        let wrapped = "<div \(signatureMarkerAttr)>\(signatureMarkerComment)\(trimmedSig)</div>"
        return html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? wrapped : "\(html)\n\(wrapped)"
    }

    static func appendAustralianSpamFooter(
        _ html: String,
        settings: CrmEmailSettings = CrmEmailSettings()
    ) -> String {
        if html.contains(footerMarkerAttr) { return html }
        let company = settings.companyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultCompanyName
            : settings.companyName.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = settings.companyAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultCompanyAddress
            : settings.companyAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let phone = settings.companyPhone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultCompanyPhone
            : settings.companyPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = settings.companyEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultCompanyEmail
            : settings.companyEmail.trimmingCharacters(in: .whitespacesAndNewlines)

        let footer = """
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" \(footerMarkerAttr) style="width:100%;border-collapse:collapse;margin-top:24px;border-top:1px solid #e2e8f0;font-family:Arial,Helvetica,sans-serif;">
          <tr>
            <td style="padding:16px 8px 8px 8px;font-size:11px;line-height:1.5;color:#64748b;text-align:center;">
              <strong style="color:#334155;">\(escapeHtml(company))</strong> &middot; \(escapeHtml(address))<br/>
              Phone: \(escapeHtml(phone)) &middot; Email: <a href="mailto:\(escapeHtml(email))" style="color:#0d9488;text-decoration:none;">\(escapeHtml(email))</a><br/>
              Sent in accordance with the Australian Spam Act 2003.
              <a href="mailto:\(escapeHtml(email))?subject=Unsubscribe" style="color:#0d9488;text-decoration:underline;">Unsubscribe</a>
            </td>
          </tr>
        </table>
        """
        return html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? footer : "\(html)\n\(footer)"
    }

    static func extractBannerImageUrl(_ html: String) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: #"<img\b[^>]*\bsrc\s*=\s*['"]([^'"]+)['"][^>]*>"#,
            options: [.caseInsensitive]
        ) else { return "" }
        let nsRange = NSRange(html.startIndex..<html.endIndex, in: html)
        guard let match = regex.firstMatch(in: html, options: [], range: nsRange),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: html) else {
            return ""
        }
        return String(html[range]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func htmlToEasyText(_ html: String) -> String {
        let trimmed = html.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        var output = trimmed
        output = replacingRegex(output, pattern: #"<table[^>]*role=['"]presentation['"][^>]*>[\s\S]*?<img\b[^>]*>[\s\S]*?</table\s*>"#, with: "")
        output = replacingRegex(output, pattern: #"<div[^>]*>\s*<img\b[^>]*>\s*</div>"#, with: "")
        output = replacingRegex(output, pattern: #"<img\b[^>]*>"#, with: "")
        output = replacingRegex(output, pattern: #"<br\s*/?>"#, with: "\n")
        output = replacingRegex(output, pattern: #"</p\s*>"#, with: "\n\n")
        output = replacingRegex(output, pattern: #"</div\s*>"#, with: "\n")
        output = replacingRegex(output, pattern: #"<li\s*>"#, with: "• ")
        output = replacingRegex(output, pattern: #"</li\s*>"#, with: "\n")
        output = replacingRegex(output, pattern: #"<[^>]+>"#, with: "")

        output = output
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")

        output = replacingRegex(output, pattern: #"\n{3,}"#, with: "\n\n")
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func easyTextToHtml(_ plainText: String) -> String {
        let trimmed = plainText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let normalized = trimmed.replacingOccurrences(of: "\r\n", with: "\n")
        let paragraphs = normalized.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return paragraphs.map { para in
            let escaped = escapeHtml(para).replacingOccurrences(of: "\n", with: "<br/>")
            return "<p>\(escaped)</p>"
        }.joined(separator: "\n")
    }

    static func composeFinalEmailHtml(
        content: String,
        isHtmlMode: Bool,
        imageUrl: String,
        imageWidthPercent: Int = 100,
        includeSignature: Bool = false,
        signatureHtml: String = "",
        isMarketing: Bool = false,
        settings: CrmEmailSettings = CrmEmailSettings()
    ) -> String {
        let rawBody = isHtmlMode ? normalizeEmailHtmlImages(content.trimmingCharacters(in: .whitespacesAndNewlines)) : easyTextToHtml(content)
        let cleanImg = normalizeEmailImageUrl(imageUrl)

        var composed: String
        if !cleanImg.isEmpty && !rawBody.localizedCaseInsensitiveContains(cleanImg) {
            let bannerBlock = buildResponsiveImageTable(url: cleanImg, alt: "Silver Ray Realty", widthPercent: imageWidthPercent)
            composed = rawBody.isEmpty ? bannerBlock : "\(bannerBlock)\n\(rawBody)"
        } else {
            composed = rawBody
        }

        if includeSignature {
            let activeSig = signatureHtml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? defaultProfessionalSignatureHtml(
                    companyName: settings.companyName,
                    companyAddress: settings.companyAddress,
                    companyPhone: settings.companyPhone,
                    companyEmail: settings.companyEmail
                )
                : signatureHtml
            composed = appendSignatureOnce(composed, signatureHtml: activeSig)
        }

        if isMarketing && settings.enforceAustralianSpamAct {
            composed = appendAustralianSpamFooter(composed, settings: settings)
        }
        return composed
    }

    static func resolveMergeTags(
        _ text: String,
        sampleClient: CrmClient?,
        senderUser: CrmUser? = nil,
        settings: CrmEmailSettings = CrmEmailSettings(),
        externalRecipient: ExternalEmailRecipient? = nil
    ) -> String {
        let firstName: String
        let fullName: String
        let suburb: String
        if let ext = externalRecipient {
            firstName = ext.firstName
            fullName = ext.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? ext.firstName : ext.displayName
            suburb = "Brisbane"
        } else {
            firstName = (sampleClient?.firstName.isEmpty == false) ? sampleClient!.firstName : "Sarah"
            fullName = (sampleClient?.fullName.isEmpty == false) ? sampleClient!.fullName : "\(firstName) Client"
            suburb = (sampleClient?.suburb.isEmpty == false) ? sampleClient!.suburb : "Geebung"
        }

        let salespersonName: String = {
            if let assigned = sampleClient?.assignedSalespersonName.trimmingCharacters(in: .whitespacesAndNewlines),
               !assigned.isEmpty {
                return assigned
            }
            if let userName = senderUser?.name.trimmingCharacters(in: .whitespacesAndNewlines),
               !userName.isEmpty {
                return userName
            }
            return "Silver Ray Realty Team"
        }()

        let companyName = settings.companyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultCompanyName
            : settings.companyName
        let companyPhone = settings.companyPhone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultCompanyPhone
            : settings.companyPhone
        let companyEmail = settings.companyEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultCompanyEmail
            : settings.companyEmail

        return text
            .replacingOccurrences(of: "{{firstName}}", with: firstName)
            .replacingOccurrences(of: "{{fullName}}", with: fullName)
            .replacingOccurrences(of: "{{suburb}}", with: suburb)
            .replacingOccurrences(of: "{{salespersonName}}", with: salespersonName)
            .replacingOccurrences(of: "{{companyName}}", with: companyName)
            .replacingOccurrences(of: "{{companyPhone}}", with: companyPhone)
            .replacingOccurrences(of: "{{companyEmail}}", with: companyEmail)
    }

    static func isValidEmail(_ raw: String) -> Bool {
        let email = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty else { return false }
        let pattern = #"^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$"#
        return email.range(of: pattern, options: .regularExpression) != nil
    }

    static func parseExternalRecipients(_ rawInput: String) -> (valid: [ExternalEmailRecipient], invalid: [String]) {
        let tokens = rawInput
            .components(separatedBy: CharacterSet(charactersIn: ",;\n\r"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var seen = Set<String>()
        var valid: [ExternalEmailRecipient] = []
        var invalid: [String] = []

        let angleRegex = try? NSRegularExpression(pattern: #"^(.*?)<\s*([^<>\s]+@[^<>\s]+)\s*>$"#)

        for token in tokens {
            var displayName = ""
            var emailCandidate = token

            if let regex = angleRegex {
                let ns = token as NSString
                if let match = regex.firstMatch(in: token, options: [], range: NSRange(location: 0, length: ns.length)) {
                    displayName = ns.substring(with: match.range(at: 1))
                        .trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
                    emailCandidate = ns.substring(with: match.range(at: 2))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }

            let normalizedEmail = emailCandidate.lowercased()
            if isValidEmail(normalizedEmail) {
                if seen.insert(normalizedEmail).inserted {
                    valid.append(ExternalEmailRecipient(email: normalizedEmail, displayName: displayName))
                }
            } else {
                invalid.append(token)
            }
        }
        return (valid, invalid)
    }

    static func clientSkipReason(_ client: CrmClient, isMarketing: Bool) -> String? {
        let email = client.email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !isValidEmail(email) {
            return "Invalid or missing email"
        }
        if client.suppressed {
            return "Suppressed address"
        }
        let subStatus = client.emailSubscriptionStatus.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if subStatus == "unsubscribed" {
            return "Unsubscribed"
        }
        if isMarketing && !client.marketingConsent {
            return "Marketing consent opted out"
        }
        return nil
    }

    static func planEmailBatch(
        clients: [CrmClient],
        externalRecipients: [ExternalEmailRecipient],
        isMarketing: Bool,
        maxBatch: Int = maxBatchRecipients
    ) -> EmailBatchPlan {
        var seenEmails = Set<String>()
        var eligibleClients: [CrmClient] = []
        var eligibleExternal: [ExternalEmailRecipient] = []
        var skipped: [SkippedRecipient] = []
        var truncated = 0

        for client in clients {
            let norm = client.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let label = client.fullName.isEmpty ? norm : client.fullName
            if let reason = clientSkipReason(client, isMarketing: isMarketing) {
                skipped.append(SkippedRecipient(email: norm, displayName: label, reason: reason))
                continue
            }
            if !seenEmails.insert(norm).inserted {
                skipped.append(SkippedRecipient(email: norm, displayName: label, reason: "Duplicate email in batch"))
                continue
            }
            if eligibleClients.count + eligibleExternal.count >= maxBatch {
                truncated += 1
                skipped.append(SkippedRecipient(email: norm, displayName: label, reason: "Batch limit of \(maxBatch) reached"))
                continue
            }
            eligibleClients.append(client)
        }

        for ext in externalRecipients {
            let norm = ext.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let label = ext.displayName.isEmpty ? norm : ext.displayName
            if !isValidEmail(norm) {
                skipped.append(SkippedRecipient(email: norm, displayName: label, reason: "Invalid or missing email"))
                continue
            }
            if !seenEmails.insert(norm).inserted {
                skipped.append(SkippedRecipient(email: norm, displayName: label, reason: "Duplicate email in batch"))
                continue
            }
            if eligibleClients.count + eligibleExternal.count >= maxBatch {
                truncated += 1
                skipped.append(SkippedRecipient(email: norm, displayName: label, reason: "Batch limit of \(maxBatch) reached"))
                continue
            }
            eligibleExternal.append(ExternalEmailRecipient(email: norm, displayName: ext.displayName))
        }

        return EmailBatchPlan(
            eligibleClients: eligibleClients,
            eligibleExternal: eligibleExternal,
            skipped: skipped,
            totalAcceptedCount: eligibleClients.count + eligibleExternal.count,
            truncatedByCapCount: truncated
        )
    }

    static func logsToCsv(_ logs: [CrmEmailLog]) -> String {
        func csvCell(_ raw: String) -> String {
            let escaped = raw.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        var lines = ["Timestamp,Batch ID,Sender,Client Name,Recipient Email,Subject,Provider,Status,Reason/Error"]
        for log in logs {
            let reasonOrError = !log.error.isEmpty ? log.error : log.reason
            lines.append([
                csvCell(log.timestamp),
                csvCell(log.batchId),
                csvCell(log.senderName),
                csvCell(log.clientName),
                csvCell(log.recipientEmail),
                csvCell(log.subject),
                csvCell(log.provider),
                csvCell(log.status),
                csvCell(reasonOrError)
            ].joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    private static func replacingRegex(_ input: String, pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return input
        }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        return regex.stringByReplacingMatches(in: input, options: [], range: range, withTemplate: template)
    }

    private static func escapeHtml(_ input: String) -> String {
        input
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
}
