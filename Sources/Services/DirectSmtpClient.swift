import Foundation

/// Minimal pure-Foundation STARTTLS / implicit-TLS SMTP client for sending HTML emails
/// directly through Brevo (`smtp-relay.brevo.com:587` or port `465`) using the
/// Super Admin's `xsmtpsib-` SMTP relay key fetched at runtime from Firestore.
enum DirectSmtpClient {
    struct SmtpMessage {
        let host: String
        let port: Int
        let useImplicitTls: Bool
        let username: String
        let password: String
        let fromEmail: String
        let fromName: String
        let replyToEmail: String
        let toEmail: String
        let toName: String
        let subject: String
        let htmlBody: String
    }

    static func sendHtml(_ msg: SmtpMessage) async throws {
        let host = msg.host.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedHost = host.isEmpty ? "smtp-relay.brevo.com" : host
        let resolvedPort = (1...65535).contains(msg.port) ? msg.port : 587
        let implicitTls = msg.useImplicitTls || resolvedPort == 465

        let fromAddr = sanitizeAddress(msg.fromEmail)
        let toAddr = sanitizeAddress(msg.toEmail)
        guard !fromAddr.isEmpty else { throw CRMServiceError.message("Sender email address is blank.") }
        guard !toAddr.isEmpty else { throw CRMServiceError.message("Recipient email address is blank.") }
        let senderDomain = extractDomain(from: fromAddr)

        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let stream = session.streamTask(withHostName: resolvedHost, port: resolvedPort)
        stream.resume()
        defer { stream.closeWrite(); stream.closeRead() }

        if implicitTls {
            stream.startSecureConnection()
        }

        let greeting = try await readResponse(stream)
        try expectCode(greeting, allowed: [220], step: "greeting")

        try await sendLine(stream, "EHLO \(senderDomain)")
        try expectCode(try await readResponse(stream), allowed: [250], step: "EHLO")

        if !implicitTls {
            try await sendLine(stream, "STARTTLS")
            try expectCode(try await readResponse(stream), allowed: [220], step: "STARTTLS")
            stream.startSecureConnection()
            try await sendLine(stream, "EHLO \(senderDomain)")
            try expectCode(try await readResponse(stream), allowed: [250], step: "EHLO after STARTTLS")
        }

        try await sendLine(stream, "AUTH LOGIN")
        try expectCode(try await readResponse(stream), allowed: [334], step: "AUTH LOGIN")

        let userB64 = Data(msg.username.trimmingCharacters(in: .whitespacesAndNewlines).utf8).base64EncodedString()
        try await sendLine(stream, userB64)
        try expectCode(try await readResponse(stream), allowed: [334], step: "SMTP username")

        let passB64 = Data(msg.password.trimmingCharacters(in: .whitespacesAndNewlines).utf8).base64EncodedString()
        try await sendLine(stream, passB64)
        try expectCode(try await readResponse(stream), allowed: [235], step: "SMTP authentication")

        try await sendLine(stream, "MAIL FROM:<\(fromAddr)>")
        try expectCode(try await readResponse(stream), allowed: [250], step: "MAIL FROM")

        try await sendLine(stream, "RCPT TO:<\(toAddr)>")
        try expectCode(try await readResponse(stream), allowed: [250, 251], step: "RCPT TO")

        try await sendLine(stream, "DATA")
        try expectCode(try await readResponse(stream), allowed: [354], step: "DATA")

        let mime = buildMimeMessage(msg, fromAddr: fromAddr, toAddr: toAddr)
        try await writeData(stream, Data((mime + "\r\n.\r\n").utf8))
        try expectCode(try await readResponse(stream), allowed: [250], step: "Message body")

        try? await sendLine(stream, "QUIT")
        _ = try? await readResponse(stream)
    }

