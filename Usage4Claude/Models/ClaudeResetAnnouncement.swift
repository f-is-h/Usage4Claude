//
//  ClaudeResetAnnouncement.swift
//  Usage4Claude
//
//  A limit reset Anthropic is offering, from claude-reset.com's `/api/v1/status`.
//  A public offer says nothing about an individual account's eligibility or
//  redemption. Free of `L.*`/`AppLog`/UI, like CodexResetAnnouncement.swift.
//

import Foundation

nonisolated struct ClaudeResetAnnouncement: Sendable, Equatable {
    let deadline: Date
    let summary: String

    func isActive(at now: Date) -> Bool {
        now < deadline
    }

    static func decode(_ data: Data, now: Date) throws -> Self? {
        let response = try JSONDecoder().decode(Status.self, from: data)
        guard let reset = response.data?.latest_reset,
              reset.reset_type == "banked",
              let deadline = CodexForecastResponse.parseISO8601(reset.usable_until),
              deadline > now else { return nil }

        let text = (reset.text ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let summary = text.count > 200 ? String(text.prefix(200)) + "…" : text
        return Self(deadline: deadline, summary: summary)
    }

    private struct Status: Decodable {
        let data: Payload?

        struct Payload: Decodable {
            let latest_reset: Reset?
        }

        struct Reset: Decodable {
            let reset_type: String?
            let usable_until: String?
            let text: String?
        }
    }
}
