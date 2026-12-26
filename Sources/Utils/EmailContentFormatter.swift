import Foundation

enum EmailContentFormatter {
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
        imageUrl: String
    ) -> String {
        let bodyHtml = isHtmlMode ? content.trimmingCharacters(in: .whitespacesAndNewlines) : easyTextToHtml(content)
        let cleanImg = imageUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanImg.isEmpty else { return bodyHtml }
        if bodyHtml.localizedCaseInsensitiveContains(cleanImg) { return bodyHtml }
        let safeUrl = escapeHtml(cleanImg)
        let bannerBlock =
            "<div style=\"margin:0 0 16px 0;\"><img src=\"\(safeUrl)\" alt=\"Silver Ray Realty\" style=\"max-width:100%;height:auto;border-radius:10px;display:block;\"/></div>"
        return bodyHtml.isEmpty ? bannerBlock : "\(bannerBlock)\n\(bodyHtml)"
    }

    static func resolveMergeTags(_ text: String, sampleClient: CrmClient?) -> String {
        let firstName = (sampleClient?.firstName.isEmpty == false) ? sampleClient!.firstName : "Sarah"
        let fullName = (sampleClient?.fullName.isEmpty == false) ? sampleClient!.fullName : "\(firstName) Client"
        let suburb = (sampleClient?.suburb.isEmpty == false) ? sampleClient!.suburb : "Geebung"
        return text
            .replacingOccurrences(of: "{{firstName}}", with: firstName)
            .replacingOccurrences(of: "{{fullName}}", with: fullName)
            .replacingOccurrences(of: "{{suburb}}", with: suburb)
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
