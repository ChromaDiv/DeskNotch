import Foundation
import SwiftUI

/// The calculator behind Ask: + − × ÷ ^ %, brackets, sqrt and pi. Answers appear as you type, no network needed.
enum Calc {
    static func evaluate(_ input: String) -> Double? {
        var s = input.lowercased().replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "π", with: "pi")
        s = s.trimmingCharacters(in: .whitespaces)
        if s.hasSuffix("=") { s.removeLast() }
        // 1,234,567 → 1234567 (a comma followed by exactly three digits is a thousands separator)
        s = s.replacingOccurrences(of: #"(?<=\d),(?=\d{3}(?!\d))"#, with: "", options: .regularExpression)
        var p = Parser(chars: Array(s))
        guard let v = p.expression(), p.atEnd, v.isFinite else { return nil }
        return v
    }

    /// Worth showing a live answer: at least one operator or function, not just a number.
    static func looksLikeMath(_ s: String) -> Bool {
        let t = s.lowercased().trimmingCharacters(in: .whitespaces)
        guard t.rangeOfCharacter(from: .decimalDigits) != nil else { return false }
        let rest = t.replacingOccurrences(of: "sqrt", with: "").replacingOccurrences(of: "pi", with: "")
        guard rest.range(of: "[a-z]", options: .regularExpression) == nil else { return false }
        return t.dropFirst().contains { "+-*/×÷^%−".contains($0) } || t.contains("sqrt") || t.contains("pi")
    }

    static func format(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = abs(v) < 1 ? 10 : 6
        f.usesGroupingSeparator = true
        return f.string(from: NSNumber(value: v)) ?? String(v)
    }

    private struct Parser {
        let chars: [Character]
        var i = 0
        var atEnd: Bool { mutating get { skip(); return i == chars.count } }
        mutating func skip() { while i < chars.count, chars[i] == " " { i += 1 } }
        mutating func eat(_ c: Character) -> Bool { skip(); if i < chars.count, chars[i] == c { i += 1; return true }; return false }

        mutating func expression() -> Double? {
            guard var v = term() else { return nil }
            while true {
                if eat("+") { guard let r = term() else { return nil }; v += r }
                else if eat("-") { guard let r = term() else { return nil }; v -= r }
                else { return v }
            }
        }
        mutating func term() -> Double? {
            guard var v = unary() else { return nil }
            while true {
                if eat("*") { guard let r = unary() else { return nil }; v *= r }
                else if eat("/") { guard let r = unary(), r != 0 else { return nil }; v /= r }
                else { return v }
            }
        }
        // Minus binds looser than ^, so -3^2 is -9 as on paper; the exponent may itself be negative (2^-1).
        mutating func unary() -> Double? {
            if eat("-") { return unary().map { -$0 } }
            if eat("+") { return unary() }
            return power()
        }
        mutating func power() -> Double? {
            guard let b = postfix() else { return nil }
            if eat("^") { guard let e = unary() else { return nil }; return pow(b, e) } // right-associative
            return b
        }
        mutating func postfix() -> Double? {
            guard var v = primary() else { return nil }
            while eat("%") { v /= 100 }
            return v
        }
        mutating func primary() -> Double? {
            skip()
            if eat("(") { guard let v = expression(), eat(")") else { return nil }; return v }
            if word("sqrt") { guard let v = primary(), v >= 0 else { return nil }; return v.squareRoot() }
            if word("pi") { return .pi }
            let start = i
            while i < chars.count, chars[i].isNumber || chars[i] == "." { i += 1 }
            guard i > start else { return nil }
            return Double(String(chars[start..<i]))
        }
        mutating func word(_ w: String) -> Bool {
            skip()
            let a = Array(w)
            guard i + a.count <= chars.count, Array(chars[i..<i + a.count]) == a else { return false }
            i += a.count
            return true
        }
    }
}

/// "100 usd to pkr", "$20 in eur", "50 gbp = jpy". Rates from open.er-api.com, refreshed hourly.
enum Currency {
    struct Query: Equatable { var amount: Double; var from: String; var to: String }
    private static let symbols: [Character: String] = ["$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY", "₹": "INR"]

