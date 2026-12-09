// Fills in TestFlight's "What to Test" for one build, from "Next build" in TESTING-NOTES.md.
//
//   swift ios/tools/testflight-notes.swift --key <AuthKey_X.p8> --key-id <id> --issuer <id> \
//     --build <build number> [--bundle-id com.gyattchores.app] [--notes TESTING-NOTES.md] [--dry-run]
//
// Run it right after an upload (ios/testflight-upload.sh and the GitHub workflow do). Apple
// takes a few minutes to show a new build, so it waits for it, up to 40 minutes.
//
// The key is read only to sign the App Store Connect API requests: it's never printed, copied
// or written anywhere. --dry-run prints the notes and checks the key signs, without any request.
import CryptoKit
import Foundation

struct Failure: Error, CustomStringConvertible { let description: String }

func arg(_ name: String) -> String? {
    let a = CommandLine.arguments
    guard let i = a.firstIndex(of: name), i + 1 < a.count else { return nil }
    return a[i + 1]
}
func need(_ name: String) throws -> String {
    guard let v = arg(name), !v.isEmpty else { throw Failure(description: "missing \(name)") }
    return v
}

/// The text under "## Next build", up to the next "## " heading, trimmed.
func nextBuildNotes(_ markdown: String) -> String {
    var on = false, lines: [String] = []
    for line in markdown.components(separatedBy: "\n") {
        if line.hasPrefix("## ") { if on { break }; on = line.hasPrefix("## Next build"); continue }
        if on { lines.append(line) }
    }
    return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
}

func base64url(_ data: Data) -> String {
    data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
}

/// A 20-minute App Store Connect API token, signed with the .p8 key (ES256).
func token(keyPath: String, keyId: String, issuer: String) throws -> String {
    let pem = try String(contentsOfFile: keyPath, encoding: .utf8)
    let key = try P256.Signing.PrivateKey(pemRepresentation: pem)
    let now = Int(Date().timeIntervalSince1970)
    let header = try JSONSerialization.data(withJSONObject: ["alg": "ES256", "kid": keyId, "typ": "JWT"])
    let claims = try JSONSerialization.data(withJSONObject: ["iss": issuer, "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"])
    let signed = base64url(header) + "." + base64url(claims)
    let signature = try key.signature(for: Data(signed.utf8))
    return signed + "." + base64url(signature.rawRepresentation)
}

struct API {
    let token: String
    func call(_ method: String, _ path: String, _ body: [String: Any]? = nil) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: "https://api.appstoreconnect.apple.com" + path)!)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw Failure(description: "\(method) \(path.split(separator: "?")[0]) answered \(status): \(String(decoding: data.prefix(500), as: UTF8.self))")
        }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }
    func ids(_ json: [String: Any]) -> [[String: Any]] { json["data"] as? [[String: Any]] ?? [] }
}

do {
    let notesPath = arg("--notes") ?? "TESTING-NOTES.md"
    let notes = nextBuildNotes(try String(contentsOfFile: notesPath, encoding: .utf8))
    guard !notes.isEmpty else { throw Failure(description: "nothing under \"## Next build\" in \(notesPath)") }
    guard notes.count <= 4000 else { throw Failure(description: "the notes are \(notes.count) characters; TestFlight takes 4,000") }
    let jwt = try token(keyPath: try need("--key"), keyId: try need("--key-id"), issuer: try need("--issuer"))
    if CommandLine.arguments.contains("--dry-run") {
        print("Key signs. What to Test would be:\n\n\(notes)")
        exit(0)
    }
    let build = try need("--build")
    let bundleId = arg("--bundle-id") ?? "com.gyattchores.app"
    let api = API(token: jwt)

    guard let appId = api.ids(try await api.call("GET", "/v1/apps?filter[bundleId]=\(bundleId)")).first?["id"] as? String else {
        throw Failure(description: "no app with bundle id \(bundleId)")
    }
    var buildId: String?
    for attempt in 0..<80 {
        buildId = api.ids(try await api.call("GET", "/v1/builds?filter[app]=\(appId)&filter[version]=\(build)&limit=1")).first?["id"] as? String
        if buildId != nil { break }
        if attempt == 0 { print("Waiting for App Store Connect to show build \(build)…") }
        try await Task.sleep(nanoseconds: 30_000_000_000)
    }
    guard let buildId else { throw Failure(description: "build \(build) didn't show up within 40 minutes") }

    let locales = api.ids(try await api.call("GET", "/v1/builds/\(buildId)/betaBuildLocalizations"))
    if let existing = locales.first(where: { ($0["attributes"] as? [String: Any])?["locale"] as? String == "en-US" }) ?? locales.first,
       let id = existing["id"] as? String {
        _ = try await api.call("PATCH", "/v1/betaBuildLocalizations/\(id)", ["data": [
            "type": "betaBuildLocalizations", "id": id, "attributes": ["whatsNew": notes]]])
    } else {
        _ = try await api.call("POST", "/v1/betaBuildLocalizations", ["data": [
            "type": "betaBuildLocalizations", "attributes": ["locale": "en-US", "whatsNew": notes],
            "relationships": ["build": ["data": ["type": "builds", "id": buildId]]]]])
    }
    print("What to Test is set for build \(build):\n\n\(notes)")
} catch {
    FileHandle.standardError.write(Data("testflight-notes: \(error)\n".utf8))
    exit(1)
}