    private static func buildMimeMessage(_ msg: SmtpMessage, fromAddr: String, toAddr: String) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "Australia/Brisbane") ?? .current
        df.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"

        let bodyB64 = Data(msg.htmlBody.utf8).base64EncodedString(options: .lineLength76Characters)
            .replacingOccurrences(of: "\r\n.", with: "\r\n..")

        var lines: [String] = [
            "From: \(formatAddressHeader(name: msg.fromName, email: fromAddr))",
            "To: \(formatAddressHeader(name: msg.toName, email: toAddr))"
        ]
        let replyAddr = sanitizeAddress(msg.replyToEmail)
        if !replyAddr.isEmpty {
            lines.append("Reply-To: \(formatAddressHeader(name: msg.fromName, email: replyAddr))")
        }
        lines.append("Subject: \(encodeHeaderUtf8(msg.subject))")
        lines.append("Date: \(df.string(from: Date()))")
        let senderDomain = extractDomain(from: fromAddr)
        lines.append("Message-ID: <\(UUID().uuidString)@\(senderDomain)>")
        lines.append("MIME-Version: 1.0")
        lines.append("Content-Type: text/html; charset=UTF-8")
        lines.append("Content-Transfer-Encoding: base64")
        lines.append("")
        lines.append(bodyB64)
        return lines.joined(separator: "\r\n")
    }

    private static func extractDomain(from email: String) -> String {
        guard let atIdx = email.lastIndex(of: "@") else { return "updates.silverray.com.au" }
        let raw = String(email[email.index(after: atIdx)...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: #"[^a-z0-9.\-]"#, with: "", options: .regularExpression)
        return raw.contains(".") ? raw : "updates.silverray.com.au"
    }

    private static func formatAddressHeader(name: String, email: String) -> String {
        let clean = name.replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "<\(email)>" : "\(encodeHeaderUtf8(clean)) <\(email)>"
    }

    private static func encodeHeaderUtf8(_ value: String) -> String {
        let clean = value.replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let isPlainAscii = clean.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value <= 126 && $0 != "\"" && $0 != "\\" }
        if isPlainAscii { return clean }
        return "=?UTF-8?B?\(Data(clean.utf8).base64EncodedString())?="
    }

    private static func sanitizeAddress(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "<", with: "")
            .replacingOccurrences(of: ">", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func sendLine(_ stream: URLSessionStreamTask, _ line: String) async throws {
        try await writeData(stream, Data("\(line)\r\n".utf8))
    }

    private static func writeData(_ stream: URLSessionStreamTask, _ data: Data) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            stream.write(data, timeout: 20) { error in
                if let error {
                    cont.resume(throwing: error)
                } else {
                    cont.resume()
                }
            }
        }
    }

    private static func readResponse(_ stream: URLSessionStreamTask) async throws -> (Int, String) {
        var accumulated = ""
        while true {
            let chunk: Data = try await withCheckedThrowingContinuation { cont in
                stream.readData(ofMinLength: 1, maxLength: 8192, timeout: 20) { data, eof, error in
                    if let error {
                        cont.resume(throwing: error)
                    } else if let data, !data.isEmpty {
                        cont.resume(returning: data)
                    } else if eof {
                        cont.resume(throwing: CRMServiceError.message("SMTP connection closed unexpectedly."))
                    } else {
                        cont.resume(returning: Data())
                    }
                }
            }
            if let text = String(data: chunk, encoding: .utf8) {
                accumulated += text
            }
            let normalized = accumulated.replacingOccurrences(of: "\r\n", with: "\n")
            let lines = normalized.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            if normalized.hasSuffix("\n"), let last = lines.last {
                if last.count >= 3, let code = Int(last.prefix(3)) {
                    let isFinal = (last.count == 3) || (last[last.index(last.startIndex, offsetBy: 3)] == " ")
                    if isFinal {
                        return (code, lines.joined(separator: " | "))
                    }
                } else {
                    return (0, lines.joined(separator: " | "))
                }
            }
        }
    }

    private static func expectCode(_ resp: (Int, String), allowed: [Int], step: String) throws {
        if !allowed.contains(resp.0) {
            throw CRMServiceError.message("SMTP \(step) failed (\(resp.0)): \(resp.1)")
        }
    }
}