    static func parse(_ s: String) -> Query? {
        var t = s.trimmingCharacters(in: .whitespaces)
        if t.hasSuffix("=") { t.removeLast() }
        var symbolCode: String?
        if let c = t.first, let code = symbols[c] { symbolCode = code; t.removeFirst() }
        let re = try! NSRegularExpression(pattern: #"^\s*([\d.,]+)\s*([a-z]{3})?\s+(?:to|in|into|=)\s*([a-z]{3})\s*$"#, options: .caseInsensitive)
        let ns = t as NSString
        guard let m = re.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)),
              let amount = Double(ns.substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: "")) else { return nil }
        let from = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)).uppercased() : symbolCode
        guard let from else { return nil }
        return Query(amount: amount, from: from, to: ns.substring(with: m.range(at: 3)).uppercased())
    }

    private static var cache: [String: (Date, [String: Double])] = [:]

    static func convert(_ q: Query) async -> Double? {
        if let (at, rates) = cache[q.from], Date().timeIntervalSince(at) < 3600, let r = rates[q.to] { return q.amount * r }
        guard let (data, _) = try? await URLSession.shared.data(from: URL(string: "https://open.er-api.com/v6/latest/\(q.from)")!),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rates = json["rates"] as? [String: Double] else { return nil }
        cache[q.from] = (Date(), rates)
        return rates[q.to].map { q.amount * $0 }
    }
}

/// Ask an AI with your own key (Claude or Gemini), translate, or calculate, all from the notch.
@Observable final class AskService {
    enum Mode: String, CaseIterable { case ask = "Ask", translate = "Translate" }
    struct Message: Identifiable {
        let id = UUID()
        var fromUser: Bool
        var text: String
        /// Claude's content blocks as returned, sent back unchanged on the next turn.
        var blocks: [[String: Any]] = []
    }

    var input = "" { didSet { if input != oldValue { liveAnswer() } } }
    var mode: Mode = .ask
    private(set) var messages: [Message] = []
    private(set) var streaming = false
    private(set) var error: String?
    /// The calculator or currency answer for what's typed so far.
    private(set) var instant: String?
    private var task: Task<Void, Never>?
    private var liveTask: Task<Void, Never>?

    private func liveAnswer() {
        liveTask?.cancel()
        let text = input
        if Calc.looksLikeMath(text), let v = Calc.evaluate(text) { instant = "= " + Calc.format(v); return }
        guard let q = Currency.parse(text) else { instant = nil; return }
        liveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, let v = await Currency.convert(q) else { return }
            await MainActor.run { self?.instant = "= " + Calc.format((v * 100).rounded() / 100) + " " + q.to }
        }
    }

    var hasKey: Bool { Keychain.get(Prefs.shared.provider.rawValue) != nil }

    func submit() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !streaming else { return }
        if let instant, Currency.parse(text) != nil || Calc.looksLikeMath(text) {
            withAnimation(.snappy) { messages.append(Message(fromUser: true, text: text)); messages.append(Message(fromUser: false, text: String(instant.dropFirst(2)))) }
            input = ""
            return
        }
        let prefs = Prefs.shared
        guard let key = Keychain.get(prefs.provider.rawValue) else {
            error = "Add your \(prefs.provider.title) key in Settings to ask questions."
            return
        }
        error = nil
        input = ""
        if mode == .translate { messages.removeAll() }
        withAnimation(.snappy) {
            messages.append(Message(fromUser: true, text: text))
            messages.append(Message(fromUser: false, text: ""))
        }
        streaming = true
        let history = messages.dropLast()
        let system = mode == .translate
            ? "Translate the user's text into \(prefs.translateTo). If it is already in \(prefs.translateTo), translate it into English. Reply with the translation only."
            : "You answer inside the notch at the top of a Mac screen. Be brief and direct: one or two sentences, or a short list, unless the person asks for more. Use Markdown only for bold, italics and code."
        task = Task { [weak self] in
            do {
                if prefs.provider == .claude {
                    try await self?.streamClaude(key: key, model: prefs.claudeModel, system: system, history: Array(history))
                } else {
                    try await self?.streamGemini(key: key, model: prefs.geminiModel, system: system, history: Array(history))
                }
            } catch is CancellationError {
            } catch {
                await MainActor.run { self?.fail(error.localizedDescription) }
            }
            await MainActor.run { self?.streaming = false }
        }
    }

    func stop() { task?.cancel(); streaming = false }
    func clear() { stop(); withAnimation(.snappy) { messages.removeAll(); error = nil } }

    private func fail(_ message: String) {
        if messages.last?.fromUser == false && messages.last?.text.isEmpty == true { messages.removeLast() }
        error = message
    }

    @MainActor private func append(_ text: String, blocks: [[String: Any]]? = nil) {
        guard !messages.isEmpty else { return }
        messages[messages.count - 1].text += text
        if let blocks { messages[messages.count - 1].blocks = blocks }
    }

    private struct APIError: LocalizedError { var errorDescription: String? }

    private static func errorMessage(_ data: Data, status: Int) -> String {
        let json = try? JSONSerialization.jsonObject(with: data)
        let obj = (json as? [[String: Any]])?.first ?? json as? [String: Any]
        let msg = (obj?["error"] as? [String: Any])?["message"] as? String
        switch status {
        case 401, 403: return "The key was refused. Check it in Settings."
        case 429: return msg ?? "Too many requests right now. Try again in a moment."
        default: return msg ?? "The request failed (\(status))."
        }
    }

    // MARK: Claude (Messages API, streamed)

    private func streamClaude(key: String, model: String, system: String, history: [Message]) async throws {
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        var body: [String: Any] = [
            "model": model, "max_tokens": 8000, "stream": true, "system": system,
            "output_config": ["effort": "low"], // quick answers in a small panel
            "messages": history.map { m -> [String: Any] in
                m.fromUser ? ["role": "user", "content": m.text]
                    : ["role": "assistant", "content": m.blocks.isEmpty ? [["type": "text", "text": m.text]] : m.blocks]
            },
        ]
        // If a safety check declines, the API continues on another model in the same request.
        if ["claude-opus-5-5", "claude-opus-5", "claude-fable-5-2", "claude-fable-5-1", "claude-sonnet-5-5"].contains(model) {
            req.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if status != 200 {
            var data = Data(); for try await b in bytes { data.append(b) }
            throw APIError(errorDescription: Self.errorMessage(data, status: status))
        }
        var blocks: [Int: [String: Any]] = [:]
        func grow(_ i: Int, _ field: String, _ more: String) {
            guard var b = blocks[i] else { return }
            b[field] = (b[field] as? String ?? "") + more
            blocks[i] = b
        }
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.hasPrefix("data: "), let ev = try? JSONSerialization.jsonObject(with: Data(line.dropFirst(6).utf8)) as? [String: Any] else { continue }
            switch ev["type"] as? String {
            case "content_block_start":
                if let i = ev["index"] as? Int, let b = ev["content_block"] as? [String: Any] { blocks[i] = b }
            case "content_block_delta":
                guard let i = ev["index"] as? Int, let d = ev["delta"] as? [String: Any] else { continue }
                switch d["type"] as? String {
                case "text_delta":
                    let t = d["text"] as? String ?? ""
                    grow(i, "text", t)
                    await append(t)
                case "thinking_delta": grow(i, "thinking", d["thinking"] as? String ?? "")
                case "signature_delta": grow(i, "signature", d["signature"] as? String ?? "")
                default: break
                }
            case "message_delta":
                if (ev["delta"] as? [String: Any])?["stop_reason"] as? String == "refusal" {
                    await append("\n\n_This request was declined._")
                }
            case "error":
                throw APIError(errorDescription: (ev["error"] as? [String: Any])?["message"] as? String ?? "The answer stopped early.")
            default: break
            }
        }
        let ordered = blocks.keys.sorted().compactMap { blocks[$0] }
        await append("", blocks: ordered)
    }

    // MARK: Gemini (streamGenerateContent, SSE)

    private func streamGemini(key: String, model: String, system: String, history: [Message]) async throws {
        let name = model.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? model
        var req = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(name):streamGenerateContent?alt=sse")!)
        req.httpMethod = "POST"
        req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        let body: [String: Any] = [
            "systemInstruction": ["parts": [["text": system]]],
            "contents": history.map { ["role": $0.fromUser ? "user" : "model", "parts": [["text": $0.text]]] },
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if status != 200 {
            var data = Data(); for try await b in bytes { data.append(b) }
            throw APIError(errorDescription: Self.errorMessage(data, status: status))
        }
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.hasPrefix("data: "), let ev = try? JSONSerialization.jsonObject(with: Data(line.dropFirst(6).utf8)) as? [String: Any],
                  let cand = (ev["candidates"] as? [[String: Any]])?.first,
                  let parts = (cand["content"] as? [String: Any])?["parts"] as? [[String: Any]] else { continue }
            let t = parts.compactMap { $0["thought"] as? Bool == true ? nil : $0["text"] as? String }.joined()
            if !t.isEmpty { await append(t) }
        }
    }
}
